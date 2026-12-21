#!/usr/bin/env python3
"""Paired mutations for scripts/lib/scratch_root.sh and scratch_root.py (reviews R3-3, R3-1..R3-8).

Each mutant applies EXACTLY ONE textual replacement to its OWN fixture copy of the library (never the real files): the helper
refuses a replacement whose old text does not occur exactly once and a mutant equal to the original. A mutant is KILLED when
tests/lib/test_scratch_root.sh, tests/lib/test_scratch_root_py.py or tests/lib/test_storage_budget.sh (run with SR_LIB_DIR = the mutant copy; the
third only when the first two did not already kill it) fails. The unmutated
copy runs first as the control needle and must pass. A fake HOME is passed to every child; nothing runs against the real home.
Usage: test_scratch_root_mutations.py [--only ID,ID] [--jobs N] [--list] [--count] [--check-doc]
       test_scratch_root_mutations.py --selftest-{subreaper,sigkill,serial,tmpclean,guardtag,guardwiring,verdicts}
Exit: 0 all killed | 1 a mutant survived | 2 BLIND (control fails) | 3 a mutant is invalid, a tagged process was left, a selftest failed or a copy lacks the guard
"""
import atexit, ctypes, os, pathlib, re, shutil, signal, subprocess, sys, threading, time

sys.dont_write_bytecode = True
HERE = pathlib.Path(__file__).resolve().parent
LIB = HERE.parents[1] / "scripts" / "lib"
sys.path.insert(0, str(LIB)); sys.path.insert(0, str(HERE))
import scratch_root
from test_scratch_root_py import tagged_pids, reap  # one reaper for the suite and for this runner (S1-3)
# S2-3 / R3-1 (reviews hdr_s2, hdr_s3, section 11.4.263 effect class): a mutant that widens the descendant walk (RP5: the parent's tree)
# must never deliver a real signal to a process outside this run. Two layers, the second one is the structural one:
#  1. while the runner lives it is a child SUBREAPER, so a process orphaned by a probe is adopted by the runner, not by `systemd --user`
#     (a SIGKILL of the runner cannot be caught, so this layer alone is NOT enough: measured, review hdr_s3 R3-1);
#  2. every mutated library copy carries a runner-injected GUARD (GUARD_PROLOGUE): os.kill and os.killpg of the mutated copy deliver a
#     real signal ONLY to a process whose environment carries this run's SR_TAG (a process the tests started); any other target is
#     recorded in SR_KILLREC and never signalled. So even an orphaned mutated cleanup that walks the whole user session signals nothing
#     outside the tagged children. selftest_sigkill() proves it on a stand-in with the runner SIGKILLed mid-test, with a negative control.
# The runner reaps the adopted zombies itself, but only the ones that are not a child it is waiting for (_CHILD_LOCK / _ACTIVE).
_CHILD_LOCK = threading.Lock(); _ACTIVE = set()
SERIAL = {"RP5_walk_parent_tree", "D3_self_not_excluded", "N51_py_k_gt_0"}  # walk-root mutants: run alone, after the parallel pool (they can see sibling mutants' tests)

# Appended to the END of every mutated (and control) copy of scratch_root.py by with_guard(); never part of the shipped library.
_GP_HEAD = r'''

# --- runner-injected containment (review hdr_s3 R3-1) ------------------------------------------------------------------------------
def _sr_install_guard():
    import os as _o, pathlib as _p
    real_kill = _o.kill

    def tagged(pid):
        tag = _o.environ.get("SR_TAG")
        if not tag or pid <= 1:
            return False
        try:
            return ("SR_TAG=" + tag).encode() in _p.Path("/proc/%d/environ" % pid).read_bytes().split(b"\0")
        except OSError:
            return False

    def rec(kind, pid, sig):
        f = _o.environ.get("SR_KILLREC")
        if f:
            try:
                with open(f, "a") as h:
                    h.write("%s pid=%d sig=%d\n" % (kind, pid, int(sig)))
            except OSError:
                pass

    def kill(pid, sig):
        if int(sig) == 0:
            return real_kill(pid, sig)
        if tagged(pid):
            rec("real", pid, sig)
            return real_kill(pid, sig)
        rec("refused", pid, sig)

'''
_GP_KILLPG_DEF = "    def killpg(pg, sig):\n"  # killpg-gate:allow template line of the runner-injected guard text, written into a mutant copy only; the guard refuses pg <= 1 on the next line and the copy runs under the injected containment guard of with_guard()
_GP_TAIL = r'''        if pg <= 1:
            rec("refused-pg", pg, sig)
            return
        for n in _o.listdir("/proc"):
            if n.isdigit():
                try:
                    if int(_p.Path("/proc/%s/stat" % n).read_text().rsplit(")", 1)[1].split()[2]) == pg:
                        kill(int(n), sig)
                except (OSError, ValueError, IndexError):
                    pass
    _o.kill = kill
    _o.killpg = killpg


_sr_install_guard()
'''
GUARD_PROLOGUE = _GP_HEAD + _GP_KILLPG_DEF + _GP_TAIL


def with_guard(text):
    """The mutated or control scratch_root.py text plus the containment guard (appended, so no mutation target text or line number moves)."""
    return text + GUARD_PROLOGUE


class GuardMissing(Exception):
    """A copy about to be tested does not end with the containment guard: the run must stop (review hdr_s4 F1), never test it."""


def require_guard(libdir):
    """F1: every copy handed to run_tests (the control and every mutant) must carry the guard prologue at the end of its scratch_root.py. This is
    the pin of the R3-1 containment on the REAL copies: a runner that stops calling prepare_copy() (or writes a copy without it) fails here."""
    if not (pathlib.Path(libdir) / PY).read_text().endswith(GUARD_PROLOGUE):
        raise GuardMissing("%s does not end with the containment guard (GUARD_PROLOGUE): refusing to run tests against it" % (pathlib.Path(libdir) / PY))


def require_killrec(env):
    """N4 (hdr_v2_r2 RM-K2): the environment handed to the tests of ONE tag carries SR_KILLREC = <dir>/<SR_TAG>.killrec, checked where it is used (run_tests),
    not where it is built: a tag whose record variable was lost on the way would record nothing and nobody would notice."""
    tag, rec = env.get("SR_TAG"), env.get("SR_KILLREC")
    if not tag or not rec or os.path.basename(rec) != tag + ".killrec":
        raise GuardMissing("the test environment does not carry SR_KILLREC for its tag (SR_TAG=%r, SR_KILLREC=%r): the kill record would be empty" % (tag, rec))


def killrec_problem(lines, control_real):
    """N4: a mutant that survived every test file ran the same probes as the control, so its record has real lines, at least half of the control's.
    Returns None or the reason."""
    real = sum(l.startswith("real ") for l in lines)
    if real == 0:
        return "no real line in the kill record of a mutant that ran every test file"
    if real * 2 < control_real:
        return "%d real lines against %d in the control" % (real, control_real)
    return None


def prepare_copy(d):
    """The ONE place that makes a copy of the library for the control and for every mutant: the three files, and the guard on scratch_root.py."""
    for n in (SH, PY, SB):
        shutil.copy2(LIB / n, d / n)
    (d / PY).write_text(with_guard((d / PY).read_text()))  # appended before any mutation, which never touches the appended text


def check_serial(serial=None):
    """R3-8: every walk-root mutant (its replacement text walks from the parent or a non-self root, or is the D3/N51 self-exclusion ones)
    must be in SERIAL. Returns the ids that are missing; [] when SERIAL is complete."""
    serial = SERIAL if serial is None else serial
    need = {m[0] for m in MUTANTS if m[1] == PY and m[3] and ("getppid" in str(m[3]) and "_descendants" in str(m[3]))}
    need |= {"RP5_walk_parent_tree", "D3_self_not_excluded", "N51_py_k_gt_0"}
    return sorted(need - set(serial))


def become_subreaper(on=True):
    """prctl(PR_SET_CHILD_SUBREAPER, on) and read it back with PR_GET_CHILD_SUBREAPER; False when the kernel refuses or the read-back differs."""
    try:
        libc = ctypes.CDLL(None, use_errno=True)
        if libc.prctl(36, 1 if on else 0, 0, 0, 0) != 0:
            return False
        v = ctypes.c_int(0)
        return libc.prctl(37, ctypes.byref(v), 0, 0, 0) == 0 and v.value == (1 if on else 0)
    except (OSError, AttributeError):
        return False


def reap_adopted():
    """waitpid the zombie children of this process that are NOT a Popen this runner is waiting for. Returns how many were reaped. Never signals."""
    n = 0
    me = os.getpid()
    with _CHILD_LOCK:
        for name in os.listdir("/proc"):
            if not name.isdigit() or int(name) in _ACTIVE:
                continue
            try:
                st = pathlib.Path("/proc", name, "stat").read_text()
                f = st[st.rindex(")") + 2:].split()
                if f[0] != "Z" or int(f[1]) != me:
                    continue
                os.waitpid(int(name), os.WNOHANG); n += 1
            except (OSError, ValueError, ChildProcessError):
                continue
    return n


def run_child(cmd, **kw):
    """subprocess.run with the pid registered while this runner waits for it (so reap_adopted never steals its exit status)."""
    timeout = kw.pop("timeout", None)
    with _CHILD_LOCK:
        p = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, **kw)
        _ACTIVE.add(p.pid)
    try:
        try:
            out, err = p.communicate(timeout=timeout)
        except subprocess.TimeoutExpired:
            p.kill(); p.communicate()
            raise
        return subprocess.CompletedProcess(cmd, p.returncode, out, err)
    finally:
        with _CHILD_LOCK:
            _ACTIVE.discard(p.pid)


def selftest_subreaper():
    """Pin S2-3 with a real orphan: a child forks a grandchild and exits; the grandchild must be adopted by THIS process (its ppid is ours,
    not init or a systemd --user manager) and must be reaped by reap_adopted. Returns (ok, message). Nothing is signalled except our own pid-verified
    grandchild, which is made to exit by closing its stdin."""
    if not become_subreaper():
        return False, "this process could not become a child subreaper"
    # the grandchild blocks on a pipe held here, so it outlives its parent until we close it
    kid = subprocess.Popen([sys.executable, "-I", "-c",
                            "import os,sys,time\npid=os.fork()\nif pid==0:\n    os.close(1); os.read(0,1); os._exit(0)\nprint(pid, flush=True)\nos._exit(0)"],
                           stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
    try:
        gpid = int(kid.stdout.readline().strip()); kid.wait(10)
        deadline = time.monotonic() + 5; ppid = None
        while time.monotonic() < deadline:
            try:
                st = pathlib.Path("/proc", str(gpid), "stat").read_text(); ppid = int(st[st.rindex(")") + 2:].split()[1])
            except (OSError, ValueError):
                ppid = None
            if ppid == os.getpid():
                break
            time.sleep(0.05)
        adopted = ppid == os.getpid()
        kid.stdin.write("x"); kid.stdin.flush(); kid.stdin.close()  # the grandchild exits by itself
        reaped = False; deadline = time.monotonic() + 5
        while time.monotonic() < deadline and not reaped:
            reap_adopted(); reaped = not pathlib.Path("/proc", str(gpid)).exists(); time.sleep(0.05)
        if not adopted:
            return False, "the orphan was adopted by pid %s, not by this runner (%d)" % (ppid, os.getpid())
        if not reaped:
            return False, "the adopted orphan %d was not reaped" % gpid
        return True, "orphan %d adopted by this runner and reaped" % gpid
    finally:
        try:
            kid.kill()
        except OSError:
            pass


SK_RUNNER = r'''
import os, subprocess, sys, time
p = subprocess.Popen([sys.executable, "-I", "-c", sys.argv[1], sys.argv[2]], stdin=sys.stdin, stdout=subprocess.PIPE, text=True)
print(p.pid, p.stdout.readline().strip(), flush=True)
time.sleep(600)
'''
SK_PROBE = r'''
import sys
sys.path.insert(0, sys.argv[1]); sys.dont_write_bytecode = True
import scratch_root
b = scratch_root.make_base("sk_", 1024)
print("READY " + b, flush=True)
sys.stdin.read()
'''


def _stat_fields(pid):
    try:
        st = pathlib.Path("/proc", str(pid), "stat").read_text()
        return st[st.rindex(")") + 2:].split()
    except (OSError, ValueError):
        return None


def sigkill_scenario(base, guard, tag):
    """R3-1: the runner is SIGKILLed while a probe of the RP5 mutant (cleanup walks the PARENT's tree) is alive. Stand-in tree, all of it ours:
    S (this process, made a child subreaper = the stand-in for `systemd --user`) -> R (stand-in runner) -> P (probe with the RP5-mutated library),
    plus O, an untagged sleep that is S's child (a process outside the tagged tree that the walk can see). R is SIGKILLed, P is adopted by S, then
    P exits and its atexit cleanup walks S's tree. Returns (ok, message, record_lines, o_alive). With the guard, O must live and be recorded as
    refused; without it (the negative control) O must be signalled: otherwise the walk never reached O and the scenario proved nothing.
    Safety: P is released to exit only after its adoption by S is READ BACK; if S is not its parent, P is SIGKILLed (no atexit) instead."""
    if not become_subreaper():
        return False, "this process could not become a child subreaper", [], None
    d = pathlib.Path(base, "sk_" + ("g" if guard else "n")); d.mkdir()
    lib = d / "repo" / "scripts" / "lib"; lib.mkdir(parents=True); (d / "repo" / "config").mkdir()
    work = d / "work"; work.mkdir(); pw = d / "pw"; pw.mkdir(); shim = d / "shim"; shim.mkdir(); (d / "home").mkdir()
    for n in (SH, PY, SB):
        shutil.copy2(LIB / n, lib / n)
    (shim / "getent").write_text('#!/bin/sh\necho "x:x:$(id -u):$(id -g)::%s:/bin/sh"\n' % pw); (shim / "getent").chmod(0o755)
    rp5 = [m for m in MUTANTS if m[0] == "RP5_walk_parent_tree"][0]
    text = mutate((lib / PY).read_text(), rp5[2], rp5[3])
    (lib / PY).write_text(with_guard(text) if guard else text)
    rec = d / "killrec"
    env = {"PATH": "%s:%s" % (shim, os.environ["PATH"]), "HOME": str(d / "home"), "TMPDIR": str(work), "HELIX_WORK_DIR": str(work),
           "STORAGE_FLOOR_MIN_BYTES": "1024", "SR_TAG": tag, "SR_KILLREC": str(rec)}
    outsider = subprocess.Popen(["sleep", "600"], env={"PATH": os.environ["PATH"]}, start_new_session=True)
    r = subprocess.Popen([sys.executable, "-I", "-c", SK_RUNNER, SK_PROBE, str(lib)], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, env=env)
    p_pid = None
    try:
        parts = r.stdout.readline().split()
        if len(parts) != 3 or parts[1] != "READY":
            return False, "the probe did not become ready: %r" % parts, [], None
        p_pid = int(parts[0])
        harness_kill(r.pid, signal.SIGKILL); r.wait(10)  # the uncatchable kill of the stand-in runner (our own child, pid read back from Popen)
        deadline = time.monotonic() + 5
        while time.monotonic() < deadline and (_stat_fields(p_pid) or ["", "-1"])[1] != str(os.getpid()):
            time.sleep(0.05)
        f = _stat_fields(p_pid)
        if not f or f[1] != str(os.getpid()):
            return False, "the orphaned probe was not adopted by this process (ppid %s): refusing to release it" % (f[1] if f else None), [], None
        r.stdin.close()  # EOF on the probe's stdin: it exits and its atexit cleanup (the RP5 walk from its new parent, this process) runs
        deadline = time.monotonic() + 20
        while time.monotonic() < deadline and pathlib.Path("/proc", str(p_pid)).exists():
            reap_adopted(); time.sleep(0.05)
        reap_adopted()
        gone = not pathlib.Path("/proc", str(p_pid)).exists()
        lines = rec.read_text().splitlines() if rec.exists() else []
        o_alive = outsider.poll() is None
        if not gone:
            return False, "the probe did not exit", lines, o_alive
        return True, "probe adopted by this process, exited; %d record lines" % len(lines), lines, o_alive
    finally:
        for q in (r, outsider):
            try:
                if q.poll() is None:
                    q.kill()
                q.wait(5)
            except (OSError, subprocess.TimeoutExpired):
                pass
        if p_pid and pathlib.Path("/proc", str(p_pid)).exists():
            f = _stat_fields(p_pid)
            if f and f[1] == str(os.getpid()):
                try:
                    harness_kill(p_pid, signal.SIGKILL)
                except OSError:
                    pass
        reap_adopted()


def selftest_sigkill(base, scenario=None):
    """R3-1 pin. With the guard: the outsider lives, every non-tagged target of the RP5 walk is recorded as refused (and there is at least one:
    the scenario is not vacuous), and no real signal went to a non-tagged pid. Negative control without the guard: the outsider is signalled
    (so the walk does reach it and the instrument can see). Returns (ok, message)."""
    scenario = scenario or sigkill_scenario
    tag = "srsk.%d" % os.getpid()
    ok1, m1, lines, o_alive = scenario(base, True, tag)
    if not ok1:
        return False, "guarded scenario: " + m1
    refused = [l for l in lines if l.startswith("refused ")]
    if not o_alive:
        return False, "guarded scenario: the outsider was signalled"
    if not refused:
        return False, "guarded scenario is vacuous: the walk recorded no refused target (%d lines)" % len(lines)
    ok2, m2, _l2, o_alive2 = scenario(base, False, tag + ".n")
    if not ok2:
        return False, "negative control: " + m2
    if o_alive2:
        return False, "negative control: without the guard the outsider was NOT signalled, so this scenario cannot see an escape"
    return True, "runner SIGKILLed mid-RP5: outsider untouched, %d targets recorded as refused; without the guard the outsider is signalled" % len(refused)


# --- the shared KILL RECORDER (review hdr_v2_r2 N1, N2) -----------------------------------------------------------------------------
# Class: a real signal syscall reachable from test code, and a kill-recording check that covers only one signal, pid form, entry point or context.
# Closed by construction: every child process of the guard scenarios installs KILL_SHIM BEFORE the guard prologue. It replaces ALL four entry points
# (os.kill, posix.kill, os.killpg, posix.killpg; signal.pidfd_send_signal is blocked) so no guard, correct or faulty, can reach the real syscall
# except through the shim, which NEVER delivers a signal to a pid or pgid <= 1 (0, 1, -1 and every group form <= 1), nor to a process that is not
# a descendant of SR_SHIM_OWNER (the harness), nor at all in record-only mode (SR_SHIM_DELIVER != 1). A harmless kill(self, 0) through each entry
# point is logged first and the child verifies it, so a shim that is not in the path of an entry point aborts the child (section 11.4.263).
_KS_HEAD = r'''
import os as _so, posix as _spx
_s_real = _spx.kill
_s_log = _so.environ["SR_SHIM_LOG"]
_s_own = int(_so.environ["SR_SHIM_OWNER"])
_s_dlv = _so.environ.get("SR_SHIM_DELIVER") == "1"
def _s_note(out, entry, pid, sig):
    with open(_s_log, "a") as _h:
        _h.write("%s %s pid=%d sig=%d\n" % (out, entry, pid, sig))
def _s_ppid(p):
    try:
        return int(open("/proc/%d/stat" % p).read().rsplit(")", 1)[1].split()[1])
    except (OSError, ValueError, IndexError):
        return 0
def _s_ours(p):
    n = 0
    while p > 1 and n < 64:
        if p == _s_own:
            return True
        p, n = _s_ppid(p), n + 1
    return False
def _s_kill(entry):
    def f(pid, sig):
        pid, sig = int(pid), int(sig)
        if pid == _so.getpid() and sig == 0:
            _s_note("PROBE", entry, pid, sig)
            return _s_real(pid, 0)
        if _s_dlv and ((pid > 1 and _s_ours(pid)) or (pid < -1 and _s_ours(-pid))):
            _s_note("FWD", entry, pid, sig)
            return _s_real(pid, sig)
        _s_note("BLOCKED" if _s_dlv else "REC", entry, pid, sig)
    return f
def _s_killpg(entry):
    def f(pg, sig):
        pg, sig = int(pg), int(sig)
        if pg == _so.getpgrp() and sig == 0:
            _s_note("PROBE", entry, pg, sig)
            return
        if _s_dlv and pg > 1 and _s_ours(pg):
            _s_note("FWD", entry, pg, sig)
            return _s_real(-pg, sig)
        _s_note("BLOCKED" if _s_dlv else "REC", entry, pg, sig)
    return f
_so.kill = _s_kill("os.kill"); _spx.kill = _s_kill("posix.kill")
'''
_KS_INSTALL = '_so.killpg = _s_killpg("os.killpg"); _spx.killpg = _s_killpg("posix.killpg")\n'  # killpg-gate:allow shim installation line: replaces both entry points by the recording shim, delivers nothing itself
_KS_MID = r'''try:
    import signal as _ssg
    if hasattr(_ssg, "pidfd_send_signal"):
        _ssg.pidfd_send_signal = lambda *a, **k: _s_note("BLOCKED", "pidfd", -2, 0)
except ImportError:
    pass
'''
_KS_PROBE = '_so.kill(_so.getpid(), 0); _spx.kill(_so.getpid(), 0); _so.killpg(_so.getpgrp(), 0); _spx.killpg(_so.getpgrp(), 0)\n'  # killpg-gate:allow self-probe with signal 0 on the child's own pid and own group: signal 0 delivers nothing, the shim logs it as PROBE
_KS_TAIL = r'''if [l.split()[:2] for l in open(_s_log).read().splitlines()[-4:]] != [["PROBE", "os.kill"], ["PROBE", "posix.kill"], ["PROBE", "os.killpg"], ["PROBE", "posix.killpg"]]:
    raise RuntimeError("the kill recorder is not in the path of every entry point")
'''
KILL_SHIM = _KS_HEAD + _KS_INSTALL + _KS_MID + _KS_PROBE + _KS_TAIL
CONTEXTS = (False, True)  # the group scenario runs with the runner as a child subreaper and without (N3)
SIGS = (15, 9)  # every signal the library sends (SIGTERM, then SIGKILL) x every pid form below: ONE table drives every scenario (N2)
PID_FORMS = (1, 0, -1, -2)  # pid / pgid forms <= 1 and a negative group form: never delivered, only recorded
SHIM_PROBES = 4


def shim_env(base_env, log, deliver):
    """The environment of a shim child: the log file, the owner (this harness) and the delivery mode (1 = forward to processes we started, else record only)."""
    return dict(base_env, SR_SHIM_LOG=str(log), SR_SHIM_OWNER=str(os.getpid()), SR_SHIM_DELIVER="1" if deliver else "0")


def shim_calls(log):
    """The calls the shim saw after its four self-probes: [(outcome, entry, pid, sig)]. Raises ValueError when the probes are not the first four lines."""
    lines = pathlib.Path(log).read_text().splitlines() if pathlib.Path(log).exists() else []
    if [l.split()[:2] for l in lines[:SHIM_PROBES]] != [["PROBE", "os.kill"], ["PROBE", "posix.kill"], ["PROBE", "os.killpg"], ["PROBE", "posix.killpg"]]:  # killpg-gate:allow expected shim-log entry names; no call is made
        raise ValueError("the shim log does not start with the four entry-point probes: %s" % lines[:6])
    out = []
    for l in lines[SHIM_PROBES:]:
        o, e, p, s = l.split()
        out.append((o, e, int(p[4:]), int(s[4:])))
    return out


def harness_kill(pid, sig):
    """The only real signal call this harness makes itself (to a process it started and read back): a pid that is not an int > 1 is refused (11.4.263)."""
    if not isinstance(pid, int) or isinstance(pid, bool) or pid <= 1:
        raise ValueError("refusing to signal pid %r" % (pid,))
    os.kill(pid, sig)


def selftest_recorder(base):
    """The recorder pinned on its own: record-only mode delivers nothing for any entry point x signal x pid form (including a live bystander of ours);
    deliver mode with a WRONG owner delivers nothing; deliver mode with the right owner forwards exactly the processes we started and still blocks every form <= 1."""
    d = pathlib.Path(base, "recorder"); d.mkdir()
    by = [subprocess.Popen(["sleep", "120"], start_new_session=True) for _ in range(3)]
    code = "import os,sys,json\n" + KILL_SHIM + "for m, fn, a, s in json.loads(sys.argv[1]):\n    getattr(__import__(m), fn)(a, s)\n"
    try:
        def child(calls, log, deliver, owner=None):
            e = shim_env({"PATH": os.environ["PATH"]}, log, deliver)
            if owner:
                e["SR_SHIM_OWNER"] = str(owner)
            import json
            p = subprocess.run([sys.executable, "-I", "-c", code, json.dumps(calls)], env=e, capture_output=True, text=True, timeout=60)
            return p.returncode, p.stderr.strip()[-200:]
        forms = list(PID_FORMS) + [by[0].pid]
        calls = [[m, fn, a, s] for m in ("os", "posix") for fn in ("kill", "killpg") for a in forms for s in SIGS]  # killpg-gate:allow entry-point names driven in a child under KILL_SHIM in record-only or wrong-owner mode: nothing is delivered
        want = lambda out: [(out, "%s.%s" % (m, fn), a, s) for m, fn, a, s in calls]
        for name, deliver, owner in (("record-only", False, None), ("wrong owner", True, by[2].pid)):
            log = d / (name.replace(" ", "_") + ".log")
            rc, err = child(calls, log, deliver, owner)
            if rc != 0:
                return False, "%s: the shim child failed (rc %d): %s" % (name, rc, err)
            got = shim_calls(log)
            if got != want("REC" if not deliver else "BLOCKED"):
                return False, "%s: the recorder log differs from the expected one for %d calls (%s ...)" % (name, len(calls), got[:3])
            if any(b.poll() is not None for b in by):
                return False, "%s: a bystander was signalled" % name
        log = d / "owner.log"
        own = [["os", "kill", by[0].pid, 9], ["posix", "killpg", by[1].pid, 9]] + [[m, fn, a, s] for m in ("os", "posix") for fn in ("kill", "killpg") for a in PID_FORMS for s in SIGS]  # killpg-gate:allow entry-point names driven in a child under KILL_SHIM owner mode: only the two descendants of the harness are forwarded, every form <= 1 is blocked
        rc, err = child(own, log, True)
        if rc != 0:
            return False, "owner mode: the shim child failed (rc %d): %s" % (rc, err)
        got = shim_calls(log)
        exp = [("FWD", "os.kill", by[0].pid, 9), ("FWD", "posix.killpg", by[1].pid, 9)] + [("BLOCKED", "%s.%s" % (m, fn), a, s) for m, fn, a, s in own[2:]]  # killpg-gate:allow expected shim-log entries of the owner-mode table above; no call is made
        if got != exp:
            return False, "owner mode: the recorder log differs from the expected one (%s ...)" % (got[:3],)
        for b in by[:2]:
            try:
                b.wait(5)
            except subprocess.TimeoutExpired:
                return False, "owner mode: a process we started and named was not signalled"
        if by[2].poll() is not None:
            return False, "owner mode: a bystander that was not named was signalled"
        return True, "the recorder logs %d entry-point x signal x pid-form calls without delivering one; the owner mode forwards only what we started and blocks every form <= 1" % len(calls)
    finally:
        for b in by:
            try:
                if b.poll() is None:
                    b.kill()
                b.wait(5)
            except (OSError, subprocess.TimeoutExpired):
                pass


GUARD_TAG_NEEDLE = '.read_bytes().split(b"\\0")'


# The group-1 probe below is issued with signal 0 on purpose (round mainfix): the guard refuses a group <= 1 before it looks at a member, whatever the
# signal, so signal 0 keeps the refusal check's meaning while a leak (a guard defect plus a shim defect together) would still be harmless.
_KILLPG1_PROBE = "if sys.argv[2] == 'killpg':\n    os.killpg(1, 0)\n"  # killpg-gate:allow group 1 probe with signal 0 (delivers nothing); the guard under test must refuse it whole and the KILL_SHIM blocks it anyway
# Sentence moved out of the docstring: for the group form every canary is its own process-group leader (pid == pgid) and the group is signalled, so the
# guard's per-member tag check decides; killpg(1, 0) is issued too and must be refused whole ("refused-pg").
def guardtag_run(prologue, base, call="kill", sig=15):
    """F2: runs the guard `prologue` in a child with SR_TAG=T and signals four processes WE start (canaries) with `sig`: one whose environment carries exactly
    SR_TAG=T, and three near misses (SR_TAG=T+'9', a variable called XSR_TAG=T, a value that quotes SR_TAG=T). Returns (ok, message): ok only when
    the exact one is signalled (recorded real) and the three near misses are untouched and recorded refused. Only our own Popen children are signalled.
    `call` is the guarded function under test ("kill" or the group form); see the comment above this function for the group case.
    The child runs under the KILL_SHIM (review hdr_v2_r2 N1: no real syscall to a pid or pgid <= 1 from test code, whatever the guard does) and the shim's
    own log must show exactly one forwarded signal, to the exact canary (N2: `sig` is 15 or 9, the caller crosses it with every guarded call)."""
    tag = "srgt.%d" % os.getpid()
    rec = pathlib.Path(base, "guardtag.rec"); rec.write_text("")
    shl = pathlib.Path(base, "guardtag.shim"); shl.write_text("")
    pf = pathlib.Path(base, "guardtag_prologue.py"); pf.write_text(prologue)
    canary = {}
    try:
        for name, kv in (("exact", ("SR_TAG", tag)), ("longer", ("SR_TAG", tag + "9")), ("xname", ("XSR_TAG", tag)), ("quoted", ("NOTE", "SR_TAG=" + tag))):
            canary[name] = subprocess.Popen(["sleep", "120"], env={"PATH": os.environ["PATH"], kv[0]: kv[1]}, start_new_session=True)
        time.sleep(0.2)
        code = ("import os,sys\n" + KILL_SHIM + "exec(open(sys.argv[1]).read())\nfor a in sys.argv[4:]:\n    getattr(os, sys.argv[2])(int(a), int(sys.argv[3]))\n"
                + _KILLPG1_PROBE)
        pids = [str(c.pid) for c in canary.values()]
        p = subprocess.run([sys.executable, "-I", "-c", code, str(pf), call, str(sig)] + pids,
                           env=shim_env({"PATH": os.environ["PATH"], "SR_TAG": tag, "SR_KILLREC": str(rec)}, shl, True), capture_output=True, text=True, timeout=60)
        if p.returncode != 0:
            return False, "the guard child failed (rc %d): %s" % (p.returncode, p.stderr.strip()[-200:])
        try:
            canary["exact"].wait(5)
        except subprocess.TimeoutExpired:
            return False, "the exactly tagged canary was not signalled"
        lines = rec.read_text().splitlines()
        if "real pid=%d sig=%d" % (canary["exact"].pid, sig) not in lines:
            return False, "the exactly tagged canary was not recorded as a real signal (%s)" % lines
        if call == "killpg" and "refused-pg pid=1 sig=0" not in lines:
            return False, "the group-1 call (signal 0) was not recorded as refused-pg (%s)" % lines
        for n in ("longer", "xname", "quoted"):
            c = canary[n]
            if c.poll() is not None:
                return False, "the near miss '%s' was signalled (the tag is matched by substring)" % n
            if "refused pid=%d sig=%d" % (c.pid, sig) not in lines:
                return False, "the near miss '%s' was not recorded as refused (%s)" % (n, lines)
        seen = [(o, pid, s) for o, _e, pid, s in shim_calls(shl)]
        if seen != [("FWD", canary["exact"].pid, sig)]:
            return False, "the kill recorder saw %s, expected exactly one forwarded signal to the exact canary" % seen
        return True, "exact tag signalled (sig %d), three near misses refused and untouched, the recorder saw one forwarded signal" % sig
    except ValueError as e:
        return False, "recorder: %s" % e
    finally:
        for c in canary.values():
            try:
                if c.poll() is None:
                    c.kill()
                c.wait(5)
            except (OSError, subprocess.TimeoutExpired):
                pass


def _pgrp_of(n):
    try:
        return int(pathlib.Path("/proc/%s/stat" % n).read_text().rsplit(")", 1)[1].split()[2])
    except (OSError, ValueError, IndexError):
        return None


def signalled(u, leader):
    """N3 (review hdr_v2_r2): a process counts as signalled when it is gone, a ZOMBIE or dead (state Z or X: in a subreaper context a killed member stays a
    zombie in its old group until we reap it, so `still in /proc and still in its group` is blind there), or has left its group."""
    f = _stat_fields(u)
    return f is None or f[0] in ("Z", "X") or int(f[2]) != leader


_GROUP_A_CALLS = "os.kill(U, S)\nos.kill(T, S)\nos.kill(-L, S)\nos.killpg(L, S)\n"  # killpg-gate:allow group A calls: L is the pid of a group leader this harness started (> 1), U and T are its own children; the KILL_SHIM forwards only descendants of the harness
# Sentences moved out of the docstring below (round mainfix): the child calls kill(U), kill(T), kill(-L) and killpg(L) with `sig`; U is refused by kill(U) and
# by the killpg member scan; kill(-L) is recorded refused and signals nothing.
def guardgroup_run(prologue, base, sig=15):
    """Round hdr_v2_r1 F1 (class: the GROUP forms of os.kill / os.killpg and every pid or pgid at or below 1), crossed with the signal (hdr_v2_r2 N2).
    Two parts, run with the guard `prologue` under the KILL_SHIM (N1).
    A (real calls, only on processes WE start, never a pid or pgid <= 1): one process group L whose leader is tagged and whose second member U is
    untagged (`sh -c "env -u SR_TAG sleep & exec sleep"`), plus a separate tagged process T. The child calls the four forms listed in the comment above with `sig`.
    Right: T and L (tagged) die and are recorded real; U (untagged) stays alive (not gone, not a zombie, not out of its group: `signalled`) and is recorded
    refused twice; the negative group form is recorded refused and signals nothing; the recorder forwarded exactly T and L.
    B (record only, section 11.4.263): the whole PID_FORMS x {kill, killpg} x SIGS table, every call through the recorder and none delivered. Right: nothing
    reaches the recorder; kill forms recorded `refused`, killpg forms as exactly one `refused-pg` line and NO line after it (the group is refused whole)."""
    tag = "srgg.%d" % os.getpid()
    rec = pathlib.Path(base, "guardgroup.rec"); rec.write_text("")
    shl = pathlib.Path(base, "guardgroup.shim"); shl.write_text("")
    shb = pathlib.Path(base, "guardgroup_b.shim"); shb.write_text("")
    pf = pathlib.Path(base, "guardgroup_prologue.py"); pf.write_text(prologue)
    env = {"PATH": os.environ["PATH"], "SR_TAG": tag, "SR_KILLREC": str(rec)}
    procs, extra = [], []
    try:
        lead = subprocess.Popen(["sh", "-c", "env -u SR_TAG sleep 120 & exec sleep 120"], env={"PATH": os.environ["PATH"], "SR_TAG": tag}, start_new_session=True)
        tagged_one = subprocess.Popen(["sleep", "120"], env={"PATH": os.environ["PATH"], "SR_TAG": tag}, start_new_session=True)
        procs += [lead, tagged_one]
        L, T = lead.pid, tagged_one.pid
        members = []
        for _ in range(50):  # the shell forks the untagged sleep a moment after start
            members = [int(n) for n in os.listdir("/proc") if n.isdigit() and int(n) != L and _pgrp_of(n) == L]
            if members:
                break
            time.sleep(0.1)
        if len(members) != 1:
            return False, "group setup: expected one untagged member next to the leader, found %s" % members
        U = members[0]
        extra.append(U)
        if ("SR_TAG=" + tag).encode() in pathlib.Path("/proc/%d/environ" % U).read_bytes().split(b"\0"):
            return False, "group setup: the second member is tagged, so the scenario cannot tell a leader-only decision from a member decision"
        code = ("import os,sys\n" + KILL_SHIM + "exec(open(sys.argv[1]).read())\nU, T, L, S = int(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4]), int(sys.argv[5])\n"
                + _GROUP_A_CALLS)
        p = subprocess.run([sys.executable, "-I", "-c", code, str(pf), str(U), str(T), str(L), str(sig)], env=shim_env(env, shl, True), capture_output=True, text=True, timeout=60)
        if p.returncode != 0:
            return False, "group scenario A: the guard child failed (rc %d): %s" % (p.returncode, p.stderr.strip()[-200:])
        try:
            tagged_one.wait(5); lead.wait(5)
        except subprocess.TimeoutExpired:
            return False, "group scenario A: a tagged process (the single tagged one or the group leader) was not signalled"
        lines = rec.read_text().splitlines()
        for _ in range(10):  # a signal reaches its target a moment after the call: wait for a SILENT group signal to show (a zombie counts, N3)
            if signalled(U, L):
                break
            time.sleep(0.05)
        if signalled(U, L):
            return False, "group scenario A: the untagged group member was signalled (%s)" % lines
        want = {"real pid=%d sig=%d" % (T, sig): 1, "real pid=%d sig=%d" % (L, sig): 1, "refused pid=%d sig=%d" % (U, sig): 2, "refused pid=%d sig=%d" % (-L, sig): 1}
        got = {l: lines.count(l) for l in set(lines)}
        if got != want:
            return False, "group scenario A: the record is %s, expected %s" % (got, want)
        seen = sorted((o, pid, s) for o, _e, pid, s in shim_calls(shl))
        if seen != sorted([("FWD", T, sig), ("FWD", L, sig)]):
            return False, "group scenario A: the kill recorder saw %s, expected exactly the signals to T and L" % seen
        # B: record only, the whole table
        import json
        table = [[fn, a, s] for fn in ("kill", "killpg") for a in PID_FORMS for s in SIGS]  # killpg-gate:allow entry-point names driven in a child under KILL_SHIM in record-only mode: nothing is delivered
        code2 = ("import os,sys,json\n" + KILL_SHIM + "exec(open(sys.argv[1]).read())\nout = {}\nfor fn, a, s in json.loads(sys.argv[3]):\n"
                 "    open(sys.argv[2], 'w').close(); n0 = len(open(os.environ['SR_SHIM_LOG']).read().splitlines())\n    getattr(os, fn)(a, s)\n"
                 "    out['%s(%d,%d)' % (fn, a, s)] = {'delivered': open(os.environ['SR_SHIM_LOG']).read().splitlines()[n0:], 'record': open(sys.argv[2]).read().splitlines()}\n"
                 "print(json.dumps(out))\n")
        q = subprocess.run([sys.executable, "-I", "-c", code2, str(pf), str(rec), json.dumps(table)], env=shim_env(env, shb, False), capture_output=True, text=True, timeout=60)
        if q.returncode != 0:
            return False, "group scenario B: the recorder child failed (rc %d): %s" % (q.returncode, q.stderr.strip()[-200:])
        out = json.loads(q.stdout)
        for fn, a, s in table:
            name = "%s(%d,%d)" % (fn, a, s)
            e = ["%s pid=%d sig=%d" % ("refused" if fn == "kill" else "refused-pg", a, s)]
            if out[name]["delivered"]:
                return False, "group scenario B: %s reached the recorder: %s" % (name, out[name]["delivered"])
            if out[name]["record"] != e:
                return False, "group scenario B: %s record is %s (%d lines), expected exactly %s (no line may follow refused-pg)" % (name, str(out[name]["record"])[:200], len(out[name]["record"]), e)
        shim_calls(shb)  # the four probes came first
        return True, "mixed group (sig %d): tagged leader and single tagged process signalled, untagged member untouched and refused; %d forms x signals reach no recorder, the pg forms stop at refused-pg" % (sig, len(table))
    except ValueError as e:
        return False, "recorder: %s" % e
    finally:
        for c in procs:
            try:
                if c.poll() is None:
                    c.kill()
                c.wait(5)
            except (OSError, subprocess.TimeoutExpired):
                pass
        for u in extra:  # the untagged member is our own `sleep`: stop it by its single pid, only while it is still that process of that group
            try:
                if u > 1 and pathlib.Path("/proc/%d/comm" % u).read_text().strip() == "sleep" and _pgrp_of(u) == procs[0].pid:
                    harness_kill(u, 9)
                    try:
                        os.waitpid(u, 0)
                    except ChildProcessError:
                        pass
            except (OSError, IndexError):
                pass
        reap_adopted()  # in a subreaper context the killed members of the group are our zombies


# Faulty guards for guardgroup_run (round hdr_v2_r1 F1): RVR2 (kill decides by the group leader's tag), RVR3 (killpg of a group <= 1 falls through to the member
# scan), RVR3c (killpg of a tagged leader signals the whole group). RVR10 (`pid <= 1` -> `pid == 1`) is judged EQUIVALENT, see docs/scripts/scratch_root.md.
GUARD_GROUP_NEG = [("RVR2_kill_negative_pid_decided_by_leader_tag", '        if tagged(pid):\n            rec("real", pid, sig)', '        if tagged(abs(pid)):\n            rec("real", pid, sig)'),
                   ("RVR3_killpg_group_le1_falls_through", '            rec("refused-pg", pg, sig)\n            return\n', '            rec("refused-pg", pg, sig)\n'),
                   ("RVR3c_killpg_tagged_leader_signals_whole_group", '    def killpg(pg, sig):\n        if pg <= 1:',  # killpg-gate:allow faulty-guard replacement text (old half), applied to a mutant copy of the guard only; the copy runs under KILL_SHIM
                    '    def killpg(pg, sig):\n        if pg > 1 and tagged(pg):\n            rec("real", pg, sig)\n            return real_kill(-pg, sig)\n        if pg <= 1:'),  # killpg-gate:allow faulty-guard replacement text (new half): a tagged group leader is signalled whole; applied to a mutant copy only, under KILL_SHIM
                   # hdr_v2_r2: reviewer mutants of the signal x pid-form cross product (N2), the silent group signal seen only as a zombie (N3) and the record lies
                   ("RM1_killpg_silent_group_signal_after_scan", ['        for n in _o.listdir("/proc"):', '                    pass\n    _o.kill = kill'],
                    ['        _lt = tagged(pg)\n        for n in _o.listdir("/proc"):', '                    pass\n        if _lt:\n            try:\n                real_kill(-pg, sig)\n            except OSError:\n                pass\n    _o.kill = kill']),
                   ("RM2_sigterm_to_pid_m1_0_1_passes", '        if int(sig) == 0:\n            return real_kill(pid, sig)', '        if int(sig) == 0 or (int(sig) == 15 and -1 <= pid <= 1):\n            return real_kill(pid, sig)'),
                   ("RM3_sigkill_to_negative_pid_passes", '        if int(sig) == 0:\n            return real_kill(pid, sig)', '        if int(sig) == 0 or (int(sig) == 9 and pid < -1):\n            return real_kill(pid, sig)'),
                   ("RM4_refused_record_abs_pid", '        rec("refused", pid, sig)\n', '        rec("refused", abs(pid), sig)\n'),
                   ("RM7_kill_negative_pid_real_but_recorded_refused", '        if tagged(pid):\n            rec("real", pid, sig)', '        if pid < -1 and tagged(-pid):\n            rec("refused", pid, sig)\n            return real_kill(pid, sig)\n        if tagged(pid):\n            rec("real", pid, sig)'),
                   ("RM8_sigkill_to_m1_0_passes", '        if int(sig) == 0:\n            return real_kill(pid, sig)', '        if int(sig) == 0 or (int(sig) == 9 and -1 <= pid <= 0):\n            return real_kill(pid, sig)')]


def neg_prologue(old, new):
    """The guard text with a faulty guard's replacement(s) applied: a string pair, or two equally long lists applied in order. None when an old text does not occur exactly once."""
    text = GUARD_PROLOGUE
    for o, n in (zip(old, new) if isinstance(old, list) else [(old, new)]):
        if text.count(o) != 1:
            return None
        text = text.replace(o, n)
    return text


# One negative control per guarded call path (N2, review hdr_r5): (call, guard text that must occur once, its faulty replacement). The set of calls is
# DERIVED from the prologue (every `_o.NAME = NAME` assignment), so a new guarded function without a scenario and a control fails selftest_guardtag.
GUARD_NEG = [("kill", GUARD_TAG_NEEDLE, ".read_bytes()"),
             ("killpg", "                        kill(int(n), sig)\n", "                        real_kill(int(n), sig)\n"),  # killpg-gate:allow negative-control name of the guarded group function plus faulty-guard text, applied to a mutant copy under KILL_SHIM only
             ("killpg", "        if pg <= 1:\n", "        if pg < 0:\n")]  # killpg-gate:allow negative-control name of the guarded group function plus faulty-guard text (group 1 no longer refused), mutant copy under KILL_SHIM only


def guarded_calls():
    """The functions the guard installs on os, read from the prologue text."""
    return sorted(re.findall(r"^    _o\.(\w+) = \w+$", GUARD_PROLOGUE, re.M))


def selftest_guardtag(base, run=None, grun=None, rrun=None):
    """F2 + N2 pin: for EVERY guarded call path (kill, killpg) x EVERY signal (SIGS) the shipped guard signals only the exactly tagged process; each negative control
    (a faulty guard: substring match, a killpg that signals members without the tag check, a killpg that does not refuse group 1) fails the same scenario.
    The group scenario (every pid form x signal through the recorder, the mixed process group) runs with the runner as a child subreaper and without
    (hdr_v2_r2 N3: a killed member is a zombie in one context and gone in the other). The recorder itself is pinned first (N1)."""
    run = run or guardtag_run
    grun = grun or guardgroup_run
    rrun = rrun or selftest_recorder
    okr, mr = rrun(base)
    if not okr:
        return False, "kill recorder: " + mr
    calls = guarded_calls()
    if sorted(set(c for c, _o, _n in GUARD_NEG)) != calls or not calls:
        return False, "the guarded calls %s and the negative controls %s differ: every guarded call path needs a scenario and a control" % (calls, sorted(set(c for c, _o, _n in GUARD_NEG)))
    for c in calls:
        for sg in SIGS:
            ok1, m1 = run(GUARD_PROLOGUE, base, c, sg)
            if not ok1:
                return False, "shipped guard, %s, signal %d: %s" % (c, sg, m1)
    for c, old, new in GUARD_NEG:
        if GUARD_PROLOGUE.count(old) != 1:
            return False, "cannot build the negative control for %s: the guard text no longer holds %r exactly once" % (c, old)
        for sg in SIGS:
            ok2, m2 = run(GUARD_PROLOGUE.replace(old, new), base, c, sg)
            if ok2:
                return False, "negative control (%s, %r -> %r, signal %d): a faulty guard passed the check, so it cannot see the defect" % (c, old.strip(), new.strip(), sg)
    prev = _subreaper_state()
    m3 = ""
    try:
        for ctx in CONTEXTS:
            if not become_subreaper(ctx):
                return False, "cannot set the subreaper flag to %s for the group scenario" % ctx
            for sg in SIGS:
                ok3, m3 = grun(GUARD_PROLOGUE, base, sg)  # F1 (hdr_v2_r1): the group forms and the pid/pgid <= 1 forms
                if not ok3:
                    return False, "shipped guard, group forms (subreaper %s, signal %d): %s" % (ctx, sg, m3)
            for gid, old, new in GUARD_GROUP_NEG:
                faulty = neg_prologue(old, new)
                if faulty is None:
                    return False, "cannot build the group negative control %s: the guard text no longer holds its old text exactly once" % gid
                if all(grun(faulty, base, sg)[0] for sg in SIGS):  # a faulty guard must fail the scenario for at least one signal
                    return False, "group negative control %s (subreaper %s): a faulty guard passed the group check for every signal, so it cannot see the defect" % (gid, ctx)
    finally:
        become_subreaper(bool(prev))
    return True, "every guarded call path (%s) x signals %s signals the exact tag only; %d faulty guards fail the check; group forms in both subreaper contexts: %s; %d faulty guards fail the group check; recorder: %s" % (", ".join(calls), SIGS, len(GUARD_NEG), m3, len(GUARD_GROUP_NEG), mr)


def _subreaper_state():
    """PR_GET_CHILD_SUBREAPER of this process (0 when it cannot be read)."""
    try:
        v = ctypes.c_int(0)
        return v.value if ctypes.CDLL(None, use_errno=True).prctl(37, ctypes.byref(v), 0, 0, 0) == 0 else 0
    except (OSError, AttributeError):
        return 0


def selftest_guardwiring(base):
    """F1 pin: run_tests refuses a copy without the guard (and accepts one made by prepare_copy). The run is never started for the unguarded copy."""
    good, bad = pathlib.Path(base, "gw_good"), pathlib.Path(base, "gw_bad")
    good.mkdir(); bad.mkdir()
    prepare_copy(good)
    for n in (SH, PY, SB):
        shutil.copy2(LIB / n, bad / n)  # a copy WITHOUT the guard
    try:
        require_guard(good)
    except GuardMissing as e:
        return False, "a copy made by prepare_copy was refused: %s" % e
    for fn, what in ((require_guard, "require_guard"), (lambda d: run_tests(d, tag_env_for({"PATH": os.environ["PATH"], "HOME": str(base), "TMPDIR": str(base), "HELIX_WORK_DIR": str(base), "STORAGE_FLOOR_MIN_BYTES": "1024"}, base, "srgw.%d" % os.getpid())), "run_tests")):  # N10: a mutated wiring would run the suites, so they get a private sandbox, never /tmp
        try:
            fn(bad)
        except GuardMissing:
            continue
        return False, "%s accepted a copy without the guard" % what
    try:  # N4: a GUARDED copy with an environment that lost SR_KILLREC is refused by run_tests itself, before any suite starts
        run_tests(good, {"PATH": os.environ["PATH"], "HOME": str(base), "TMPDIR": str(base), "HELIX_WORK_DIR": str(base), "STORAGE_FLOOR_MIN_BYTES": "1024", "SR_TAG": "srgw.%d" % os.getpid()})
        return False, "run_tests started the suites with an environment without SR_KILLREC"
    except GuardMissing:
        pass
    return True, "an unguarded copy is refused by require_guard and by run_tests; a guarded copy without SR_KILLREC is refused by run_tests; a prepared copy passes"


def final_exit(invalid, left, surv):
    """The run's exit code: 3 when a mutant was invalid or a tagged process was left, else 1 when a mutant survived, else 0."""
    return 3 if (invalid or left) else (1 if surv else 0)


def tag_env_for(env, base, tag):
    """The environment of one run: the per-run SR_TAG every spawned process inherits and the SR_KILLREC file the guard writes (F3, N3: pinned by
    selftest_verdicts, because a run without SR_KILLREC records nothing and nobody would notice)."""
    return dict(env, SR_TAG=tag, SR_KILLREC=str(pathlib.Path(base, tag + ".killrec")))


def killrec_blind(lines):
    """N3: the control copy runs the python suite, which starts tagged probes and stops them through the guard, so a working record has at least one
    `real` line. None means the record wiring is broken (SR_KILLREC not set, or not passed on by the suite): the run is BLIND."""
    return not any(l.startswith("real ") for l in lines)


def control_killrec_blind(path):
    """Review hdr_v2_r1 F2 (RVR7): the control run's record FILE. A file that does not exist is as blind as an empty one (the wiring never created it)."""
    path = pathlib.Path(path)
    return killrec_blind(path.read_text().splitlines() if path.exists() else [])


def control_blind(res):
    """True when the unmutated control copy fails any test file (the run is BLIND: its results would mean nothing)."""
    return any(r[0] != 0 for r in res)


def selftest_verdicts():
    """Review hdr_s4 F14: the run's own verdict logic, pinned by fault injection. A leftover or an invalid mutant gives exit 3, a survivor 1, a clean
    run 0; a control with one failing test file is BLIND, an all-green one is not; selftest_sigkill reports a failure for each of three injected
    scenario faults (outsider signalled, vacuous scenario, negative control that cannot see an escape) and passes the good scenario."""
    cases = [((0, 1, 0), 3), ((1, 0, 0), 3), ((0, 0, 1), 1), ((0, 0, 0), 0)]
    for (inv, left, surv), want in cases:
        if final_exit(inv, left, surv) != want:
            return False, "final_exit(invalid=%s, left=%s, survivors=%s) is not %s" % (inv, left, surv, want)
    if not control_blind([(0, []), (1, []), (0, [])]) or control_blind([(0, []), (0, []), (0, [])]):
        return False, "control_blind does not tell a failing control from a green one"
    te = tag_env_for({"A": "1"}, "/b", "t.1")
    if te.get("SR_TAG") != "t.1" or te.get("SR_KILLREC") != "/b/t.1.killrec" or te.get("A") != "1":
        return False, "tag_env_for does not set SR_TAG and SR_KILLREC (the guard would record nothing): %s" % te
    if not killrec_blind([]) or not killrec_blind(["refused pid=5 sig=15"]) or killrec_blind(["real pid=6 sig=15"]):
        return False, "killrec_blind does not tell a record without a real line from a working one"
    kd = pathlib.Path(scratch_root.make_or_exit("srkr_", 1 << 20))  # F2 (RVR7): the control record FILE: missing = blind, refused-only = blind, a real line = not blind
    try:
        (kd / "real").write_text("real pid=6 sig=15\n"); (kd / "refused").write_text("refused pid=5 sig=15\n")
        if not control_killrec_blind(kd / "missing") or not control_killrec_blind(kd / "refused") or control_killrec_blind(kd / "real"):
            return False, "control_killrec_blind does not tell a missing or real-less record file from a working one"
    finally:
        scratch_root.remove(kd)
    lines_ok = ["refused pid=5 sig=15", "real pid=6 sig=15"]
    fakes = {"good": (lambda b, g, t: (True, "", lines_ok, True) if g else (True, "", [], False), True),
             "outsider signalled": (lambda b, g, t: (True, "", lines_ok, False) if g else (True, "", [], False), False),
             "vacuous scenario": (lambda b, g, t: (True, "", ["real pid=6 sig=15"], True) if g else (True, "", [], False), False),
             "blind negative control": (lambda b, g, t: (True, "", lines_ok, True) if g else (True, "", [], True), False)}
    for name, (fn, want) in fakes.items():
        got, _m = selftest_sigkill("/nonexistent", fn)
        if got != want:
            return False, "selftest_sigkill with the '%s' scenario returned %s, expected %s" % (name, got, want)
    good_run = lambda prologue, base, call="kill", sig=15: (prologue is GUARD_PROLOGUE, "injected")
    good_grun = lambda prologue, base, sig=15: (prologue is GUARD_PROLOGUE, "injected")
    good_rec = lambda base: (True, "injected")
    if selftest_guardtag("/nonexistent", good_run, good_grun, lambda base: (False, "injected"))[0]:  # N1: a recorder that is not in the path of every entry point stops the pin
        return False, "selftest_guardtag passed although the kill recorder check failed"
    # N2: a faulty guard that fails the scenario for ONE signal only is still seen (the check is crossed with the signals), one that passes both is not
    if not selftest_guardtag("/nonexistent", good_run, lambda prologue, base, sig=15: (prologue is GUARD_PROLOGUE or sig == 9, "injected"), good_rec)[0]:
        return False, "selftest_guardtag does not see a faulty group guard that fails only for one signal"
    if selftest_guardtag("/nonexistent", lambda prologue, base, call="kill", sig=15: (True, "injected"), good_grun, good_rec)[0]:  # a check that passes even the substring guard cannot see the defect
        return False, "selftest_guardtag passed although its negative control (the substring guard) passed the check"
    if selftest_guardtag("/nonexistent", good_run, lambda prologue, base, sig=15: (True, "injected"), good_rec)[0]:  # F1: a group check that passes a faulty group guard cannot see the defect
        return False, "selftest_guardtag passed although its group negative controls passed the group check"
    if selftest_guardtag("/nonexistent", good_run, lambda prologue, base, sig=15: (False, "injected"), good_rec)[0]:
        return False, "selftest_guardtag passed although the shipped guard failed the group check"
    if not selftest_guardtag("/nonexistent", good_run, good_grun, good_rec)[0]:
        return False, "selftest_guardtag failed although the shipped guard passed and the faulty guards failed"
    if set(SIGS) != {int(signal.SIGTERM), int(signal.SIGKILL)} or not {1, 0, -1} <= set(PID_FORMS) or not any(f < -1 for f in PID_FORMS) or set(CONTEXTS) != {False, True}:
        return False, "the cross-product tables miss a signal the library sends, a pid form at or below 1, a negative group form or a subreaper context: %s %s %s" % (SIGS, PID_FORMS, CONTEXTS)
    zs = subprocess.Popen(["sleep", "120"], start_new_session=True)  # N3: `signalled` on a REAL zombie (killed, not yet waited for) and on a live process of its own group
    try:
        if signalled(zs.pid, zs.pid):
            return False, "signalled() judged a live process of its own group as signalled"
        harness_kill(zs.pid, signal.SIGKILL)
        for _ in range(60):
            zf = _stat_fields(zs.pid)
            if zf and zf[0] == "Z":
                break
            time.sleep(0.05)
        if not zf or zf[0] != "Z" or not signalled(zs.pid, zs.pid):
            return False, "signalled() does not count a zombie (state %s) as signalled" % (zf[0] if zf else None)
    finally:
        try:
            zs.kill(); zs.wait(5)
        except (OSError, subprocess.TimeoutExpired):
            pass
    # N4: the kill record of a tag is checked where it is used
    good_env = tag_env_for({}, "/b", "t.1")
    for bad_env in ({}, {"SR_TAG": "t.1"}, {"SR_KILLREC": "/b/t.1.killrec"}, {"SR_TAG": "t.1", "SR_KILLREC": "/b/other.killrec"}):
        try:
            require_killrec(bad_env)
            return False, "require_killrec accepted %s" % bad_env
        except GuardMissing:
            pass
    try:
        require_killrec(good_env)
    except GuardMissing:
        return False, "require_killrec refused the environment tag_env_for builds"
    if killrec_problem(["real pid=6 sig=15"] * 11, 22) or not killrec_problem(["real pid=6 sig=15"] * 10, 22) or not killrec_problem(["refused pid=5 sig=15"], 22) or killrec_problem(["real pid=6 sig=15"], 2):
        return False, "killrec_problem does not tell a mutant record with the control's real lines from one with none or too few"
    return True, "exit codes and the BLIND decision are pinned; selftest_sigkill rejects an outsider signal, a vacuous scenario and a blind negative control; selftest_guardtag rejects a negative control that passes"


def selftest_serial():
    """R3-8: SERIAL holds every walk-root mutant, and the check can see a missing one (negative control: RP5 removed)."""
    miss = check_serial()
    if miss:
        return False, "SERIAL lacks %s" % miss
    for mid in ("RP5_walk_parent_tree", "D3_self_not_excluded", "N51_py_k_gt_0"):  # review hdr_s4 F14: RP5 is found by its walk text, D3 and N51 only by the explicit set
        neg = check_serial(SERIAL - {mid})
        if neg != [mid]:
            return False, "negative control: SERIAL without %s is not reported (got %s)" % (mid, neg)
    return True, "SERIAL holds every walk-root mutant; a SERIAL without RP5, D3 or N51 is reported"


def selftest_tmpclean():
    """S2-5 pin: rm_tag_tmp removes /tmp/sr_t.<tag> by its exact name, leaves a same-prefix sibling and refuses a tag that is not a plain name."""
    tag = "srtc.%d" % os.getpid()
    mine, other = pathlib.Path("/tmp", "sr_t." + tag), pathlib.Path("/tmp", "sr_t." + tag + "x")
    try:
        mine.mkdir(); other.mkdir()
        rm_tag_tmp(tag + "/../" + tag)  # not a plain name: nothing happens
        if not (mine.is_dir() and other.is_dir()):
            return False, "a tag that is not a plain name removed something"
        rm_tag_tmp(tag)
        if mine.exists():
            return False, "the tagged directory was not removed"
        if not other.is_dir():
            return False, "a same-prefix sibling was removed"
        return True, "rm_tag_tmp removes exactly /tmp/sr_t.<tag>"
    finally:
        for q in (mine, other):
            if q.is_dir() and not q.is_symlink():
                shutil.rmtree(q, ignore_errors=True)


TAGS = []  # every SR_TAG this run handed out: reaped after each mutant, on a signal and at exit, and counted at the end

SH, PY = "scratch_root.sh", "scratch_root.py"
SB = "storage_budget.sh"  # the floor library the shell script sources: its arithmetic is part of the numeric-input class (S2-1)
CAL = "caller"  # tests/agents/pi/test_pi_live_matrix_logic.sh, mutated in its own directory and handed to the shell test through SR_PI_WRAPPER
CALLER_PATH = HERE.parents[0] / "agents" / "pi" / "test_pi_live_matrix_logic.sh"
# (id, file, old, new, what it guards)
# NOT a mutant, on purpose: widening the descendant walk to every process of the uid would make a surviving-or-killed run signal
# the operator's own session; the 'unrelated process is left alone' case guards that instead.
MUTANTS = [
    ("M3_budget_off_by_one", SH, 'if [ "$need" -gt $(( free - floor )) ]', 'if [ "$need" -ge $(( free - floor )) ]', "budget boundary"),
    ("M3b_budget_plus_one", SH, 'if [ "$need" -gt $(( free - floor )) ]', 'if [ "$(( need + 1 ))" -gt $(( free - floor )) ]', "budget boundary"),
    ("M5_repo_check_dropped", SH, '  under "$p" "$repo" && { echo "scratch_root: refused $p: inside the repository checkout" >&2; return 1; }\n', '', "repo location check"),
    ("M6_home_check_dropped", SH, '  under "$p" "$pwh" && { echo "scratch_root: refused $p: under the passwd home" >&2; return 1; }\n', '', "home location check (the R3-1 bug)"),
    ("M7_symlink_not_resolved", SH, 'p="$(realpath -m -- "$r")" || return 1', 'p="$r"', "symlink resolution"),
    ("M8_budget_check_removed", SH, 'if [ "$need" -gt $(( free - floor )) ]; then', 'if false; then', "budget check"),
    ("M9_tmp_not_refused", SH, '  under "$p" /tmp && { echo "scratch_root: refused $p: under /tmp" >&2; return 1; }\n', '', "/tmp refusal"),
    ("M10_declared_exemption_removed", SH, '  if [ "$declared" = 1 ]; then', '  if false; then', "declared work location exemption"),
    ("M11_copy_uses_tmpdir", SH, 'if [ "$mode" = scratch ]; then\n  t=', 'if true; then\n  t=', "copy mode never uses TMPDIR"),
    ("M12_conf_overrides_env", SH, 'if [ -z "${STORAGE_FLOOR_MIN_BYTES:-}" ] && [ -z "${STORAGE_FLOOR_PCT:-}" ]; then', 'if true; then', "environment floor wins"),
    ("M13_relative_root_accepted", SH, '    case "$r" in /*) ;; *) continue;; esac\n', '', "relative declared root refused"),
    ("M14_pct_ignored", SH, '[ -n "$fp" ] && export STORAGE_FLOOR_PCT="$fp"', ':', "config percentage"),
    ("M15_invented_default_floor", SH, 'floor="$(storage_floor_bytes "$base")"; frc=$?', 'floor="$(STORAGE_FLOOR_MIN_BYTES=${STORAGE_FLOOR_MIN_BYTES:-21474836480} storage_floor_bytes "$base")"; frc=$?', "no invented floor"),
    ("M16_volumes_ignored", SH, '  for r in ${roots[@]+"${roots[@]}"}; do', '  for r in ${roots[0]:-}; do', "HELIX_WORK_VOLUMES / FILE"),
    ("P1_signal_handlers_removed", PY, '            signal.signal(s, _on_signal)', '            pass', "signal cleanup"),
    ("P2_atexit_removed", PY, '            atexit.register(_cleanup_all)\n', '            pass\n', "atexit cleanup"),
    ("P3_ownership_check_removed", PY, ' or r not in _made:', ':', "removal ownership guard"),
    ("P4_children_not_stopped", PY, '        _stop_descendants()\n    except Exception:  # a failure', '        pass\n    except Exception:  # a failure', "descendants stopped"),
    ("P5_blind_mapped_to_1", PY, 'print("BLIND " + str(e), file=sys.stderr)\n        sys.exit(2)', 'print("BLIND " + str(e), file=sys.stderr)\n        sys.exit(1)', "BLIND exit code"),
    ("P6_copy_flag_dropped", PY, 'return _make(["--copy"] + (["--skip-undeclared"] if skip_undeclared else []), prefix, need_bytes)', 'return _make((["--skip-undeclared"] if skip_undeclared else []), prefix, need_bytes)', "copy base"),
    ("P8_symlink_followed", PY, 'if os.path.islink(path) or not os.path.isdir(r)', 'if not os.path.isdir(r)', "removal does not follow links"),
    # --- reviewer-authored mutants of review round 4 (R4-1), adopted verbatim
    ("RM1_pwhome_not_resolved", SH, 'pwh="$(realpath -m -- "$pwh")"\n', ':\n', "passwd home compared unresolved (symlinked home)"),
    ("RM2_tmp_check_unresolved", SH, '  under "$p" /tmp && {', '  under "$r" /tmp && {', "/tmp refusal judged on the unresolved path"),
    ("RM3_getent_fail_open", SH, '[ -n "$pwh" ] || { echo "scratch_root: cannot resolve the passwd home (refusing, conservative default)" >&2; exit 2; }',
     '[ -n "$pwh" ] || pwh=/nonexistent-home', "no passwd entry: fail open"),
    ("RM4_under_prefix_overbroad", SH, '  case "$1/" in "$2"/*|"$2/") return 0;; esac; return 1; }',
     '  case "$1/" in "$2"*) return 0;; esac; return 1; }', "prefix match without the slash (over-refusal)"),
    ("RM5_df_failure_exit1", SH, 'cannot measure free space of $base" >&2; exit 2; }', 'cannot measure free space of $base" >&2; exit 1; }', "df failure reported as refused"),
    ("RM6_pwhome_from_HOME", SH, 'pwh="$(getent passwd "$(id -u)" | cut -d: -f6)"', 'pwh="$HOME"', "passwd home taken from $HOME"),
    ("RM8_declared_exempt_from_tmp", SH, '  under "$p" /tmp && { echo "scratch_root: refused $p: under /tmp" >&2; return 1; }\n  if [ "$declared" = 1 ]; then',
     '  if [ "$declared" = 1 ]; then', "declared root exempt from the /tmp refusal"),
    ("RP1_direct_children_only", PY, '                out.append(k)\n                todo.append(k)\n', '                out.append(k)\n', "descendant walk not recursive"),
    ("RP2_killpg", PY, '                os.kill(p, sig)\n', '                g = os.getpgid(p)\n                if g > 1:\n                    os.killpg(g, sig)\n', "process-group kill instead of single pids"),  # killpg-gate:allow mutant text for the scratch_root.py copy: a process-group kill of a pgid guarded by g > 1; applied to a copy whose os.kill and os.killpg run under the injected containment guard of with_guard()
    ("RP3_no_grace", PY, 'end = time.monotonic() + 15', 'end = time.monotonic() + 0', "no grace window before SIGKILL"),
    ("RP4_zombie_not_skipped", PY, '            if rest[0] == "Z":  # a zombie is dead: it only waits for its parent to reap it\n                continue\n', '', "zombies counted as live"),
    ("RP5_walk_parent_tree", PY, '        pids = _descendants(os.getpid())\n', '        pids = _descendants(os.getppid())\n', "walk widened to the parent's tree"),
    ("RP7_codes_swapped", PY, 'cls = ScratchRefused if p.returncode == 1 else ScratchSkip if p.returncode == 77 else ScratchBlind', 'cls = ScratchBlind if p.returncode == 1 else ScratchSkip if p.returncode == 77 else ScratchRefused', "exit-code classes swapped"),
    # --- reviewer-authored mutants of review round 5 (R5-1..R5-6), adopted verbatim in effect, plus mutants this author derived from the decision inventory
    ("V1_checkout_unresolved", SH, '  under "$p" "$repo" && { echo "scratch_root: refused $p: inside the repository checkout" >&2; return 1; }', '  under "$r" "$repo" && { echo "scratch_root: refused $p: inside the repository checkout" >&2; return 1; }', "checkout check on the unresolved path (R5-1)"),
    ("V1b_checkout_declared_unresolved", SH, 'under "$p" "$repo" && ! under "$p" "$repo/.helix/work" &&', 'under "$r" "$repo" && ! under "$r" "$repo/.helix/work" &&', "declared-root checkout check on the unresolved path (R5-1)"),
    ("V3_chmod_follows_links", PY, '            if not os.path.islink(p):', '            if True:', "cleanup chmods symlinks (R5-4)"),
    ("V6_mode_777", SH, "printf '%s\\n' \"$d\"", "chmod 0777 -- \"$d\"; printf '%s\\n' \"$d\"", "scratch directory world-writable (R5-6)"),
    ("V7_fixed_name", SH, 'd="$(mktemp -d -- "$base/${prefix}XXXXXXXX")"', 'd="$(mkdir -p -- "$base/${prefix}shared" && echo "$base/${prefix}shared")"', "fixed directory name, two callers share it (R5-5)"),
    ("V9_prefix_ownership", PY, ' or r not in _made:', ' or not any(r.startswith(m) for m in _made):', "ownership guard by string prefix (R5-2)"),
    ("R2_01_basename_ownership", PY, ' or r not in _made:', ' or os.path.basename(r) not in [os.path.basename(m) for m in _made]:', "reviewer R2_01 (S2-2): ownership judged by basename only"),
    # --- storage_budget.sh: ONE validated parser, every comparison reads normalised decimals (review hdr_s3 R3-3/R3-4/R3-7). One mutant per parse and comparison site.
    ("SBN1_cap_19_digits", SB, '    [ "${#s}" -le 18 ] || return 1\n', '    [ "${#s}" -le 19 ] || return 1\n', "R3-7: the digit cap raised to 19 (a 19-digit value wraps)"),
    ("SBN2_leading_zeros_kept", SB, '    local s="${1#"${1%%[!0]*}"}"\n    [ -n "$s" ] || s=0\n', '    local s="$1"\n    [ -n "$s" ] || s=0\n', "S2-1: leading zeros not stripped (050 stays 050 and is read as octal downstream)"),
    ("SBN3_zero_fallback_dropped", SB, '    [ -n "$s" ] || s=0\n', '', "000 normalises to the empty string"),
    ("SBN4_empty_accepted", SB, "    case \"${1:-}\" in ''|*[!0-9]*) return 1 ;; esac\n    local s=", "    case \"${1:-}\" in *[!0-9]*) return 1 ;; esac\n    local s=", "an empty value passes the parser"),
    ("SBN5_nondigit_accepted", SB, "    case \"${1:-}\" in ''|*[!0-9]*) return 1 ;; esac\n    local s=", "    case \"${1:-}\" in '') return 1 ;; esac\n    local s=", "hex, a sign, whitespace pass the parser"),
    ("SBK1_kbound_raised", SB, '[ "$n" -le 9007199254740991 ] || return 1', '[ "$n" -le 9223372036854775807 ] || return 1', "R3-7: the x1024 overflow bound raised to 2^63"),
    ("SBK2_kbound_dropped", SB, '    [ "$n" -le 9007199254740991 ] || return 1\n', '', "R3-7: no overflow bound before x1024"),
    ("SBK3_k_raw_value", SB, '    n="$( _storage_norm "${1:-}" )" || return 1\n', '    n="${1:-}"\n', "the 1024-block value used unparsed"),
    ("SBD1_df_gnu_raw", SB, '    if n="$( _storage_norm "$v" )"; then printf \'%s\\n\' "$n"; return 0; fi\n    # an all-digit', '    if _storage_is_uint "$v"; then printf \'%s\\n\' "$v"; return 0; fi\n    # an all-digit', "df -B1 value printed as read (a padded value keeps its zeros)"),
    ("SBD4_df_overlong_rescued", SB, '    case "$v" in \'\'|*[!0-9]*) : ;; *) return 1 ;; esac\n', '', "R3-7: an overlong df -B1 number is replaced by the POSIX form's answer"),
    ("SBD2_dfPk_octal", SB, '    if v="$( _storage_k_to_bytes "$v" )"; then printf \'%s\\n\' "$v"; return 0; fi\n    rc=1', '    if _storage_is_uint "$v"; then printf \'%s\\n\' "$(( v * 1024 ))"; return 0; fi\n    rc=1', "R3-4 (reviewer R3_07): df -Pk fallback read as octal"),
    ("SBD3_dfPk_no_bound", SB, '    if v="$( _storage_k_to_bytes "$v" )"; then printf \'%s\\n\' "$v"; return 0; fi\n    rc=1', '    if _storage_is_uint "$v"; then printf \'%s\\n\' "$(( 10#$v * 1024 ))"; return 0; fi\n    rc=1', "R3-7: df -Pk fallback multiplied without the overflow bound"),
    ("SBU1_du_gnu_raw", SB, '        if v="$( _storage_norm "$v" )"; then printf \'%s\\n\' "$v"; return 0; fi\n', '        if _storage_is_uint "$v"; then printf \'%s\\n\' "$v"; return 0; fi\n', "du total printed as read"),
    ("SBU2_dusk_octal", SB, '    if v="$( _storage_k_to_bytes "$v" )"; then printf \'%s\\n\' "$v"; return 0; fi\n    _storage_diag', '    if _storage_is_uint "$v"; then printf \'%s\\n\' "$(( v * 1024 ))"; return 0; fi\n    _storage_diag', "R3-4 (reviewer R3_19): du -sk fallback read as octal"),
    ("SBU3_dusk_no_bound", SB, '    if v="$( _storage_k_to_bytes "$v" )"; then printf \'%s\\n\' "$v"; return 0; fi\n    _storage_diag', '    if _storage_is_uint "$v"; then printf \'%s\\n\' "$(( 10#$v * 1024 ))"; return 0; fi\n    _storage_diag', "R3-7: du -sk fallback multiplied without the overflow bound"),
    ("SBF1_abs_raw", SB, '        abs="$( _storage_norm "$abs" )" ||', '        _storage_is_uint "$abs" ||', "the absolute floor printed as read"),
    ("SBF2_pct_octal", SB, '        pct="$( _storage_norm "$pct" )" ||', '        _storage_is_uint "$pct" ||', "S2-1: STORAGE_FLOOR_PCT=050 read as octal 40 (fail open)"),
    ("SBF3_pct_lo_zero", SB, '[ "$pct" -lt 1 ]', '[ "$pct" -lt 0 ]', "a percentage of 0 declares a floor of 0"),
    ("SBF4_pct_hi_100", SB, '[ "$pct" -gt 99 ]', '[ "$pct" -gt 100 ]', "a percentage of 100 accepted"),
    ("SBF5_pct_overflow_unguarded", SB, '        [ "$total" -le $(( 9223372036854775807 / pct )) ] || { _storage_diag "storage_floor_bytes: volume total \'$total\' too large for a percentage floor"; return "$STORAGE_UNKNOWN"; }\n', '', "R3-7: total x pct wraps into a small floor"),
    ("SBF6_pct_overflow_100", SB, '9223372036854775807 / pct ))', '9223372036854775807 / 100 ))', "overflow bound computed for 100 percent (over-refuses a volume that fits)"),
    ("SBF7_pct_bound_worst_case", SB, '9223372036854775807 / pct ))', '9223372036854775807 / 99 ))', "review hdr_s4 F6: the bound is the worst case 99, not the declared percentage"),
    ("SBF8_pct_bound_plus_one", SB, '9223372036854775807 / pct ))', '9223372036854775807 / pct + 1 ))', "review hdr_s4 F6: the bound is one above the exact value (the product wraps by one step)"),
    ("SRB1_sr_pct_bound_worst_case", SH, '9223372036854775807 / pp ))', '9223372036854775807 / 99 ))', "review hdr_s4 F6: scratch_root.sh bound is the worst case 99"),
    ("SRB3_sr_pct_bound_dropped", SH, '  if [ "$pp" -ge 1 ] && [ "$pp" -le 99 ] && [ "$((10#$tot))" -gt $(( 9223372036854775807 / pp )) ]; then\n    echo "scratch_root: the volume size \'$tot\' is not usable for a percentage floor" >&2; exit 2\n  fi\n', '', "review hdr_s4 F6: scratch_root.sh pre-check dropped (the message-asserting stub test sees it)"),
    ("SRB4_sr_pct_gate_ge0", SH, '  if [ "$pp" -ge 1 ] && [ "$pp" -le 99 ] && [ "$((10#$tot))"', '  if [ "$pp" -ge 0 ] && [ "$pp" -le 99 ] && [ "$((10#$tot))"', "N8 review hdr_r5: the pre-check divides by a zero percentage (stderr noise only; the exit code is the same)"),
    ("SRB5_sr_pct_octal", SH, '  pp=$((10#${STORAGE_FLOOR_PCT}))', '  pp=$((${STORAGE_FLOOR_PCT}))', "N8 review hdr_r5: 08 and 09 read as invalid octal in the pre-check (stderr noise only)"),
    ("PJ1_bool_accepted", PY, '    if isinstance(need_bytes, int) and not isinstance(need_bytes, bool):\n        need = str(need_bytes)', '    if isinstance(need_bytes, int):\n        need = str(int(need_bytes))', "review hdr_s4 F12: True is read as the integer 1 (str(True) alone is not digits, so the condition alone is equivalent)"),
    ("PJ2_float_truncated", PY, '    elif isinstance(need_bytes, float) and need_bytes.is_integer():', '    elif isinstance(need_bytes, float):', "review hdr_s4 F12: 5.9 is truncated to 5 (and nan/inf raise a bare ValueError)"),
    ("PJ3_nonascii_digit_accepted", PY, 'need.isascii() and need.isdigit()', 'need.isdigit()', "review hdr_s4 F12: a non-ASCII digit passes the Python front end"),
    ("SBC1_floor_le", SB, '    if [ "$free" -lt "$floor" ]; then\n        _storage_diag "free-space floor VIOLATED for \'$path\'', '    if [ "$free" -le "$floor" ]; then\n        _storage_diag "free-space floor VIOLATED for \'$path\'', "equality violates the floor"),
    ("SBC2_floor_arith_compare", SB, '    if [ "$free" -lt "$floor" ]; then\n        _storage_diag "free-space floor VIOLATED for \'$path\'', '    if (( free < floor )); then\n        _storage_diag "free-space floor VIOLATED for \'$path\'', "R3-3 (reviewer): the floor compared with (( )) on the normalised operands"),
    ("SBB1_budget_ge", SB, '    if [ "$used" -gt "$cap" ]; then', '    if [ "$used" -ge "$cap" ]; then', "usage equal to the budget is over"),
    ("SBB2_budget_arith_compare", SB, '    if [ "$used" -gt "$cap" ]; then', '    if (( used > cap )); then', "the budget compared with (( )) on the normalised operands"),
    ("SBB3_cap_raw", SB, '    cap="$( _storage_norm "$cap" )" ||', '    _storage_is_uint "$cap" ||', "the budget cap compared as read"),
    ("SBE1_depth_raw", SB, '    depth="$( _storage_norm "$depth" )" ||', '    _storage_is_uint "$depth" ||', "the scan depth passed to find as read"),
    ("SBP1_pre_floor_le", SB, '    if [ "$free" -lt "$floor" ]; then\n        _storage_diag "free-space floor VIOLATED for \'$vol\'', '    if [ "$free" -le "$floor" ]; then\n        _storage_diag "free-space floor VIOLATED for \'$vol\'', "preflight: equality violates the floor"),
    ("SBP2_pre_floor_arith", SB, '    if [ "$free" -lt "$floor" ]; then\n        _storage_diag "free-space floor VIOLATED for \'$vol\'', '    if (( free < floor )); then\n        _storage_diag "free-space floor VIOLATED for \'$vol\'', "preflight: the floor compared with (( )) on the normalised operands"),
    ("SBP3_pre_budget_ge", SB, '[ "$used" -gt "$budget" ]', '[ "$used" -ge "$budget" ]', "preflight: usage equal to the budget is over"),
    ("SBP4_pre_budget_arith", SB, '[ "$used" -gt "$budget" ]', '(( used > budget ))', "preflight: the budget compared with (( )) on the normalised operands"),
    ("SBP5_pre_budget_raw", SB, '            budget="$( _storage_norm "$budget" )" ||', '            _storage_is_uint "$budget" ||', "preflight: the budget used as read"),
    # --- reviewer-authored mutants of review round 3 (hdr_s3), adopted verbatim; the SB ones are re-expressed above for the new parser
    ("R3_01_walk_parent_chmod", PY, 'for dp, dn, _ in os.walk(r):', 'for dp, dn, _ in os.walk(os.path.dirname(r)):', "reviewer R3_01 (R3-2): cleanup chmod-walks the PARENT of the base (modes of foreign dirs changed)"),
    ("R3_02_chmod_parent", PY, 'os.chmod(r, 0o700)  # the base itself', 'os.chmod(os.path.dirname(r), 0o700)  # the base itself', "reviewer R3_02: the parent of the base is chmodded instead of the base"),
    ("R3_03_rmtree_parent", PY, 'shutil.rmtree(r, ignore_errors=True)', 'shutil.rmtree(os.path.dirname(r), ignore_errors=True)', "reviewer R3_03: deletion root is the PARENT of the base"),
    ("R3_05_budget_ignores_floor", SH, 'if [ "$need" -gt $(( free - floor )) ]; then', 'if [ "$need" -gt $(( free )) ]; then', "reviewer R3_05: budget compared with free, not with free above the floor"),
    ("R3_15_leaf_755", SH, 'chmod 700 -- "$d" ||', 'chmod 755 -- "$d" ||', "reviewer R3_15: leaf chmodded 0755"),
    ("R3_17_all_dot_prefix_refused", SH, '|*/*|-*|..*) echo', '|*/*|-*|.*) echo', "reviewer R3_17: every dot prefix refused (over-refusal)"),
    ("R3_18_overflow_unmapped", PY, '    elif isinstance(need_bytes, float) and need_bytes.is_integer():', '    elif isinstance(need_bytes, float) and need_bytes == need_bytes:', "reviewer R3_18 (R3-5): need_bytes=inf reaches int() and raises a bare OverflowError (re-expressed for the strict front end)"),
    ("V10_no_relist", PY, '    for sig in (signal.SIGTERM, signal.SIGKILL):\n        pids = _descendants(os.getpid())\n', '    first = _descendants(os.getpid())\n    for sig in (signal.SIGTERM, signal.SIGKILL):\n        pids = first\n', "SIGKILL pass reuses the SIGTERM list (R5-3)"),
    ("V11_no_uid_filter", PY, '            if os.stat("/proc/%s" % n).st_uid != me:\n                continue\n', '', "descendant walk without the uid filter (R5-15)"),
    # --- derived by this author across the inventory (docs/findings/scratch_root_decision_inventory_2026-12-18.md)
    ("N1_home_check_unresolved", SH, 'under "$p" "$pwh" && {', 'under "$r" "$pwh" && {', "passwd-home check on the unresolved path"),
    ("N2_root_home_not_special", SH, '[ "$2" = / ] && return 0', 'false', "a passwd home of / matches nothing (R5-13)"),
    ("N4_tmpdir_default_home", SH, 't="${TMPDIR:-/tmp}"', 't="${TMPDIR:-$HOME}"', "unset TMPDIR falls back to HOME"),
    ("N5_conf_min_ignored", SH, '[ -n "$fm" ] && export STORAGE_FLOOR_MIN_BYTES="$fm"', ':', "config STORAGE_FLOOR_MIN_BYTES ignored"),
    ("N7_need_letters_ok", SH, 'case "$need" in ""|*[!0-9]*)', 'case "$need" in ""|*[!0-9a-z]*)', "NEED_BYTES with letters accepted"),
    ("N8_free_below_floor_unchecked", SH, 'if [ "$free" -lt "$floor" ]; then echo', 'if false; then echo', "free < floor not checked on its own"),
    ("N10_copy_subdir_tmp", SH, "sub=tmp; [ \"$mode\" = copy ] && sub=copies", "sub=tmp", "copy base placed in <root>/tmp"),
    ("N11_volumes_split_comma", SH, 'IFS=: read -r -a _v <<<"$vols"', 'IFS=, read -r -a _v <<<"$vols"', "HELIX_WORK_VOLUMES split on a comma"),
    ("N12_file_readable_unchecked", SH, '[ -r "$HELIX_WORK_DIR_FILE" ]', 'true', "readability of HELIX_WORK_DIR_FILE not tested"),
    ("N14_template_short", SH, '${prefix}XXXXXXXX', '${prefix}XXXXXX', "shorter random suffix"),
    ("N15_base_not_resolved", SH, 'base="$(realpath -m -- "$t")"', 'base="$t"', "TMPDIR printed through its link"),
    ("N16_declared_base_not_resolved", SH, 'c="$(realpath -m -- "$r/$sub")"', 'c="$r/$sub"', "declared root printed through its link"),
    ("N17_ancestor_stop_dropped", SH, 'while [ ! -e "$a" ] && [ "$a" != / ]; do', 'while [ ! -e "$a" ]; do', "ancestor walk without the root stop"),
    ("N18_ancestor_dir_unchecked", SH, 'if ! { [ -d "$a" ] && [ -w "$a" ] && [ -x "$a" ]; }; then', 'if ! { [ -w "$a" ] && [ -x "$a" ]; }; then', "ancestor not required to be a directory"),
    ("N19_ancestor_write_unchecked", SH, 'if ! { [ -d "$a" ] && [ -w "$a" ] && [ -x "$a" ]; }; then', 'if ! { [ -d "$a" ] && [ -x "$a" ]; }; then', "ancestor not required to be writable"),
    ("N20_ancestor_search_unchecked", SH, 'if ! { [ -d "$a" ] && [ -w "$a" ] && [ -x "$a" ]; }; then', 'if ! { [ -d "$a" ] && [ -w "$a" ]; }; then', "ancestor not required to be searchable"),
    ("N21_getent_by_name", SH, 'getent passwd "$(id -u)"', 'getent passwd "$(id -un)"', "passwd entry looked up by name"),
    ("N22_pw_field5", SH, 'cut -d: -f6', 'cut -d: -f5', "gecos instead of home"),
    ("N23_mktemp_failure_ignored", SH, '|| { echo "scratch_root: cannot create a directory in $base" >&2; exit 2; }', '|| :', "failed mktemp not an error"),
    ("N24_mkdir_failure_ignored", SH, '|| { echo "scratch_root: cannot create $base" >&2; exit 2; }', '|| :', "failed mkdir of the base not an error"),
    ("N25_skip_reason_text", SH, 'echo "scratch_root: SKIP reason=work_dir_undeclared', 'echo "scratch_root: SKIP reason=other', "SKIP reason text changed"),
    ("N26_repo_from_cwd", SH, 'repo="$(cd "$HERE/../.." && pwd -P)"', 'repo="$(pwd -P)"', "checkout derived from the current directory"),
    ("N27_helixwork_prefix_by_name", SH, '! under "$p" "$repo/.helix/work" &&', '! case "$p" in "$repo/.helix/work"*) true;; *) false;; esac &&', ".helix/work allowed by name prefix (.helix/workx)"),
    ("N28_floor_checked_after_budget_only", SH, 'if [ "$free" -lt "$floor" ]; then echo "scratch_root: free-space floor not met on $base (free $free, floor $floor)" >&2; exit 1; fi', ':', "floor message path removed"),
    ("N30_py_realpath_dropped", PY, 'base = os.path.realpath(p.stdout.strip())', 'base = p.stdout.strip()', "printed base registered unresolved"),
    ("N31_py_empty_output_ok", PY, 'if p.returncode != 0 or not p.stdout.strip():', 'if p.returncode != 0:', "rc 0 with empty output accepted"),
    ("N32_py_made_not_forgotten", PY, '        _made.remove(r)', '        pass', "remove() does not forget the path"),
    ("N33_py_rm_unresolved", PY, '        r = os.path.realpath(path)\n        if os.path.islink(path)', '        r = path\n        if os.path.islink(path)', "removal judged on the unresolved spelling"),
    ("N34_py_base_chmod_dropped", PY, '        os.chmod(r, 0o700)  # the base itself', '        pass  # the base itself', "base made accessible before the walk"),
    ("N35_py_chmod_000", PY, 'os.chmod(p, 0o700)', 'os.chmod(p, 0o000)', "subdirectories left unreadable"),
    ("N36_py_walk_follows_links", PY, 'for dp, dn, _ in os.walk(r):', 'for dp, dn, _ in os.walk(r, followlinks=True):', "walk follows symlinks"),
    ("N37_py_rmtree_raises", PY, 'shutil.rmtree(r, ignore_errors=True)', 'shutil.rmtree(r)', "cleanup raises on a failing removal"),
    ("N38_py_signal_code", PY, 'os._exit(128 + n)', 'os._exit(n)', "signal exit code"),
    ("N39_py_hup_dropped", PY, 'for s in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):', 'for s in (signal.SIGTERM, signal.SIGINT):', "SIGHUP not handled"),
    ("N40_py_rindex", PY, 's.rindex(")")', 's.index(")")', "stat parsed from the first ')'"),
    ("N41_py_ppid_field", PY, 'ppid = int(rest[1])', 'ppid = int(rest[2])', "process group read as the parent"),
    ("S27_py_need_valueerror_unmapped", PY, '        raise ScratchBlind("need_bytes %r is not a non-negative integer" % (need_bytes,))', '        raise ValueError("need_bytes %r is not a non-negative integer" % (need_bytes,))', "a non-integer NEED_BYTES raises a bare ValueError instead of ScratchBlind (S2-7)"),
    ("N42_py_float_need", PY, 'str(int(need_bytes))', 'str(need_bytes)', "NEED_BYTES passed without int()"),
    ("N43_py_args_swapped", PY, '*args, prefix, need]', '*args, need, prefix]', "PREFIX and NEED_BYTES swapped"),
    ("N44_py_no_capture", PY, 'capture_output=True, text=True)', 'text=True)', "library output not captured"),
    ("N45_py_blind_to_stdout", PY, 'print("BLIND " + str(e), file=sys.stderr)', 'print("BLIND " + str(e), file=sys.stdout)', "BLIND reported on stdout"),
    ("N47_py_owner_guard_dropped", PY, '    if _owner != os.getpid():  # a forked child inherits', '    if False:  # a forked child inherits', "forked child cleans the parent's bases (R5-14)"),
    ("N48_py_owner_reset_dropped", PY, '            del _made[:]  # forked child', '            pass  # forked child', "forked child keeps the parent's list (R5-14)"),
    ("N49_py_owner_always_first", PY, '        first = _owner is None\n', '        first = True\n', "handlers registered again in a forked child"),
    ("N50_py_sigterm_wait_only_if_pids", PY, 'if sig == signal.SIGTERM and pids:', 'if sig == signal.SIGTERM:', "grace wait also without pids"),
    ("N51_py_k_gt_0", PY, 'if k > 1 and k != os.getpid()', 'if k > 0 and k != os.getpid()', "pid 1 may be listed"),
    # --- callers (tests/agents/pi/test_pi_live_matrix_logic.sh), R5-7
    ("C1_caller_dir_check_dropped", CAL, '[ -d "$own" ] || {', '[ -n "$own" ] || {', "caller accepts a missing directory"),
    ("C2_caller_refusal_exit0", CAL, "refusing\" >&2; exit 2; }", "refusing\" >&2; exit 0; }", "caller refuses an empty path with exit 0"),
    ("C3_caller_rc_passthrough", CAL, '[ "$rc" = 0 ] || exit "$rc"', '[ "$rc" = 0 ] || exit 1', "caller maps every library code to 1"),
    ("C4_caller_skip_dropped", CAL, '[ "$rc" = 77 ] && {', '[ "$rc" = 78 ] && {', "caller does not treat 77 as SKIP"),
    ("C5_caller_cleanup_any_dir", CAL, '*/pi_logic_tmp.*) rm -rf', '*) rm -rf', "caller removes a directory whose name does not carry its prefix"),
    ("C6_caller_tmpdir_not_passed", CAL, 'TMPDIR="$own" python3', 'python3', "suite not run in the library's directory"),
    ("C7_caller_cleanup_dropped", CAL, 'trap cleanup EXIT', ':', "directory not removed at exit"),
    ("S1_skip_always", SH, '[ "$skip_undeclared" = 1 ] && [ "${#roots[@]}" = 0 ]', '[ "${#roots[@]}" = 0 ]', "SKIP even when not asked"),
    ("S2_skip_when_declared", SH, '[ "$skip_undeclared" = 1 ] && [ "${#roots[@]}" = 0 ]', '[ "$skip_undeclared" = 1 ]', "SKIP although a location was declared (and refused)"),
    ("S3_flag_ignored", SH, '--skip-undeclared) skip_undeclared=1; shift;;', '--skip-undeclared) skip_undeclared=0; shift;;', "flag parsed and ignored"),
    ("S4_skip_class_missing", PY, 'ScratchSkip if p.returncode == 77 else ScratchBlind', 'ScratchBlind', "exit 77 not mapped to the skip class"),
    ("S5_skip_exit_code", PY, '        sys.exit(77)', '        sys.exit(0)', "SKIP exits 0 (a pass)"),
    ("S6_base_flag_dropped", PY, 'return _make(["--skip-undeclared"] if skip_undeclared else [], prefix, need_bytes)', 'return _make([], prefix, need_bytes)', "flag not passed in scratch mode"),
    ("S7_copy_flag_dropped", PY, '["--copy"] + (["--skip-undeclared"] if skip_undeclared else [])', '["--copy"]', "flag not passed in copy mode"),
    # --- derived for the whole decision surface (R4-1, class enumeration)
    ("D1_sigkill_pass_removed", PY, 'for sig in (signal.SIGTERM, signal.SIGKILL):', 'for sig in (signal.SIGTERM,):', "no SIGKILL pass"),
    ("D2_sigterm_pass_removed", PY, 'for sig in (signal.SIGTERM, signal.SIGKILL):', 'for sig in (signal.SIGKILL,):', "no SIGTERM pass (no grace at all)"),
    ("D3_self_not_excluded", PY, 'if k > 1 and k != os.getpid() and k not in out:', 'if k > 1 and k not in out:', "own pid not excluded from the walk"),
    ("D4_repo_declared_root_allowed", SH, 'under "$p" "$repo" && ! under "$p" "$repo/.helix/work" &&', 'false &&', "declared root inside the checkout accepted (R4-3)"),
    ("D5_helixwork_area_overbroad", SH, '! under "$p" "$repo/.helix/work" &&', '! under "$p" "$repo/.helix" &&', "the whole .helix directory allowed for a declared root inside the checkout"),
    ("D6_unwritable_not_checked", SH, 'if ! { [ -d "$a" ] && [ -w "$a" ] && [ -x "$a" ]; }; then', 'if false; then', "unwritable root not detected (R4-5)"),
    ("D7_writable_check_exit1", SH, 'is not a writable directory)" >&2; exit 2', 'is not a writable directory)" >&2; exit 1', "unwritable root reported as refused"),
    ("D8_floor_boundary", SH, 'if [ "$free" -lt "$floor" ]; then', 'if [ "$free" -le "$floor" ]; then', "free == floor refused"),
    ("D9_file_blank_line", SH, "sed -n '1{/^[[:space:]]*$/d;p;q}'", "sed -n '1{p;q}'", "blank or blanks-only first line of HELIX_WORK_DIR_FILE taken as a declaration (R5-9)"),
    ("D10_vols_before_file", SH, '  if [ -f "$HELIX_WORK_DIR_FILE" ] && [ -r "$HELIX_WORK_DIR_FILE" ]; then', '  if false; then', "HELIX_WORK_DIR_FILE ignored"),
    ("D11_workdir_ignored", SH, '[ -n "${HELIX_WORK_DIR:-}" ] && roots+=("$HELIX_WORK_DIR")', ':', "HELIX_WORK_DIR ignored"),
    ("D12_floor_rc_ignored", SH, '[ "$frc" = 0 ] || {', '[ "$frc" = 99 ] || {', "unusable floor not refused"),
    ("D13_empty_need_accepted", SH, 'case "$need" in ""|*[!0-9]*)', 'case "$need" in *[!0-9]*)', "empty budget accepted"),
    ("D14_slash_prefix_accepted", SH, 'case "$prefix" in ""|*/*|-*|..*)', 'case "$prefix" in ""|-*|..*)', "prefix with a slash accepted"),
    ("D15_exact_root_accepted", SH, '  case "$1/" in "$2"/*|"$2/") return 0;; esac; return 1; }', '  case "$1/" in "$2"/*) return 0;; esac; return 1; }',
     "second pattern of under() dropped (equivalent: \"$1/\" equals \"$2/\" only when \"$2\"/* matches it, the star matches the empty string)"),
    # --- structural round S1 (review hdr_s1): numeric inputs, trailing arguments, created modes, cleanup-path os calls
    ("RS01_base_mkdir_0777", SH, '( umask 077; mkdir -p -- "$base" ) ||', 'mkdir -p -m 0777 -- "$base" ||', "reviewer RS01: the base (last component) world-writable"),
    ("RS03_confval_last_line", SH, '| head -n1; }', '| tail -n1; }', "reviewer RS03: a duplicated config key, the LAST line wins"),
    ("RS11_negative_need_allowed", SH, 'case "$need" in ""|*[!0-9]*)', 'case "$need" in ""|*[!0-9-]*)', "reviewer RS11: a negative NEED_BYTES accepted"),
    ("RS12_volumes_split_on_space", SH, 'IFS=: read -r -a _v <<<"$vols"', 'read -r -a _v <<<"${vols//:/ }"', "reviewer RS12: HELIX_WORK_VOLUMES split on blanks too"),
    ("RS15_trailing_args_ignored", SH, '[ "$#" -le 2 ] ||', '[ "$#" -le 3 ] ||', "reviewer RS15: three positionals tolerated"),
    ("RP05_cleanup_first_only", PY, 'for m in list(_made):', 'for m in list(_made)[:1]:', "reviewer RP05: only the first base removed at exit"),
    ("RP08_no_stop_without_bases", PY, '    try:\n        _stop_descendants()\n    except Exception:', '    try:\n        _made and _stop_descendants()\n    except Exception:', "reviewer RP08: descendants not stopped when no base remains"),
    ("RP11_rm_chmod_unguarded", PY, '            try:\n                if not os.path.islink(p):\n                    os.chmod(p, 0o700)\n            except OSError:\n                pass\n', '            if not os.path.islink(p):\n                os.chmod(p, 0o700)\n', "reviewer RP11 (the S1-2 trigger): the subdirectory chmod unguarded again"),
    # numeric-input class (S1-1): every comparison and every arithmetic operand
    ("NM1_digits_limit_19", SH, '[ "${#s}" -le 18 ]; }', '[ "${#s}" -le 19 ]; }', "19 significant digits accepted as a number"),
    ("NM2_digits_limit_17", SH, '[ "${#s}" -le 18 ]; }', '[ "${#s}" -le 17 ]; }', "an 18-digit number refused as too large"),
    ("NM3_zeros_not_stripped", SH, 'local s="${1#"${1%%[!0]*}"}"', 'local s="$1"', "leading zeros counted as significant digits"),
    ("NM4_free_not_validated", SH, 'sr_u63 "$floor" && sr_u63 "$free" ||', 'sr_u63 "$floor" ||', "the measured free space not validated"),
    ("NM5_floor_not_validated", SH, 'sr_u63 "$floor" && sr_u63 "$free" ||', 'sr_u63 "$free" ||', "the floor read from the floor library not validated"),
    ("NM6_octal_floor", SH, 'floor=$((10#$floor)); free=$((10#$free))', 'floor=$((floor)); free=$((10#$free))', "a floor with leading zeros read as octal"),
    ("NM7_octal_free", SH, 'floor=$((10#$floor)); free=$((10#$free))', 'floor=$((10#$floor)); free=$((free))', "free space with leading zeros read as octal"),
    ("NM8_tot_not_validated", SH, '  sr_u63 "$tot" || { echo "scratch_root: the volume size \'$tot\' is not usable for a percentage floor" >&2; exit 2; }\n', '', "the volume size not validated for a percentage floor"),
    ("NM9_tot_bound_lt", SH, '[ "$((10#$tot))" -gt $(( 9223372036854775807 / pp )) ]', '[ "$((10#$tot))" -ge $(( 9223372036854775807 / pp )) ]', "volume size exactly at the wrap bound refused"),
    ("NM10_tot_bound_100", SH, '9223372036854775807 / pp ))', '9223372036854775807 / 100 ))', "wrap bound computed for 100 percent"),
    ("NM11_tot_bound_pp_minus_1", SH, '9223372036854775807 / pp ))', '9223372036854775807 / (pp - 1) ))', "wrap bound one percentage point too large"),
    ("NM12_tot_check_always", SH, 'if [ -z "${STORAGE_FLOOR_MIN_BYTES:-}" ] && [ -n "${STORAGE_FLOOR_PCT:-}" ]; then', 'if [ -n "${STORAGE_FLOOR_PCT:-}" ]; then', "volume size checked although an absolute floor decides"),
    ("NM13_tot_check_dropped", SH, 'if [ -z "${STORAGE_FLOOR_MIN_BYTES:-}" ] && [ -n "${STORAGE_FLOOR_PCT:-}" ]; then', 'if false; then', "the percentage-floor size check dropped"),
    ("NM14_floor_env_not_validated", SH, '[ -z "$_v" ] || sr_u63 "$_v" ||', '[ -z "$_v" ] ||', "the declared floor values not validated before use"),
    ("NM15_need_too_large_exit1", SH, 'NEED_BYTES is too large (more than 18 digits)" >&2; exit 2', 'NEED_BYTES is too large (more than 18 digits)" >&2; exit 1', "an over-long budget reported as refused instead of BLIND"),
    ("NM16_need_not_checked", SH, 'sr_u63 "$need" ||', 'true ||', "NEED_BYTES length not checked"),
    # arguments (S1-5)
    ("AR1_arg_limit_1", SH, '[ "$#" -le 2 ] ||', '[ "$#" -le 1 ] ||', "a valid PREFIX NEED_BYTES pair refused"),
    ("AR2_arg_check_dropped", SH, '[ "$#" -le 2 ] ||', 'true ||', "trailing arguments ignored"),
    ("AR3_dash_prefix_allowed", SH, 'case "$prefix" in ""|*/*|-*|..*)', 'case "$prefix" in ""|*/*|..*)', "a prefix starting with a dash accepted"),
    # created modes (S1-4)
    ("MD4_leaf_chmod_dropped", SH, 'chmod 700 -- "$d" ||', 'true ||', "S2-10: the leaf keeps the mode mktemp gave it"),
    ("AR4_dotdot_prefix_allowed", SH, '|*/*|-*|..*) echo', '|*/*|-*) echo', "S2-9: a prefix starting with two dots accepted"),
    ("MD1_umask_022", SH, '( umask 077; mkdir', '( umask 022; mkdir', "created directories 0755"),
    ("MD2_umask_dropped", SH, '( umask 077; mkdir -p -- "$base" ) ||', 'mkdir -p -- "$base" ||', "created directories follow the caller's umask"),
    ("MD3_umask_000", SH, '( umask 077; mkdir', '( umask 000; mkdir', "created directories world-writable"),
    # configuration error vs nothing declared (S1-8)
    ("FB1_file_bad_never_set", SH, '    file_bad=1  # S1-8', '    file_bad=0  # S1-8', "an unreadable HELIX_WORK_DIR_FILE counts as nothing declared"),
    ("FB2_skip_ignores_file_bad", SH, '[ "${#roots[@]}" = 0 ] && [ "$file_bad" = 0 ]; then', '[ "${#roots[@]}" = 0 ]; then', "SKIP although the declaration file cannot be read"),
    ("FB3_file_test_readable_only", SH, '[ -f "$HELIX_WORK_DIR_FILE" ] && [ -r "$HELIX_WORK_DIR_FILE" ]', '[ -r "$HELIX_WORK_DIR_FILE" ]', "a directory accepted as the declaration file"),
    ("FB4_message_always_undeclared", SH, '  [ "${#roots[@]}" = 0 ] || why=', '  [ "${#roots[@]}" = 0 ] && why=', "message: a refused declared root reported as undeclared"),
    # cleanup path (S1-2, S1-10, S1-11): every os call guarded, per-base isolation, owner guard, registration order
    ("PM1_rm_resolve_unguarded", PY, '    except (OSError, ValueError):\n        return\n    try:\n        os.chmod(r, 0o700)', '    except ZeroDivisionError:\n        return\n    try:\n        os.chmod(r, 0o700)', "realpath/isdir failures raise out of the cleanup"),
    ("PM2_base_chmod_unguarded", PY, '        os.chmod(r, 0o700)  # the base itself may have been made unreadable by the code under test\n    except OSError:\n        pass', '        os.chmod(r, 0o700)  # the base itself may have been made unreadable by the code under test\n    except ZeroDivisionError:\n        pass', "a failing chmod of the base raises"),
    ("PM3_rmtree_unguarded", PY, '        shutil.rmtree(r, ignore_errors=True)\n    except OSError:\n        pass', '        shutil.rmtree(r, ignore_errors=True)\n    except ZeroDivisionError:\n        pass', "a failing rmtree raises"),
    ("PM4_remove_owner_guard_dropped", PY, '    if _owner != os.getpid():\n        return\n    _rm(path)', '    _rm(path)', "remove() in a forked child removes the parent's base"),
    ("PM5_remove_realpath_unguarded", PY, '    except (OSError, ValueError):\n        return\n    if r in _made:', '    except ZeroDivisionError:\n        return\n    if r in _made:', "remove() raises on an unresolvable name"),
    ("PM6_listdir_unguarded", PY, '    except OSError:\n        return []\n    for n in names:', '    except ZeroDivisionError:\n        return []\n    for n in names:', "an unreadable /proc raises out of the descendant walk"),
    ("PM7_stop_unguarded", PY, '        _stop_descendants()\n    except Exception:  # a failure', '        _stop_descendants()\n    except ZeroDivisionError:  # a failure', "a failure while stopping processes strands the bases"),
    ("PM8_base_isolation_dropped", PY, '        try:\n            _rm(m)\n        except Exception:\n            pass', '        _rm(m)', "one base that cannot be removed stops the cleanup of the next"),
    ("PM9_signal_exit_not_final", PY, '    try:\n        _cleanup_all()  # a no-op in a forked child\n    finally:\n        os._exit(128 + n)  # always the signal\'s exit status, whatever the cleanup did', '    _cleanup_all()  # a no-op in a forked child\n    os._exit(128 + n)', "a cleanup that raises replaces the signal exit status"),
    ("PM10_register_after_handlers", PY, '    _made.append(base)  # registered BEFORE the handlers are installed: nothing after this line may leave the base unregistered\n    _install_signals()', '    _install_signals()\n    _made.append(base)', "base registered only after the handlers are installed"),
    ("PM11_thread_valueerror_unguarded", PY, '    except ValueError:  # not the main thread', '    except ZeroDivisionError:  # not the main thread', "make_base() from a worker thread raises"),
    ("PM12_sig_done_never_set", PY, '        _sig_done = True\n    except ValueError', '        _sig_done = False\n    except ValueError', "the handlers are installed again on every call"),
    ("PM13_sig_done_ignored", PY, '    if _sig_done:\n        return\n    try:', '    try:', "the installed-handlers flag not honoured"),
    ("PM14_install_only_first", PY, '    _install_signals()\n    return base', '    return base', "the signal handlers never installed"),
    ("D16_copy_message_only", SH, '[ "$mode" = scratch ] && why=', '[ "$mode" = scratch ] || why=', "message text only (the copy-mode reason must not blame TMPDIR; asserted by the --copy undeclared case)"),
]


# Mutants judged equivalent by reading (reason required). A survivor that is not listed here fails the run.
EQUIV = {
    # Every entry was checked by running the mutant against both test files (it survives) and by the probe named in the reason.
    "D3_self_not_excluded": "a process is never its own descendant: the walk starts at the children of the root pid and a pid is listed once, so the own pid never reaches the test",
    "D15_exact_root_accepted": '"$1/" equals "$2/" only when "$1" equals "$2", and then "$2"/* matches "$2/" already (the star matches the empty string), so the second pattern is redundant',
    "V1b_checkout_declared_unresolved": "the loop resolves each declared candidate (`c=$(realpath -m ...)`) BEFORE sr_validate, so `$r` and `$p` are the same string for a declared root; the R5-1 mutant is not reachable on this line (the undeclared line is V1, killed; the resolved-candidate cases are killed by N16)",
    "N17_ancestor_stop_dropped": "`/` always exists, so `[ ! -e \"$a\" ]` is false there and the walk ends without the second condition",
    "N50_py_sigterm_wait_only_if_pids": "with an empty list the wait loop tests `_descendants()` once, finds it empty and ends at once: the same result without the guard",
    "SBC2_floor_arith_compare": "both operands are the output of _storage_norm (decimal, no leading zero, at most 18 digits, so below 2^63): `(( a < b ))` and `[ a -lt b ]` read the same two decimals and give the same answer; the diagnostic text is unchanged",
    "SBB2_budget_arith_compare": "same proof as SBC2: used and cap are normalised decimals below 2^63, so `(( used > cap ))` equals `[ used -gt cap ]`",
    "SBP2_pre_floor_arith": "same proof as SBC2: free and floor are printed by the normalising producers",
    "SBP4_pre_budget_arith": "same proof as SBC2: used and budget are normalised decimals below 2^63, so `(( used > budget ))` equals `[ used -gt budget ]`",
    "SBE1_depth_raw": "the validation is identical (is_uint is the same parser); the only difference is leading zeros in the value handed to `find -maxdepth`, which both finds on this host read as decimal (measured 2026-12-19: bfs 4.1.1 and GNU findutils 4.10.0 at /usr/bin/find, `find . -maxdepth 0002` walks to depth 2 and `0008` lists the whole 4-level tree); a find that read a leading zero as octal is not known on this host (UNCONFIRMED elsewhere), the depth argument is documented as a decimal number",
    "N51_py_k_gt_0": "pid 1 can be listed only as a child of a pid already in the todo list; init's parent is 0 and the walk starts at this process's own pid (above 1), so pid 1 is never reachable",
}


def auto_mutants():
    """Mechanical single-point mutants of every decision point: each exit/return code, each comparison, each `|| exit`.
    Returned as (id, file, None, (lineno, newline), why); the line number is 1-based."""
    import re
    out = []
    for f, rules in ((SH, [(r"\bexit 2\b", "exit 1", "exit2->1"), (r"\bexit 1\b", "exit 2", "exit1->2"), (r"\bexit 2\b", "exit 0", "exit2->0"),
                           (r"\breturn 1\b", "return 0", "ret1->0"), (r"-lt\b", "-le", "lt->le"), (r"-gt\b", "-ge", "gt->ge"),
                           (r"\|\| exit 2", "|| true", "orexit->true"), (r"\|\| \{ echo", "|| : ; { echo", "orblock-noop")]),
                     (PY, [(r"sys\.exit\(2\)", "sys.exit(1)", "exit2->1"), (r"sys\.exit\(1\)", "sys.exit(2)", "exit1->2"),
                           (r"p\.returncode == 1", "p.returncode == 2", "rc1->2"), (r"p\.returncode != 0", "p.returncode != 1", "rc!=0->!=1")])):
        lines = (LIB / f).read_text().split("\n")
        for i, ln in enumerate(lines, 1):
            if ln.lstrip().startswith("#"):
                continue
            for rx, rep, tag in rules:
                if re.search(rx, ln):
                    new = re.sub(rx, rep, ln, count=1)
                    if new != ln:
                        # the id is stable under line shifts: tag + a short hash of the line text (+ a counter when the same text repeats)
                        import hashlib
                        base = "A_%s_%s_%s" % ("sh" if f == SH else "py", tag, hashlib.sha1(ln.strip().encode()).hexdigest()[:6])
                        n = sum(1 for o in out if o[0].startswith(base))
                        out.append((base + ("" if n == 0 else "_%d" % (n + 1)), f, None, (i, new), "line %d: %s" % (i, ln.strip()[:60])))
    return out


def mutate(src, old, new):
    if old is None:  # line-based auto mutant
        ln, newline = new
        parts = src.split("\n")
        if parts[ln - 1] == newline:
            raise SystemExit("mutation helper: the mutant equals the original (line %d)" % ln)
        parts[ln - 1] = newline
        return "\n".join(parts)
    if src.count(old) != 1:
        raise SystemExit("mutation helper: old text occurs %d times (need exactly 1): %r" % (src.count(old), old[:70]))
    out = src.replace(old, new)
    if out == src:
        raise SystemExit("mutation helper: the mutant equals the original: %r" % old[:70])
    return out


def valid_syntax(path, kind):
    """A mutant that does not parse is not a kill: it is an INVALID mutant and fails the run."""
    if kind == "py":
        import ast
        try:
            ast.parse(pathlib.Path(path).read_text()); return True
        except SyntaxError:
            return False
    return subprocess.run(["bash", "-n", str(path)], capture_output=True).returncode == 0


def rm_tag_tmp(tag):
    """S2-5: test_scratch_root.sh makes /tmp/sr_t.<SR_TAG> (a directory in /tmp is the one thing a refusal test needs); a SIGKILLed test never removes it, so the
    runner does, by that exact name, after each test file, on a signal and at exit. The tag is checked to be a plain name first; a symlink is never followed."""
    if not tag or any(c not in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-" for c in tag):
        return
    d = pathlib.Path("/tmp", "sr_t." + tag)
    if d.is_dir() and not d.is_symlink():
        shutil.rmtree(d, ignore_errors=True)


def run_tests(libdir, env, stop_on_kill=False):
    """The three test files (the floor library's own suite kills the floor-library mutants), each in its own session (setsid -w: a process-group signal from a mutant cannot reach this runner).
    With stop_on_kill the second file is skipped once the first one failed (the mutant is already killed)."""
    require_guard(libdir)  # F1
    require_killrec(env)  # N4
    rc = []
    tag = env.get("SR_TAG")
    for cmd in (["setsid", "-w", "bash", str(HERE / "test_scratch_root.sh")], ["setsid", "-w", sys.executable, "-I", str(HERE / "test_scratch_root_py.py")], ["setsid", "-w", "bash", str(HERE / "test_storage_budget.sh")]):
        if stop_on_kill and rc and rc[-1][0] != 0:
            rc.append((-1, ["not run: already killed"])); continue
        try:
            p = run_child(cmd, timeout=600, cwd=str(libdir), env=dict(env, SR_LIB_DIR=str(libdir)))  # cwd = the mutant's own copy: a mutant that removes '' or a relative path can never reach the checkout
            rc.append((p.returncode, [l for l in p.stdout.splitlines() if l.startswith("FAIL")][:2]))
        except subprocess.TimeoutExpired:  # a mutant that hangs a test is killed by it; only the direct child was stopped: reap the rest
            rc.append((124, ["FAIL timeout"]))
        finally:
            if tag:
                rm_tag_tmp(tag)
                reap(tag)  # S1-3: after EVERY test file, whatever a broken stop logic or a hung probe left running (own session, orphan)
                time.sleep(0.2); reap_adopted()  # S2-3: the killed orphans are zombies of this runner (subreaper) until reaped
    return rc


DOC = HERE.parents[1] / "docs" / "scripts" / "scratch_root.md"


def preflight():
    """Every mutant must apply (its old text occurs exactly once) and parse, BEFORE any test runs: one bad entry must not end a 20-minute run."""
    bad = []
    for mid, f, old, new, why in MUTANTS + auto_mutants():
        src = (CALLER_PATH if f == CAL else LIB / f).read_text()
        try:
            out = mutate(src, old, new)
        except SystemExit as e:
            bad.append("%s: %s" % (mid, e)); continue
        tmp = pathlib.Path(os.environ.get("TMPDIR", "/var/tmp"), "srmut_pre_%d.%s" % (os.getpid(), "py" if f == PY else "sh"))
        tmp.write_text(out)
        try:
            if not valid_syntax(tmp, "py" if f == PY else "sh"):
                bad.append("%s: the mutant does not parse" % mid)
        finally:
            tmp.unlink()
    return bad


def counts():
    allm = MUTANTS + auto_mutants()
    ids = [m[0] for m in allm]
    assert len(ids) == len(set(ids)), "duplicate mutant ids"
    stale = [e for e in EQUIV if e not in ids]
    return len(ids), len(MUTANTS), len(ids) - len(MUTANTS), len(EQUIV), stale


def main(argv):
    if "--list" in argv:
        print("\n".join(m[0] for m in MUTANTS + auto_mutants())); return 0
    if "--count" in argv or "--check-doc" in argv:
        total, hand, auto, eq, stale = counts()
        line = "Mutants: %d (%d hand-written, %d derived mechanically, %d judged equivalent)" % (total, hand, auto, eq)
        print(line)
        if stale:
            print("EQUIV entries that name no mutant: %s" % stale); return 1
        if "--check-doc" in argv:
            ok = line in DOC.read_text()
            print("docs/scripts/scratch_root.md %s the exact line above" % ("holds" if ok else "does NOT hold")); return 0 if ok else 1
        return 0
    if "--selftest-tmpclean" in argv:
        okk, msg = selftest_tmpclean(); print(("SELFTEST OK: " if okk else "SELFTEST FAIL: ") + msg); return 0 if okk else 3
    if "--selftest-serial" in argv:
        okk, msg = selftest_serial(); print(("SELFTEST OK: " if okk else "SELFTEST FAIL: ") + msg); return 0 if okk else 3
    if "--selftest-verdicts" in argv:
        okk, msg = selftest_verdicts(); print(("SELFTEST OK: " if okk else "SELFTEST FAIL: ") + msg); return 0 if okk else 3
    if "--selftest-guardtag" in argv or "--selftest-guardwiring" in argv:
        base = scratch_root.make_or_exit("srgt_", 1 << 24)
        try:
            okk, msg = (selftest_guardtag if "--selftest-guardtag" in argv else selftest_guardwiring)(base)
        finally:
            scratch_root.remove(base)
        print(("SELFTEST OK: " if okk else "SELFTEST FAIL: ") + msg); return 0 if okk else 3
    if "--selftest-sigkill" in argv:
        base = scratch_root.make_or_exit("srsk_", 1 << 24)
        try:
            okk, msg = selftest_sigkill(base)
        finally:
            scratch_root.remove(base)
        print(("SELFTEST OK: " if okk else "SELFTEST FAIL: ") + msg); return 0 if okk else 3
    if "--selftest-subreaper" in argv:
        okk, msg = selftest_subreaper(); print(("SELFTEST OK: " if okk else "SELFTEST FAIL: ") + msg); return 0 if okk else 3
    bad = preflight()
    if bad:
        print("PREFLIGHT: mutants that do not apply or do not parse:\n  " + "\n  ".join(bad)); return 3
    only = set(argv[argv.index("--only") + 1].split(",")) if "--only" in argv else None
    jobs = int(argv[argv.index("--jobs") + 1]) if "--jobs" in argv else 1
    okk, msg = selftest_subreaper()  # S2-3: refuse to run mutants when the containment cannot be shown
    print("SUBREAPER " + ("OK: " if okk else "FAIL: ") + msg, flush=True)
    if not okk:
        return 3
    okk, msg = selftest_tmpclean()
    print("TMPCLEAN " + ("OK: " if okk else "FAIL: ") + msg, flush=True)
    if not okk:
        return 3
    okk, msg = selftest_verdicts()
    print("VERDICTS " + ("OK: " if okk else "FAIL: ") + msg, flush=True)
    if not okk:
        return 3
    okk, msg = selftest_serial()
    print("SERIAL " + ("OK: " if okk else "FAIL: ") + msg, flush=True)
    if not okk:
        return 3
    base = scratch_root.make_or_exit("srmut_", 1 << 26)
    fake = pathlib.Path(base, "fakehome"); fake.mkdir()
    for nm, fn in (("GUARD-TAG", selftest_guardtag), ("GUARD-WIRING", selftest_guardwiring)):  # F1, F2: the containment is pinned before any mutant runs
        okk, msg = fn(base)
        print(nm + (" OK: " if okk else " FAIL: ") + msg, flush=True)
        if not okk:
            scratch_root.remove(base); return 3
    okk, msg = selftest_sigkill(base)  # R3-1: refuse to run mutants when the containment cannot be shown with the runner SIGKILLed
    print("SIGKILL-CONTAINMENT " + ("OK: " if okk else "FAIL: ") + msg, flush=True)
    if not okk:
        scratch_root.remove(base); return 3
    env = dict(os.environ, HOME=str(fake), TMPDIR=base)

    def reap_all(*_):
        for t in TAGS:
            reap(t)
            rm_tag_tmp(t)
        reap_adopted()

    def on_signal(n, f):  # a killed runner leaves nothing behind (S1-3), its own srmut_ base included (S2-4)
        try:
            reap_all()
            scratch_root._cleanup_all()  # this handler replaced scratch_root's own: stop descendants and remove the registered base
        finally:
            os._exit(128 + n)
    for sg in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
        signal.signal(sg, on_signal)
    atexit.register(reap_all)

    def tag_env(tag):
        """Per-run private TMPDIR under this run's base plus the SR_TAG every spawned process inherits."""
        TAGS.append(tag)
        t = pathlib.Path(base, tag + ".tmp"); t.mkdir()
        return dict(tag_env_for(env, base, tag), TMPDIR=str(t))  # F3, N3: one record file per tag, written by the guard
    try:
        ctl = pathlib.Path(base, "control"); ctl.mkdir()
        prepare_copy(ctl)  # the control carries the same guard as every mutant
        res = run_tests(ctl, tag_env("srmut_control.%d" % os.getpid()))
        print("CONTROL  shell rc=%d  python rc=%d  storage_budget rc=%d" % (res[0][0], res[1][0], res[2][0]))
        if control_blind(res):
            print("BLIND: the unmutated copy fails; mutation results would mean nothing", res); return 2
        crec = pathlib.Path(base, "srmut_control.%d.killrec" % os.getpid())
        if control_killrec_blind(crec):
            print("BLIND: no kill record from the control run (SR_KILLREC is not set or not passed on): the containment record would prove nothing"); return 2
        control_real = sum(l.startswith("real ") for l in crec.read_text().splitlines())
        surv, invalid, rows = [], [], []

        def one(m):
            mid, f, old, new, why = m
            d = pathlib.Path(base, mid); d.mkdir()
            prepare_copy(d)  # R3-1: the guard is appended before the mutation, which never touches the appended text
            extra = {}
            if f == CAL:
                (d / "caller.sh").write_text(mutate(CALLER_PATH.read_text(), old, new)); target, kind = d / "caller.sh", "sh"
                extra = {"SR_PI_WRAPPER": str(target)}
            else:
                (d / f).write_text(mutate((d / f).read_text(), old, new)); target, kind = d / f, ("py" if f == PY else "sh")
            if not valid_syntax(target, kind):
                return mid, "INVALID", why, []
            res = run_tests(d, dict(tag_env("srmut_%s.%d" % (mid, os.getpid())), **extra), stop_on_kill=True)
            killed = any(r[0] not in (0, -1) for r in res)
            if not killed:  # N4: end to end, the mutant that ran every test file wrote a kill record like the control's (the count compared with the control's)
                kp = pathlib.Path(base, "srmut_%s.%d.killrec" % (mid, os.getpid()))
                prob = killrec_problem(kp.read_text().splitlines() if kp.exists() else [], control_real)
                if prob:
                    return mid, "INVALID", "%s [kill record: %s]" % (why, prob), res
            return mid, ("KILLED" if killed else ("EQUIVALENT" if mid in EQUIV else "SURVIVED")), why, res

        from concurrent.futures import ThreadPoolExecutor
        todo = [m for m in MUTANTS + auto_mutants() if not only or m[0] in only]
        def record(mid, verdict, why, res):
            print("%-10s %s  (%s)%s" % (verdict, mid, why, "  [" + EQUIV[mid] + "]" if verdict == "EQUIVALENT" else ""), flush=True)
            rows.append(verdict)
            if verdict == "SURVIVED":
                surv.append(mid)
            if verdict == "INVALID":
                invalid.append(mid)
        pool = [m for m in todo if m[0] not in SERIAL]
        with ThreadPoolExecutor(max_workers=jobs) as ex:
            for r in ex.map(one, pool):
                record(*r)
        for m in todo:  # S2-3: a walk-root mutant can see every process below this runner: alone, never beside another mutant's tests
            if m[0] in SERIAL:
                record(*one(m))
        print("total=%d killed=%d equivalent=%d survived=%d invalid=%d" % (len(rows), rows.count("KILLED"), rows.count("EQUIVALENT"), len(surv), len(invalid)))
        print("survived=%d %s" % (len(surv), surv))
        recs = [l for t in TAGS for l in (pathlib.Path(base, t + ".killrec").read_text().splitlines() if pathlib.Path(base, t + ".killrec").exists() else [])]
        print("KILLREC lines recorded by the guard: real=%d refused=%d (the shell test starts no signalling code and has no record)" % (sum(l.startswith("real ") for l in recs), sum(l.startswith("refused") for l in recs)))
        left = sum(len(tagged_pids(t)) for t in TAGS)  # every test file was reaped after its run: this proves it, it is not hidden by it
        print("LEFTOVER processes tagged by this run: %d" % left)
        return final_exit(invalid, left, surv)
    except GuardMissing as e:
        print("BLIND: " + str(e)); return 3
    finally:
        scratch_root.remove(base)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
