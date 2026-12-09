#!/usr/bin/env python3
"""Unit tests of the mutation runner's KILL classification (round 6b, author finding; §11.4.273 / §11.4.201).

Before round 6b the runner counted every non-zero suite exit as KILLED. Under host load the suites' own 180 s
subprocess limits fire (measured 2026-12-09: a full run took 4863 s and 18 tests errored with TimeoutExpired; the
same 19 tests passed alone in 78 s), so a surviving mutant could be reported KILLED by a timeout, a sandbox refusal
(exit 70) or an import crash. A kill now needs at least one test failure whose traceback is not a timeout.
Pure unit tests: no subprocess, no sandbox needed. Run: python3 -m unittest tests.testing.test_mutation_runner_classify
"""
from __future__ import annotations

import pathlib
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import run_live_harness_mutants as R  # noqa: E402

SEP = "=" * 70 + "\n"


def block(kind, name, body):
    return (SEP + f"{kind}: {name} (tests.testing.mod.Cls.{name})\n" + "-" * 70 + "\n"
            + "Traceback (most recent call last):\n" + body + "\n\n")


ASSERT = block("FAIL", "test_a", '  File "x.py", line 1, in test_a\nAssertionError: 1 != 2')
TIMEOUT = block("ERROR", "test_t", '  File "x.py", line 1, in test_t\nsubprocess.TimeoutExpired: '
                                   "Command '['python3']' timed out after 180 seconds")
TAIL_FAIL = "-" * 70 + "\nRan 5 tests in 9.0s\n\nFAILED (failures=1)\n"
TAIL_OK = "-" * 70 + "\nRan 5 tests in 9.0s\n\nOK\n"


class ClassifyTests(unittest.TestCase):
    def test_assertion_failure_is_killed(self):
        st, why = R.classify(1, ASSERT + TAIL_FAIL)
        self.assertEqual(st, "KILLED", why)

    def test_timeout_only_failure_is_inconclusive_never_killed(self):
        st, why = R.classify(1, TIMEOUT + TAIL_FAIL)
        self.assertEqual(st, "INCONCLUSIVE", why)
        self.assertIn("timeout", why)

    def test_timeout_plus_real_failure_is_killed(self):
        st, _ = R.classify(1, TIMEOUT + ASSERT + TAIL_FAIL)
        self.assertEqual(st, "KILLED")

    def test_green_suite_survives(self):
        self.assertEqual(R.classify(0, TAIL_OK)[0], "SURVIVED")

    def test_suite_that_never_ran_is_inconclusive(self):  # sandbox refusal, import crash: no "Ran N tests" line
        for rc, err in ((70, "hermetic_sandbox: mask target missing\n"), (1, "Traceback ...\nImportError: x\n")):
            st, why = R.classify(rc, err)
            self.assertEqual(st, "INCONCLUSIVE", (rc, why))

    def test_clean_exit_that_ran_nothing_is_inconclusive_never_survived(self):  # e.g. a wrapper that exits 0
        self.assertEqual(R.classify(0, "")[0], "INCONCLUSIVE")
        self.assertEqual(R.classify(0, "nothing to do\n")[0], "INCONCLUSIVE")

    def test_nonzero_exit_without_a_failure_block_is_inconclusive(self):
        self.assertEqual(R.classify(1, TAIL_FAIL)[0], "INCONCLUSIVE")

    def test_rc_zero_but_failure_reported_is_inconclusive(self):  # contradictory instrument output
        self.assertEqual(R.classify(0, ASSERT + TAIL_FAIL)[0], "INCONCLUSIVE")

    def test_suite_wall_timeout_is_inconclusive(self):
        self.assertEqual(R.classify(None, "")[0], "INCONCLUSIVE")

    def test_baseline_green_needs_ok_line(self):
        self.assertEqual(R.baseline_status(0, TAIL_OK), "GREEN")
        self.assertEqual(R.baseline_status(0, "Ran 0 tests\n"), "RED")  # no OK line: not proven green
        self.assertEqual(R.baseline_status(1, TIMEOUT + TAIL_FAIL), "RED")
        self.assertEqual(R.baseline_status(None, ""), "RED")

    def test_baseline_ok_with_skips_is_green(self):  # unittest prints "OK (skipped=N)" when a test skips
        self.assertEqual(R.baseline_status(0, "Ran 5 tests in 1.0s\n\nOK (skipped=2)\n"), "GREEN")
        self.assertEqual(R.baseline_status(0, "Ran 5 tests in 1.0s\n\nOKAY\n"), "RED")  # negative control


class ConfirmTimeoutTests(unittest.TestCase):
    """A hang-type mutant (e.g. "cancel does not kill the child") is observable only as a timeout. It is KILLED only
    when, re-running just the timed-out tests, the mutant fails BOTH times and the unmutated control passes BOTH
    times in the same window (interleaved control, mutant, control, mutant)."""

    def test_mutant_fails_twice_control_green_twice_is_killed(self):
        st, why = R.confirm_decision(["KILLED", "TIMEOUT"], ["GREEN", "GREEN"])
        self.assertEqual(st, "KILLED", why)

    def test_control_not_green_stays_inconclusive(self):  # load hit the control too: nothing is proven
        self.assertEqual(R.confirm_decision(["TIMEOUT", "TIMEOUT"], ["GREEN", "RED"])[0], "INCONCLUSIVE")

    def test_mutant_passing_once_is_survived(self):  # the mutant can pass: the earlier timeout was load
        self.assertEqual(R.confirm_decision(["SURVIVED", "TIMEOUT"], ["GREEN", "GREEN"])[0], "SURVIVED")

    def test_wrong_number_of_runs_is_inconclusive(self):
        self.assertEqual(R.confirm_decision(["TIMEOUT"], ["GREEN", "GREEN"])[0], "INCONCLUSIVE")
        self.assertEqual(R.confirm_decision([], [])[0], "INCONCLUSIVE")

    def test_a_mutant_run_that_never_ran_is_not_a_failure(self):  # sandbox refusal / crash proves nothing
        self.assertEqual(R.confirm_decision(["NORUN", "TIMEOUT"], ["GREEN", "GREEN"])[0], "INCONCLUSIVE")

    def test_outcome_of_a_suite_result(self):
        self.assertEqual(R.run_outcome({"class": "KILLED", "class_why": "x"}), "KILLED")
        self.assertEqual(R.run_outcome({"class": "INCONCLUSIVE", "class_why": "only timeout failures (1): x"}),
                         "TIMEOUT")
        self.assertEqual(R.run_outcome({"class": "INCONCLUSIVE", "class_why": "suite did not run (rc 70)"}), "NORUN")
        self.assertEqual(R.run_outcome({"class": "SURVIVED", "class_why": "suite green"}), "SURVIVED")


if __name__ == "__main__":
    unittest.main()
