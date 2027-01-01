"""test_retrieval_bench_run_pgid_guard.py — scripts/bench/retrieval_bench.py run().

Purpose: run() must keep its timeout bound when a grandchild holds the pipes, and
must never signal process group <= 1 or its own group (§11.4.263). A failure to read the
group id or to signal the group is never tolerated silently: run() kills and reaps what it
started and raises (§11.4.252; review r3 of vehicle/gates-main, N2). Review round 4 adds: the
direct child is reaped after a timeout (RBR6), the group is signalled while the direct child is
still unreaped so its pid (the group id) cannot be reused by a stranger before the signal, and a
group id that cannot be the child's (<= 1, or our own) is never skipped silently: run() kills and
reaps the child and raises.
Usage: python3 -I tests/bench/test_retrieval_bench_run_pgid_guard.py [path-to-retrieval_bench.py]
Side-effects: spawns short-lived bash/sleep children in their own process group; one pid file in a
temporary directory that is removed.
Exit codes: 0 every case passed, 1 a case failed.
Classification: universal (§11.4.17).
"""
import contextlib, importlib.util, os, subprocess, sys, tempfile, threading, time, unittest
from unittest import mock
SRC = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "scripts", "bench", "retrieval_bench.py")
spec = importlib.util.spec_from_file_location("rb", SRC); rb = importlib.util.module_from_spec(spec); spec.loader.exec_module(rb)
def _gone(pid, secs=5.0):
    """True once pid has exited (no /proc entry, or a zombie) within secs, else False.
    Reading an already-open /proc/<pid>/stat after the task is reaped raises ProcessLookupError (ESRCH),
    not FileNotFoundError: measured on this host, 37 of 300 runs hit that race (review r3 N3). Both mean gone."""
    deadline = time.time() + secs
    while time.time() < deadline:
        try:
            with open("/proc/%d/stat" % pid) as fh:
                st = fh.read().rsplit(")", 1)[1].split()[0]
        except (FileNotFoundError, ProcessLookupError):
            return True
        if st == "Z":
            return True
        time.sleep(0.1)
    return False
def _reap_state(pid):
    """'running', 'zombie' (exited, not yet reaped) or 'reaped' (no longer our child) for our child pid.
    os.waitid with WNOWAIT looks without reaping, so the check does not change what it measures."""
    try:
        res = os.waitid(os.P_PID, pid, os.WEXITED | os.WNOHANG | os.WNOWAIT)
    except ChildProcessError:
        return "reaped"
    return "running" if res is None else "zombie"
def _cleanup(pid):
    if isinstance(pid, int) and pid > 1:
        with contextlib.suppress(ProcessLookupError):  # guardrails:allow test cleanup; the process may exit before the kill
            os.kill(pid, 9)
@contextlib.contextmanager
def _slow_death(delay=0.5):
    """Deliver every kill run() sends (Popen.kill by pid, os.killpg by group) `delay` seconds LATE, so the child is
    certainly still alive when run() starts to reap it. A reap that does not wait for the death (`p.wait()` ->
    `p.wait(0.0001)`) then fails every time; with a prompt death it survived or not by timing (review of 91356a6a, F6)."""
    timers = []
    real_kill, real_killpg = subprocess.Popen.kill, os.killpg  # killpg-gate:allow holds the real call; guarded below
    def later(fn, *args):
        def fire():
            with contextlib.suppress(ProcessLookupError):  # guardrails:allow the target may already be gone
                fn(*args)
        t = threading.Timer(delay, fire); timers.append(t); t.start()
    def late_killpg(pgid, sig):
        if not (isinstance(pgid, int) and pgid > 1 and pgid != os.getpgrp()):
            raise AssertionError("unsafe process group %r" % (pgid,))
        later(real_killpg, pgid, sig)
    try:
        with mock.patch.object(subprocess.Popen, "kill", lambda self: later(real_kill, self)), \
             mock.patch.object(rb.os, "killpg", side_effect=late_killpg):  # killpg-gate:allow late_killpg guards pgid > 1
            yield
    finally:
        for t in timers:
            t.join()
class T(unittest.TestCase):
    # oracle: SPECIFIED (rc -9 and the exact exception types for each failure path are hand-stated; kills are delivered late so only a real wait can satisfy them)
    def test_every_reap_waits_for_a_slow_death(self):
        # One deterministic pass over each reap in run(): the timeout path, the three refusals and the getpgid error.
        def denied(pid):
            raise PermissionError(1, "Operation not permitted")
        with _slow_death():
            rc, out, err, secs = rb.run(["sleep", "30"], "/", 1)
        self.assertEqual(rc, -9)
        for name, patch, exc in (("unusable group id", mock.patch.object(rb.os, "getpgid", return_value=1), RuntimeError),
                                 ("getpgid error", mock.patch.object(rb.os, "getpgid", side_effect=denied), PermissionError)):
            with self.subTest(path=name), _slow_death(), patch, self.assertRaises(exc):
                rb.run(["sleep", "30"], "/", 1)
        refuse = PermissionError(1, "Operation not permitted")
        with self.subTest(path="killpg refused"), _slow_death(), \
             mock.patch.object(rb.os, "killpg", side_effect=refuse):  # killpg-gate:allow patches os.killpg with a raising mock; run() is the code under test
            with self.assertRaises(PermissionError):
                rb.run(["sleep", "30"], "/", 1)
    # oracle: SPECIFIED (rc -9 and a hand-chosen 10 s wall-clock bound against a 2 s timeout with a 30 s grandchild are hand-stated)
    def test_timeout_bound_with_grandchild(self):
        t=time.time(); rc,out,err,secs = rb.run(["bash","-c","sleep 30 & sleep 30"], "/", 2)
        self.assertEqual(rc,-9); self.assertLess(time.time()-t, 10)
    # oracle: SPECIFIED ((rc 0, stdout b"hi") is the hand-stated result of the literal echo command)
    def test_normal_exit(self):
        rc,out,err,secs = rb.run(["bash","-c","echo hi"], "/", 10)
        self.assertEqual((rc,out.strip()),(0,b"hi"))
    # oracle: INVARIANT (never-does-X safety property (11.4.263): killpg must never be called for pgid 1 or 0; a RuntimeError is raised instead; checked on the mock call record)
    def test_never_signals_pgid_le_1(self):
        # Never signalled, and never skipped silently either (review r4): the group id of our session-leader child
        # cannot be <= 1, so such a value means something is wrong; run() raises.
        for bad in (1, 0):
            with mock.patch.object(rb.os, "getpgid", return_value=bad), mock.patch.object(rb.os, "killpg") as kp:  # killpg-gate:allow patches os.killpg with a mock; run() is the code under test
                with self.assertRaises(RuntimeError):
                    rb.run(["true"], "/", 10)
                kp.assert_not_called()
    # oracle: INVARIANT (never-does-X safety property: the harness own process group must never be signalled; checked on the mock call record)
    def test_never_signals_own_group(self):
        with mock.patch.object(rb.os, "getpgid", return_value=os.getpgrp()), mock.patch.object(rb.os, "killpg") as kp:  # killpg-gate:allow patches os.killpg with a mock; run() is the code under test
            with self.assertRaises(RuntimeError):
                rb.run(["true"], "/", 10)
            kp.assert_not_called()
    # oracle: DERIVED (child reaped state is read from the kernel via os.waitid(WNOWAIT) and returncode on a spied Popen, not from run() own bookkeeping)
    def test_unusable_group_id_kills_and_reaps_child(self):
        # The refusal above still cleans up: a long-running direct child is killed by pid (never by group) and
        # reaped before the error is raised, also after a timeout (review r4, the silent pgid<=1 skip).
        for bad in (1, 0, os.getpgrp()):
            with self.subTest(bad=bad):
                seen = []
                real_popen = subprocess.Popen
                def spy(*a, **k):
                    pr = real_popen(*a, **k); seen.append(pr); return pr
                t = time.time()
                with mock.patch.object(rb.subprocess, "Popen", side_effect=spy), \
                     mock.patch.object(rb.os, "getpgid", return_value=bad), \
                     mock.patch.object(rb.os, "killpg") as kp:  # killpg-gate:allow patches os.killpg with a mock; run() is the code under test
                    with self.assertRaises(RuntimeError):
                        rb.run(["sleep", "30"], "/", 1)
                    kp.assert_not_called()
                self.assertLess(time.time() - t, 10)
                self.assertEqual(len(seen), 1)
                state = _reap_state(seen[0].pid)
                reaped = seen[0].returncode is not None
                if not reaped:
                    _cleanup(seen[0].pid); seen[0].wait()
                self.assertTrue(reaped, "direct child left unreaped behind the raised error")
                self.assertEqual(state, "reaped")
    # oracle: DERIVED (reaped state is read from the kernel via os.waitid(WNOWAIT) independent of run(); rc -9 hand-stated)
    def test_timeout_reaps_direct_child(self):
        # After a timeout the direct child is killed AND reaped before run() returns; a zombie left behind is a leak
        # (review r3 of vehicle/gates-main, RBR6: `if timed_out: p.wait()` -> `pass` survived every case).
        seen = []
        real_popen = subprocess.Popen
        def spy(*a, **k):
            pr = real_popen(*a, **k); seen.append(pr); return pr
        with mock.patch.object(rb.subprocess, "Popen", side_effect=spy):
            rc, out, err, secs = rb.run(["sleep", "30"], "/", 1)
        self.assertEqual(rc, -9)
        self.assertEqual(len(seen), 1)
        state = _reap_state(seen[0].pid)
        reaped = seen[0].returncode is not None
        if not reaped:
            _cleanup(seen[0].pid); seen[0].wait()
        self.assertTrue(reaped, "direct child %d left unreaped after the timeout" % seen[0].pid)
        self.assertEqual(state, "reaped")
    # oracle: DERIVED (child state at the moment of killpg (zombie/running) is observed with os.waitid from inside a wrapping hook, independent of run() logic)
    def test_group_signalled_while_child_unreaped(self):
        # The group is signalled while the direct child is still our unreaped child (running, or a zombie): its pid,
        # which is the group id, cannot be reused before the signal. Signalling after the child was reaped (the r3
        # code on a normal exit) left a window in which an unrelated process could take that pid, make itself a group
        # leader and receive the kill (review r3 nit). Both a normal exit and a timeout are checked.
        for cmd, to, want in ((["true"], 10, "zombie"), (["sleep", "30"], 1, "running")):
            with self.subTest(cmd=cmd[0]):
                seen, states = [], []
                real_popen = subprocess.Popen
                def spy(*a, **k):
                    pr = real_popen(*a, **k); seen.append(pr); return pr
                def look(g, sig):
                    states.append(_reap_state(seen[0].pid)); return mock.DEFAULT
                with mock.patch.object(rb.subprocess, "Popen", side_effect=spy), \
                     mock.patch.object(rb.os, "killpg", wraps=os.killpg, side_effect=look) as kp:  # killpg-gate:allow wraps the real os.killpg to look at the child first; run() guards pgid > 1
                    rb.run(cmd, "/", to)
                self.assertEqual(kp.call_count, 1, kp.call_args_list)
                self.assertEqual(states, [want])
                self.assertIsNotNone(seen[0].returncode, "direct child left unreaped")
    # oracle: INVARIANT (universal property: exactly one killpg call with a group id > 1 that is not the harness own group, observed on a call-wrapping mock)
    def test_signals_real_child_group(self):
        # Not vacuous (review r2 F11): the group must be signalled exactly once, with the child's own
        # group id (> 1, not ours), also when the child exits normally before run() looks at it.
        with mock.patch.object(rb.os, "killpg", wraps=os.killpg) as kp:  # killpg-gate:allow wraps the real os.killpg to count calls; run() guards pgid > 1
            rb.run(["true"], "/", 10)
        self.assertEqual(kp.call_count, 1, kp.call_args_list)
        g = kp.call_args_list[0].args[0]
        self.assertGreater(g, 1); self.assertNotEqual(g, os.getpgrp())
    # oracle: DERIVED (grandchild liveness is read from /proc via the test own _gone() helper, independent of run() cleanup)
    def test_normal_exit_reaps_grandchild(self):
        # The child exits 0 at once and leaves a grandchild in its group. run() must not leave it running:
        # the group id is read while the child is still unreaped, so it is known after wait().
        with tempfile.TemporaryDirectory() as d:
            pf = os.path.join(d, "pid")
            rc, out, err, secs = rb.run(["bash", "-c", 'sleep 30 & echo $! > "$1"; exit 0', "x", pf], "/", 10)
            self.assertEqual(rc, 0)
            with open(pf) as fh:
                gpid = int(fh.read().strip())
        alive = not _gone(gpid)
        if alive:
            _cleanup(gpid)
        self.assertFalse(alive, "grandchild %d still running after a normal exit" % gpid)
    # oracle: SPECIFIED (PermissionError reaching the caller is hand-stated; only ProcessLookupError may be swallowed)
    def test_killpg_permission_error_propagates(self):
        # Only "the group already exited" (ProcessLookupError) is tolerated. Any other failure to signal the
        # group, PermissionError included, must reach the caller (review r3 N2; kills RB4 and RB5, which widen
        # the suppress to PermissionError or to Exception).
        with mock.patch.object(rb.os, "killpg", side_effect=PermissionError(1, "Operation not permitted")):  # killpg-gate:allow patches os.killpg with a raising mock; run() is the code under test
            with self.assertRaises(PermissionError):
                rb.run(["true"], "/", 10)
    # oracle: DERIVED (direct child reaped state is read from the spied Popen returncode, not run() own report; error type and 10 s bound hand-stated)
    def test_killpg_permission_error_after_timeout_reaps_child(self):
        # The same failure after a timeout: the error propagates AND the still-running direct child is killed
        # and reaped first, never left running behind the raised error.
        seen = []
        real_popen = subprocess.Popen
        def spy(*a, **k):
            pr = real_popen(*a, **k); seen.append(pr); return pr
        with mock.patch.object(rb.subprocess, "Popen", side_effect=spy), \
             mock.patch.object(rb.os, "killpg", side_effect=PermissionError(1, "Operation not permitted")):  # killpg-gate:allow patches os.killpg with a raising mock; run() is the code under test
            t = time.time()
            with self.assertRaises(PermissionError):
                rb.run(["sleep", "30"], "/", 1)
            self.assertLess(time.time() - t, 10)
        self.assertEqual(len(seen), 1)
        reaped = seen[0].returncode is not None
        if not reaped:
            _cleanup(seen[0].pid); seen[0].wait()
        self.assertTrue(reaped, "direct child %d left unreaped behind the raised error" % seen[0].pid)
    # oracle: DERIVED (grandchild leak is read from /proc by _gone() and child reap from Popen.returncode, independent of run(); raised type hand-stated)
    def test_getpgid_error_fails_closed(self):
        # Reading the group id of our own unreaped child cannot fail on Linux; if it does, run() must not go on
        # without it (that silently skipped the group kill and leaked a grandchild). It kills the group the child
        # leads (a session leader: group id == pid), reaps the child and raises (review r3 N2).
        for exc in (PermissionError(1, "Operation not permitted"), ProcessLookupError(3, "No such process")):
            with self.subTest(exc=type(exc).__name__), tempfile.TemporaryDirectory() as d:
                pf = os.path.join(d, "pid")
                seen = []
                real_popen = subprocess.Popen
                def spy(*a, **k):
                    pr = real_popen(*a, **k); seen.append(pr); return pr
                def fail_when_grandchild_started(pid, _exc=exc, _pf=pf):
                    # Fail only once the grandchild exists and its pid is written, so the leak check below is
                    # never vacuous (a child killed before it forks proves nothing about the group kill).
                    for _ in range(100):
                        if os.path.exists(_pf) and os.path.getsize(_pf) > 0:
                            break
                        time.sleep(0.05)
                    raise _exc
                t = time.time()
                with mock.patch.object(rb.subprocess, "Popen", side_effect=spy), \
                     mock.patch.object(rb.os, "getpgid", side_effect=fail_when_grandchild_started):
                    with self.assertRaises(type(exc)):
                        rb.run(["bash", "-c", 'sleep 30 & echo $! > "$1"; sleep 30', "x", pf], "/", 2)
                self.assertLess(time.time() - t, 10)
                self.assertEqual(len(seen), 1)
                reaped = seen[0].returncode is not None
                if not reaped:
                    _cleanup(seen[0].pid); seen[0].wait()
                with open(pf) as fh:
                    gpid = int(fh.read().strip())
                leaked = not _gone(gpid)
                if leaked:
                    _cleanup(gpid)
                self.assertTrue(reaped, "direct child left unreaped behind the raised error")
                self.assertFalse(leaked, "grandchild %s still running after the raised error" % gpid)
    # oracle: SPECIFIED (RuntimeError naming os.waitid, no killpg call and returncode -9 of the direct child are hand-stated from review r5 F6)
    def test_no_waitid_refuses_kills_and_reaps(self):
        # Review r5 F6: on a platform without os.waitid run() cannot close the pid-reuse window, so it refuses: it
        # raises RuntimeError naming os.waitid, signals NO group, and kills and reaps the direct child by pid first.
        # Kills the mutants that drop the kill, the reap or the raise of that branch.
        seen = []
        real_popen = subprocess.Popen
        def spy(*a, **k):
            pr = real_popen(*a, **k); seen.append(pr); return pr
        with mock.patch.dict(rb.os.__dict__):
            del rb.os.waitid
            self.assertFalse(hasattr(rb.os, "waitid"))
            with _slow_death(), mock.patch.object(rb.subprocess, "Popen", side_effect=spy), \
                 mock.patch.object(rb.os, "killpg") as kp:  # killpg-gate:allow patches os.killpg with a mock; run() is the code under test
                t = time.time()
                with self.assertRaises(RuntimeError) as cm:
                    rb.run(["sleep", "30"], "/", 20)
                self.assertLess(time.time() - t, 10)
                kp.assert_not_called()
        self.assertIn("os.waitid", str(cm.exception))
        self.assertEqual(len(seen), 1)
        reaped = seen[0].returncode is not None
        if not reaped:
            _cleanup(seen[0].pid); seen[0].wait()
        self.assertTrue(reaped, "direct child left unreaped by the no-waitid refusal")
        self.assertEqual(seen[0].returncode, -9, "the direct child was not killed by the refusal")
unittest.main(argv=["x"], verbosity=2)
