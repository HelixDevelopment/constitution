"""test_retrieval_bench_run_pgid_guard.py — scripts/bench/retrieval_bench.py run().

Purpose: run() must keep its timeout bound when a grandchild holds the pipes, and
must never signal process group <= 1 or its own group (§11.4.263).
Usage: python3 -I tests/bench/test_retrieval_bench_run_pgid_guard.py [path-to-retrieval_bench.py]
Side-effects: spawns short-lived bash/sleep children in their own process group; no files written.
Exit codes: 0 every case passed, 1 a case failed.
Classification: universal (§11.4.17).
"""
import importlib.util, os, sys, time, unittest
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
            with mock.patch.object(rb.os, "getpgid", return_value=bad), mock.patch.object(rb.os, "killpg") as kp:
                rb.run(["true"], "/", 10)
                kp.assert_not_called()
    def test_never_signals_own_group(self):
        with mock.patch.object(rb.os, "getpgid", return_value=os.getpgrp()), mock.patch.object(rb.os, "killpg") as kp:
            rb.run(["true"], "/", 10); kp.assert_not_called()
    def test_signals_real_child_group(self):
        with mock.patch.object(rb.os, "killpg", wraps=os.killpg) as kp:
            rb.run(["true"], "/", 10)
        # child already exited: getpgid raises -> no call, or group > 1 called
        for c in kp.call_args_list: self.assertGreater(c.args[0], 1)
unittest.main(argv=["x"], verbosity=2)
