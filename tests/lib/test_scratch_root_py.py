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
        (pathlib.Path(mine) / "sub").mkdir(); (pathlib.Path(mine) / "sub" / "f").write_text("x"); os.chmod(pathlib.Path(mine) / "sub", 0)
        sr.remove(mine)
        ok(not os.path.exists(mine), "remove() removes a base it made (a read-only subdirectory included)")
        # exit-code mapping: nothing acceptable declared = BLIND 2; floor not met = refused 1
        p = start("blind", HELIX_WORK_DIR=None, TMPDIR="/tmp"); p.communicate(timeout=20)
        ok(p.returncode == 2, "no acceptable location: exit 2 (BLIND), got %s" % p.returncode)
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
