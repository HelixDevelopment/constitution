#!/usr/bin/env python3
"""R5-2: the shadow mutation runner must kill by BEHAVIOUR, not by the text census. A mutant that only changes the text of an
enumerated `lost` line (behaviour identical) must SURVIVE the runner's run and be KILLED by the plain suite (census in)."""
from __future__ import annotations

import os
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import id_allocator_shadow_mutation as R  # noqa: E402

CENSUS = ["-k", "lost_collection"]
# behaviour-neutral text edit of an enumerated site (extra space inside the call): only the census can see it
FIND, REPL = "rec.lost.append(name)   # ROOT-LSTAT", "rec.lost.append( name )   # ROOT-LSTAT"


class RunnerKillsBehaviourally(unittest.TestCase):
    def setUp(self):
        self.box = tempfile.mkdtemp(prefix="idalloc-runner-test-")
        for f in ("id_allocator_places.py", "id_allocator_exclusions.tsv"):
            shutil.copy(os.path.join(R.WI, f), self.box)
        src = open(R.SRC, encoding="utf-8").read()
        self.assertEqual(src.count(FIND), 1)
        self.tool = os.path.join(self.box, "id_allocator.py")
        open(self.tool, "w", encoding="utf-8").write(src.replace(FIND, REPL))

    def tearDown(self):
        shutil.rmtree(self.box)

    def test_text_only_mutant_is_seen_by_the_census_alone(self):
        env = dict(os.environ, ID_ALLOCATOR=self.tool, PYTHONDONTWRITEBYTECODE="1")
        env.pop("IDALLOC_MUTATION_RUN", None)
        p = subprocess.run([sys.executable, R.TEST, *CENSUS], env=env, capture_output=True, text=True)
        self.assertNotEqual(p.returncode, 0, "control: the plain suite's census must notice a text edit of an enumerated line")
        self.assertIn("FAIL: test_lost_collection_sites_are_the_enumerated_ones", p.stdout + p.stderr)

    def test_runner_run_does_not_count_that_text_edit_as_a_kill(self):
        rc, n, out = R.run(self.tool, CENSUS)
        self.assertGreater(n, 0, "the census test must still be collected (and skipped), not absent")
        self.assertEqual(rc, 0, out[-600:])
        self.assertIn("skipped", out)

    def test_an_exported_run_variable_outside_the_runner_is_announced(self):
        """N-1: IDALLOC_MUTATION_RUN=1 alone (a normal shell) skips the census but prints a WARNING; the runner's own run does not."""
        env = dict(os.environ, ID_ALLOCATOR=self.tool, PYTHONDONTWRITEBYTECODE="1", IDALLOC_MUTATION_RUN="1")
        env.pop("IDALLOC_MUTATION_RUNNER", None)
        p = subprocess.run([sys.executable, R.TEST, *CENSUS], env=env, capture_output=True, text=True)
        self.assertIn("WARNING: IDALLOC_MUTATION_RUN=1 is set outside the mutation runner", p.stderr)
        self.assertIn("skipped", p.stderr)
        rc, n, out = R.run(self.tool, CENSUS)
        self.assertGreater(n, 0)
        self.assertNotIn("WARNING: IDALLOC_MUTATION_RUN", out)

    def test_both_variables_exported_in_a_shell_are_announced_too(self):
        """R7-N2: IDALLOC_MUTATION_RUN=1 and IDALLOC_MUTATION_RUNNER=1 exported by hand (not the runner's pid) must not skip the census unseen."""
        env = dict(os.environ, ID_ALLOCATOR=self.tool, PYTHONDONTWRITEBYTECODE="1", IDALLOC_MUTATION_RUN="1", IDALLOC_MUTATION_RUNNER="1")
        p = subprocess.run([sys.executable, R.TEST, *CENSUS], env=env, capture_output=True, text=True)
        self.assertIn("WARNING: IDALLOC_MUTATION_RUN=1 is set outside the mutation runner", p.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=1)
