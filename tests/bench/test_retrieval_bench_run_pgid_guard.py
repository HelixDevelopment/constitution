"""test_retrieval_bench_run_pgid_guard.py — scripts/bench/retrieval_bench.py run().

Purpose: run() must keep its timeout bound when a grandchild holds the pipes, and
must never signal process group <= 1 or its own group (§11.4.263).
Usage: python3 -I tests/bench/test_retrieval_bench_run_pgid_guard.py [path-to-retrieval_bench.py]
Side-effects: spawns short-lived bash/sleep children in their own process group; one pid file in a
temporary directory that is removed.
Exit codes: 0 every case passed, 1 a case failed.
Classification: universal (§11.4.17).
"""
import contextlib, importlib.util, os, sys, tempfile, time, unittest
from unittest import mock
SRC = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "scripts", "bench", "retrieval_bench.py")
spec = importlib.util.spec_from_file_location("rb", SRC); rb = importlib.util.module_from_spec(spec); spec.loader.exec_module(rb)
class T(unittest.TestCase):
    def test_timeout_bound_with_grandchild(self):
        t=time.time(); rc,out,err,secs = rb.run(["bash","-c","sleep 30 & sleep 30"], "/", 2)
        self.assertEqual(rc,-9); self.assertLess(time.time()-t, 10)
    def test_normal_exit(self):
        rc,out,err,secs = rb.run(["bash","-c","echo hi"], "/", 10)
        self.assertEqual((rc,out.strip()),(0,b"hi"))
    def test_never_signals_pgid_le_1(self):
        for bad in (1, 0):
            with mock.patch.object(rb.os, "getpgid", return_value=bad), mock.patch.object(rb.os, "killpg") as kp:  # killpg-gate:allow patches os.killpg with a mock; run() is the code under test
                rb.run(["true"], "/", 10)
                kp.assert_not_called()
    def test_never_signals_own_group(self):
        with mock.patch.object(rb.os, "getpgid", return_value=os.getpgrp()), mock.patch.object(rb.os, "killpg") as kp:  # killpg-gate:allow patches os.killpg with a mock; run() is the code under test
            rb.run(["true"], "/", 10); kp.assert_not_called()
    def test_signals_real_child_group(self):
        # Not vacuous (review r2 F11): the group must be signalled exactly once, with the child's own
        # group id (> 1, not ours), also when the child exits normally before run() looks at it.
        with mock.patch.object(rb.os, "killpg", wraps=os.killpg) as kp:  # killpg-gate:allow wraps the real os.killpg to count calls; run() guards pgid > 1
            rb.run(["true"], "/", 10)
        self.assertEqual(kp.call_count, 1, kp.call_args_list)
        g = kp.call_args_list[0].args[0]
        self.assertGreater(g, 1); self.assertNotEqual(g, os.getpgrp())
    def test_normal_exit_reaps_grandchild(self):
        # The child exits 0 at once and leaves a grandchild in its group. run() must not leave it running:
        # the group id is read while the child is still unreaped, so it is known after wait().
        with tempfile.TemporaryDirectory() as d:
            pf = os.path.join(d, "pid")
            rc, out, err, secs = rb.run(["bash", "-c", 'sleep 30 & echo $! > "$1"; exit 0', "x", pf], "/", 10)
            self.assertEqual(rc, 0)
            with open(pf) as fh:
                gpid = int(fh.read().strip())
        deadline = time.time() + 5
        alive = True
        while time.time() < deadline:
            try:
                with open("/proc/%d/stat" % gpid) as fh:
                    st = fh.read().rsplit(")", 1)[1].split()[0]
            except FileNotFoundError:
                alive = False; break
            if st == "Z":
                alive = False; break
            time.sleep(0.1)
        if alive:
            with contextlib.suppress(ProcessLookupError):  # guardrails:allow test cleanup; the grandchild may exit before the kill
                os.kill(gpid, 9)
        self.assertFalse(alive, "grandchild %d still running after a normal exit" % gpid)
unittest.main(argv=["x"], verbosity=2)
