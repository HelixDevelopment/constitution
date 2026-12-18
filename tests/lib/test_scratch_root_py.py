#!/usr/bin/env python3
"""Behavioural test of scripts/lib/scratch_root.py (reviews R3-3, R3-8, R3-10). UNIT-CLASS.

Every case runs a small probe process against a COPY of the library inside one sandbox; a getent shim gives the probe a fake
passwd home, so the account's real home is never touched. SR_LIB_DIR points at the library directory under test (the mutation
runner tests/lib/test_scratch_root_mutations.py uses it). Cases: cleanup at normal exit and on SIGTERM/SIGINT/SIGHUP, the child
processes of the probe are stopped (a child in its own session must not recreate files), unrelated processes are left alone, the
ownership guard of the removal, the exit-code mapping (2 = BLIND, 1 = refused) and the copy base. Exit 0 all pass | 1 a case failed.
"""
import os, pathlib, shutil, signal, subprocess, sys, tempfile, time

sys.dont_write_bytecode = True
HERE = pathlib.Path(__file__).resolve().parent
SRC = pathlib.Path(os.environ.get("SR_LIB_DIR") or HERE.parents[1] / "scripts" / "lib").resolve()
PASS = FAIL = 0


def ok(c, msg):
    global PASS, FAIL
    if c:
        PASS += 1; print("ok   " + msg)
    else:
        FAIL += 1; print("FAIL " + msg)


def sandbox_base():
    for b in (os.environ.get("TMPDIR"), os.environ.get("HELIX_WORK_DIR"), "/var/tmp"):
        if b and os.path.isdir(b) and not os.path.realpath(b).startswith("/tmp"):
            return b
    return None


def alive(pid):
    try:
        os.kill(pid, 0)
    except OSError:
        return False
    try:  # a zombie is not alive
        return pathlib.Path("/proc/%d/stat" % pid).read_text().rsplit(")", 1)[1].split()[0] != "Z"
    except OSError:
        return False


PROBE = r'''
import os, sys, subprocess, time
sys.path.insert(0, sys.argv[1]); sys.dont_write_bytecode = True
import scratch_root
mode = sys.argv[2]
if mode == "blind":
    scratch_root.make_or_exit("p_", 1024)
elif mode == "skip":
    scratch_root.make_or_exit("p_", 1024, skip_undeclared=True)
elif mode == "skipcopy":
    scratch_root.make_or_exit("p_", 1024, copy=True, skip_undeclared=True)
elif mode == "copy":
    print(scratch_root.make_or_exit("p_", 1024, copy=True), flush=True)
else:
    b = scratch_root.make_base("p_", 1024)
    print(b, flush=True)
    if mode == "child":
        # a child in its OWN session that keeps writing into the base, and a grandchild
        c = subprocess.Popen(["bash", "-c", "while :; do echo x > %s/f$RANDOM; sleep 0.05; done" % b], start_new_session=True)
        print(c.pid, flush=True)
    if mode in ("sleep", "child"):
        time.sleep(60)
    if mode in ("fork", "forksig", "forkmake"):
        pid = os.fork()
        if pid == 0:
            if mode == "forksig":
                os.kill(os.getpid(), 15)  # the inherited TERM handler runs in the child
                time.sleep(5)
            if mode == "forkmake":
                print("CB " + scratch_root.make_base("pc_", 1024), flush=True)
            sys.exit(0)  # atexit runs in the child
        os.waitpid(pid, 0)
        print("BASE_AFTER_CHILD " + str(os.path.isdir(b)), flush=True)
        sys.exit(0)
    if mode == "ro_parent":
        os.chmod(os.path.dirname(b), 0o500)
        open(os.path.join(b, "f"), "w").write("x")
        time.sleep(60)
    if mode == "linkdir":
        # a symlink to a foreign private directory inside the base, and a base that is itself unreadable
        foreign = os.environ["PROBE_OUT"]
        os.symlink(foreign, os.path.join(b, "lnk"))
        os.mkdir(os.path.join(b, "sub")); open(os.path.join(b, "sub", "f"), "w").write("x"); os.chmod(os.path.join(b, "sub"), 0)
        os.chmod(b, 0)
        sys.exit(0)
    if mode in ("tree", "grace", "stubborn", "regrow"):
        out = os.environ["PROBE_OUT"]
        script = {
            # child bash + grandchild sleep: the walk must be recursive (R4-1 RP1)
            "tree": 'sleep 300 & echo $! > "$1/gpid"; wait',
            # a child whose TERM handler needs 1 s to finish its own cleanup: a grace window must exist (RP3)
            "grace": 'trap \'sleep 1; echo cleaned > "$1/marker"; exit 0\' TERM; sleep 300 & echo $! > "$1/gpid"; wait',
            # a child that ignores TERM: only SIGKILL stops it (second pass)
            "stubborn": 'trap "" TERM; echo $$ > "$1/gpid"; while :; do sleep 0.2; done',
            # a child whose TERM handler starts a NEW process and then stays (R5-3): the SIGKILL pass must list the processes again
            "regrow": 'trap \'sleep 300 & echo $! > "$1/gpid"; wait\' TERM; echo r > "$1/ready"; while :; do sleep 0.2; done',
        }[mode]
        c = subprocess.Popen(["bash", "-c", script, "x", out])
        open(os.path.join(out, "cpid"), "w").write(str(c.pid))
        t = time.monotonic() + 10
        want = "ready" if mode == "regrow" else "gpid"
        while not os.path.exists(os.path.join(out, want)) and time.monotonic() < t:
            time.sleep(0.02)
        time.sleep(0.2)
        sys.exit(0)  # atexit: stop descendants, then remove the base
'''


def main():
    base = sandbox_base()
    if not base:
        print("SKIP no sandbox base outside /tmp"); return 0
    box = pathlib.Path(tempfile.mkdtemp(prefix="sr_py.", dir=base)).resolve()
    try:
        lib = box / "repo" / "scripts" / "lib"; lib.mkdir(parents=True); (box / "repo" / "config").mkdir()
        for n in ("scratch_root.py", "scratch_root.sh", "storage_budget.sh"):
            shutil.copy2(SRC / n, lib / n)
        shim = box / "shim"; shim.mkdir(); pw = box / "pw"; pw.mkdir(); work = box / "work"; work.mkdir(); okd = box / "ok"; okd.mkdir()
        (shim / "getent").write_text('#!/bin/sh\necho "x:x:$(id -u):$(id -g)::%s:/bin/sh"\n' % pw); (shim / "getent").chmod(0o755)
        (box / "probe.py").write_text(PROBE)
        env = {"PATH": "%s:%s" % (shim, os.environ["PATH"]), "HOME": str(box / "fakehome"), "TMPDIR": str(okd),
               "HELIX_WORK_DIR": str(work), "STORAGE_FLOOR_MIN_BYTES": "1024"}

        def start(mode, **over):
            e = dict(env, **over)
            for k in [k for k, v in e.items() if v is None]:
                del e[k]
            return subprocess.Popen([sys.executable, "-I", str(box / "probe.py"), str(lib), mode], stdout=subprocess.PIPE,
                                    stderr=subprocess.PIPE, text=True, env=e)

        def line(p):
            return p.stdout.readline().strip()

        # control needle: the probe really makes a base inside TMPDIR (kept) that exists while the probe lives
        p = start("sleep"); b = line(p)
        ok(b.startswith(str(okd)) and os.path.isdir(b), "control: the base is made inside the kept TMPDIR and exists while the probe lives")
        p.terminate(); p.wait(10)
        # P1 signal cleanup: TERM, INT, HUP each remove the base and exit 128+signo
        for sig in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
            p = start("sleep"); b = line(p); time.sleep(0.2); p.send_signal(sig); rc = p.wait(15)
            ok(rc == 128 + sig and not os.path.exists(b), "signal %s: base removed, exit %d" % (sig.name, rc))
        # P2 normal exit cleanup (atexit)
        p = start("exit"); b = line(p); rc = p.wait(15)
        ok(rc == 0 and b and not os.path.exists(b), "normal exit: base removed by the atexit handler")
        # R3-8 the probe's child (own session) is stopped before the base is removed, and nothing is recreated
        p = start("child"); b = line(p); cpid = int(line(p)); time.sleep(0.3)
        n0 = len(os.listdir(b))
        stranger = subprocess.Popen(["sleep", "30"], start_new_session=True)  # not a descendant of the probe
        p.send_signal(signal.SIGTERM); p.wait(15); time.sleep(0.6)
        ok(n0 > 0 and not alive(cpid), "child process of the probe was stopped on SIGTERM (it was writing: %d files)" % n0)
        ok(not os.path.exists(b), "base removed and not recreated by the child")
        ok(alive(stranger.pid), "an unrelated process is left alone")
        stranger.terminate(); stranger.wait(5)
        # R4-1 descendant-stop properties, each killing one mutant class: recursion (RP1), single pids not groups (RP2),
        # grace before SIGKILL (RP3), SIGKILL second pass. Each runs in its own session so a process-group signal cannot reach us.
        def rd(f):
            try:
                return int(pathlib.Path(f).read_text().strip())
            except (OSError, ValueError):
                return None

        def tree_case(mode):
            out = box / ("o_" + mode); out.mkdir()
            e = dict(env, PROBE_OUT=str(out))
            # B = a bash in its OWN session/group; it starts an unrelated sibling, then the probe (same group), then records the
            # probe's exit code: a process-group kill by the probe would take the sibling and B (so prc would be missing)
            b = subprocess.Popen(["bash", "-c", 'sleep 300 & echo $! > "$1/sib"; "$2" -I "$3" "$4" "$5"; echo $? > "$1/prc"', "x",
                                  str(out), sys.executable, str(box / "probe.py"), str(lib), mode], env=e,
                                 stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
            try:
                b.wait(timeout=60)
            except subprocess.TimeoutExpired:
                pass
            time.sleep(0.5)
            sib, gp = rd(out / "sib"), rd(out / "gpid")
            res = {"sib": bool(sib and alive(sib)), "gp": bool(gp and alive(gp)), "prc": (out / "prc").read_text().strip() if (out / "prc").exists() else None,
                   "marker": (out / "marker").exists()}
            for pid in (sib, gp):  # single pids, own uid, > 1 only
                if pid and pid > 1 and alive(pid):
                    os.kill(pid, signal.SIGKILL)
            return res

        r = tree_case("tree")
        ok(not r["gp"], "descendant walk is recursive: the grandchild (bash -> sleep) is stopped (RP1) %s" % r)
        ok(r["sib"] and r["prc"] == "0", "single pids, not process groups: the unrelated sibling in the caller's group lives and the caller finishes with 0 (RP2) %s" % r)
        r = tree_case("grace")
        ok(r["marker"], "grace before SIGKILL: a child whose TERM handler takes 1 s finishes its cleanup (RP3) %s" % r)
        t0 = time.monotonic(); r = tree_case("stubborn")
        ok(not r["gp"], "a child that ignores SIGTERM is stopped by the SIGKILL pass (took %.0fs) %s" % (time.monotonic() - t0, r))
        t0 = time.monotonic(); r = tree_case("regrow")
        ok(not r["gp"], "SIGKILL pass lists the processes again: a process started by a TERM handler is stopped too (R5-3, V10) %s" % r)
        # R5-14 a forked child inherits the handlers and the list: it must not remove (or stop the processes of) the parent's bases
        for mode in ("fork", "forksig"):
            p = start(mode); out, err = p.communicate(timeout=30)
            lines = out.splitlines()
            ok(p.returncode == 0 and any(l == "BASE_AFTER_CHILD True" for l in lines) and not os.path.exists(lines[0]),
               "%s: the base survives the child's exit, and the owner removes it at its own exit (R5-14)" % mode)
        p = start("forkmake"); out, err = p.communicate(timeout=30)
        lines = out.splitlines(); cb = [l[3:] for l in lines if l.startswith("CB ")]
        ok(p.returncode == 0 and "BASE_AFTER_CHILD True" in lines and cb and not os.path.exists(cb[0]) and not os.path.exists(lines[0]),
           "a forked child that makes its own base removes only that one at its exit; the parent's survives until the parent exits")
        # R5-4 symlink to a foreign private directory inside a base, and an unreadable base: cleanup at exit neither follows the link nor fails
        fprivate = box / "fprivate"; fprivate.mkdir(); (fprivate / "keep").write_text("x"); os.chmod(fprivate, 0o750)  # not 0700: a chmod to 0700 must show
        (fprivate / "deeper").mkdir(); os.chmod(fprivate / "deeper", 0o750)
        p = start("linkdir", PROBE_OUT=str(fprivate)); b = line(p); p.communicate(timeout=20)
        ok(p.returncode == 0 and not os.path.exists(b), "exit cleanup removes a base that holds an unreadable subdirectory and is itself mode 0")
        ok(oct(os.stat(fprivate).st_mode & 0o777) == "0o750" and (fprivate / "keep").exists(),
           "exit cleanup does not change the mode of, or remove, a foreign directory reached through a symlink (R5-4, V3)")
        ok(oct(os.stat(fprivate / "deeper").st_mode & 0o777) == "0o750", "exit cleanup does not walk into a foreign directory behind a symlink")
        # cleanup never raises: a base whose parent cannot be written leaves the base directory itself, the contents go, the exit code stays 128+n
        p = start("ro_parent"); b = line(p); time.sleep(0.2); p.send_signal(signal.SIGTERM); rc = p.wait(20)
        os.chmod(os.path.dirname(b), 0o755)
        ok(rc == 128 + signal.SIGTERM and not os.listdir(b), "cleanup on SIGTERM never raises: exit 143 and the contents are gone although the base itself cannot be unlinked")
        shutil.rmtree(b, ignore_errors=True)
        # a descendant whose command name contains a space and a ')' is still found (the stat line is parsed from the LAST ')')
        sys.path.insert(0, str(lib))
        import scratch_root as sr0
        odd = box / "s) odd name"; odd.write_text("#!/bin/sh\nwhile :; do sleep 1; done\n"); odd.chmod(0o755)
        oc = subprocess.Popen([str(odd)])
        try:
            time.sleep(0.2)
            ok(oc.pid in sr0._descendants(os.getpid()), "a descendant whose command name contains ') ' is listed")
        finally:
            oc.kill(); oc.wait(5)
        # P3 ownership guard of the removal, in-process on the library copy
        sys.path.insert(0, str(lib))
        import scratch_root as sr
        foreign = box / "foreign"; foreign.mkdir(); (foreign / "keep").write_text("x")
        sr.remove(str(foreign))
        ok((foreign / "keep").exists(), "remove() refuses a directory it did not make")
        link = box / "link"; link.symlink_to(foreign)
        sr._made.append(str(link))  # even a registered name must not be followed when it is a link
        sr._rm(str(link)); sr._made.remove(str(link))
        ok((foreign / "keep").exists(), "removal does not follow a symlink")
        os.environ.update(env)
        mine = sr.make_base("own_", 1024)
        lk = box / "lk_to_mine"; lk.symlink_to(mine)
        sr._rm(str(lk))
        ok(os.path.isdir(mine), "a symlink to a base it made is not followed by the removal")
        # R5-2 remove() is exact: not the parent of a base, not a sibling, not a name that merely starts like a base, not a subdirectory
        os.environ.update(env)
        os.chmod(foreign, 0o700)
        m2 = sr.make_base("own2_", 1024); parent = os.path.dirname(m2); (pathlib.Path(parent) / "operator_file").write_text("x")
        sib = pathlib.Path(parent) / "sibling_dir"; sib.mkdir(); (sib / "k").write_text("x")
        named = pathlib.Path(m2 + "x"); named.mkdir(); (named / "k").write_text("x")
        (pathlib.Path(m2) / "inner").mkdir(); (pathlib.Path(m2) / "inner" / "k").write_text("x")
        for victim in (parent, str(sib), str(named), os.path.join(m2, "inner"), os.path.join(m2, "..", os.path.basename(m2) + "x"), "", "/"):
            try:
                sr.remove(victim)
            except Exception:
                pass
        ok(os.path.isfile(os.path.join(parent, "operator_file")) and (sib / "k").exists() and (named / "k").exists()
           and os.path.isfile(os.path.join(m2, "inner", "k")) and os.path.isdir(m2),
           "remove() of the parent, a sibling, a same-prefix name, a subdirectory, '' or '/' deletes nothing (R5-2, V9)")
        sr.remove(m2)
        ok(not os.path.exists(m2) and m2 not in sr._made, "remove() of a base it made removes it and forgets it")
        m3 = sr.make_base("own3_", 1024)
        sr.remove(m3 + "/.")
        ok(not os.path.exists(m3) and m3 not in sr._made, "remove() judges the resolved path: another spelling of a made base removes it")
        os.mkdir(m2); (pathlib.Path(m2) / "stranger").write_text("x")  # someone else re-creates the same name
        sr._cleanup_all()
        ok((pathlib.Path(m2) / "stranger").exists(), "a base that was removed is no longer owned: a later cleanup does not delete what now lives at that path")
        shutil.rmtree(m2); shutil.rmtree(named); shutil.rmtree(sib)
        mine = sr.make_base("own_", 1024)  # the cleanup above also removed the earlier base: make the next fixture
        # descendant walk: uid filter, own pid, parent chain
        sl = subprocess.Popen(["sleep", "30"])
        try:
            time.sleep(0.2)
            ok(sl.pid in sr._descendants(os.getpid()) and os.getpid() not in sr._descendants(os.getpid()), "descendants of this process include its child, never itself")
            real_uid = os.getuid
            os.getuid = lambda: real_uid() + 12345  # a descendant of another uid is never signalled
            try:
                ok(sr._descendants(os.getpid()) == [], "descendants owned by another uid are not listed (V11)")
            finally:
                os.getuid = real_uid
            ok(sl.pid not in sr._descendants(sl.pid) and sr._descendants(sl.pid) == [], "a process without children has no descendants; init is never listed")
        finally:
            sl.kill(); sl.wait(5)
        # a library that exits 0 and prints nothing is BLIND, never an empty base; a path given through a symlink is made canonical
        stub = box / "stub"; (stub / "scripts" / "lib").mkdir(parents=True)
        shutil.copy2(lib / "scratch_root.py", stub / "scripts" / "lib" / "scratch_root.py")
        (stub / "scripts" / "lib" / "scratch_root.sh").write_text("#!/usr/bin/env bash\ncase \"${!#}\" in \"\"|*[!0-9]*) exit 2;; esac\n[ -n \"${STUB_OUT:-}\" ] && echo \"$STUB_OUT\"; exit ${STUB_RC:-0}\n")
        import importlib.util
        spec = importlib.util.spec_from_file_location("sr_stub", stub / "scripts" / "lib" / "scratch_root.py"); st = importlib.util.module_from_spec(spec); spec.loader.exec_module(st)
        os.environ["STUB_OUT"] = str(real0 := box / "stubreal0"); real0.mkdir(); os.environ["STUB_RC"] = "0"
        ok(st.make_base("p_", 1024.0) == str(real0), "NEED_BYTES given as a float is passed as an integer")
        st._made.clear()
        os.environ.pop("STUB_OUT", None)
        try:
            st.make_base("p_", 1); got = None
        except st.ScratchBlind as e:
            got = e
        ok(got is not None and not st._made, "library rc 0 with empty output: ScratchBlind, nothing registered")
        real = box / "stubreal"; real.mkdir(); (box / "stublink").symlink_to(real); os.environ["STUB_OUT"] = str(box / "stublink")
        got = st.make_base("p_", 1)
        ok(got == str(real) and st._made == [str(real)], "a directory printed through a symlink is registered under its canonical path")
        st._made.clear()
        for rc, cls in ((1, st.ScratchRefused), (77, st.ScratchSkip), (2, st.ScratchBlind), (5, st.ScratchBlind)):
            os.environ["STUB_RC"] = str(rc); os.environ["STUB_OUT"] = str(real)
            try:
                st.make_base("p_", 1); k = None
            except Exception as e:
                k = type(e)
            ok(k is cls, "library rc %d raises %s even if it printed a directory" % (rc, cls.__name__))
        os.environ.pop("STUB_OUT"); os.environ.pop("STUB_RC")
        (pathlib.Path(mine) / "sub").mkdir(); (pathlib.Path(mine) / "sub" / "f").write_text("x"); os.chmod(pathlib.Path(mine) / "sub", 0)
        sr.remove(mine)
        ok(not os.path.exists(mine), "remove() removes a base it made (a read-only subdirectory included)")
        # exit-code mapping: nothing acceptable declared = BLIND 2; floor not met = refused 1
        p = start("blind", HELIX_WORK_DIR=None, TMPDIR="/tmp"); p.wait(20)
        ok(p.returncode == 2, "no acceptable location: exit 2 (BLIND), got %s" % p.returncode)
        ok(p.stderr.read().startswith("BLIND "), "BLIND is reported on stderr with the BLIND label")
        p = start("skip", HELIX_WORK_DIR=None, TMPDIR="/tmp"); out, err = p.communicate(timeout=20)
        ok(p.returncode == 77 and "SKIP reason=work_dir_undeclared" in out, "skip_undeclared and nothing declared: exit 77 with the SKIP line on stdout, got %s" % p.returncode)
        p = start("skipcopy", HELIX_WORK_DIR=None, TMPDIR="/tmp"); out, err = p.communicate(timeout=20)
        ok(p.returncode == 77, "skip_undeclared (copy) and nothing declared: exit 77, got %s" % p.returncode)
        p = start("skip", HELIX_WORK_DIR="/tmp/sr_no", TMPDIR="/tmp"); out, err = p.communicate(timeout=20)
        ok(p.returncode == 2, "skip_undeclared but a declared location is refused: exit 2 (BLIND), got %s" % p.returncode)
        p = start("blind", STORAGE_FLOOR_MIN_BYTES="999999999999999"); out, err = p.communicate(timeout=20)
        ok(p.returncode == 1 and "REFUSED" in err, "floor not met: exit 1 with REFUSED, got %s" % p.returncode)
        # copy base lies in <work>/copies, never in TMPDIR
        p = start("copy"); b = line(p); p.communicate(timeout=20)
        ok(b.startswith(str(work / "copies")) and not b.startswith(str(okd)), "make_copy_base: under <work>/copies, not TMPDIR")
        print("pass=%d fail=%d" % (PASS, FAIL))
        return 0 if FAIL == 0 else 1
    finally:
        # guarded removal of OUR sandbox only
        r = os.path.realpath(box)
        if os.path.basename(r).startswith("sr_py.") and os.path.dirname(r) == os.path.realpath(base):
            for dp, dn, _ in os.walk(r):
                for d in dn:
                    q = os.path.join(dp, d)
                    if not os.path.islink(q):
                        os.chmod(q, 0o755)
            shutil.rmtree(r, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
