#!/usr/bin/env python3
"""run_live_harness_mutants.py with no arguments must be runnable AND still sandboxed (review finding F7).

The full-suite runner starts a unit with no arguments. The mutation runner must then pick a work directory outside the
repository and the hermetic sandbox by itself, remove that directory afterwards, and still refuse an explicitly EMPTY
--sandbox (finding P3: a mutant must never reach the real window state). baseline() and run() are replaced by recorders, so
no mutant and no sandbox is started here (UNIT-CLASS).
"""
import importlib.util, pathlib, sys, unittest

HERE = pathlib.Path(__file__).resolve().parent
REPO = HERE.parents[1]
sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("lhm", HERE / "run_live_harness_mutants.py")
lhm = importlib.util.module_from_spec(spec)
spec.loader.exec_module(lhm)


UNDECLARED = []


class Defaults(unittest.TestCase):
    def call(self, argv):
        seen = []

        def baseline(wd, sb, tag):
            seen.append((wd, sb, wd.is_dir()))
            return {"status": "GREEN"}

        saved = lhm.baseline, lhm.run, sys.argv
        lhm.baseline, lhm.run = baseline, lambda wd, sb, only, jobs: {"M": {"status": "KILLED"}}
        sys.argv = ["run_live_harness_mutants.py"] + argv
        try:
            return lhm.main(), seen
        except SystemExit as e:
            if e.code == 77:  # nothing declared on this host: an honest SKIP, not a failure (R4-2)
                UNDECLARED.append(1)
                self.skipTest("work_dir_undeclared")
            raise
        finally:
            lhm.baseline, lhm.run, sys.argv = saved

    # oracle: SPECIFIED (requirement F7: the hand-stated sandbox argv prefix [bash, hermetic_sandbox.sh], '--' last, work dir outside the repo and removed afterwards)
    def test_no_arguments_runs_sandboxed_outside_the_repo(self):
        try:
            rc, seen = self.call([])
        except SystemExit as e:
            self.fail("refused to start without arguments: exit %s" % e.code)
        self.assertEqual(rc, 0)
        wd, sb, existed = seen[0]
        self.assertTrue(existed)
        self.assertFalse(wd == REPO or REPO in wd.parents, wd)
        self.assertEqual(sb[:2], ["bash", str(HERE / "fixtures" / "hermetic_sandbox.sh")])
        self.assertEqual(sb[-1], "--")
        for flag in ("--tmpdir", "--hits"):
            self.assertIn(wd, pathlib.Path(sb[sb.index(flag) + 1]).parents, flag)
        self.assertFalse(wd.exists(), "the work directory it made itself was left behind")

    # oracle: SPECIFIED (requirement P3: an explicitly empty --sandbox must give hand-stated exit 64 with nothing run)
    def test_an_empty_sandbox_is_still_refused(self):
        rc, seen = self.call(["--sandbox", ""])
        self.assertEqual((rc, seen), (64, []))


if __name__ == "__main__":
    res = unittest.main(exit=False).result
    if res.wasSuccessful() and UNDECLARED:
        print("SKIP reason=work_dir_undeclared (declare HELIX_WORK_DIR; see docs/scripts/scratch_root.md)")
        sys.exit(77)
    sys.exit(0 if res.wasSuccessful() else 1)
