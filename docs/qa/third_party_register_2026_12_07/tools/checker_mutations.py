#!/usr/bin/env python3
"""checker_mutations.py -- paired mutation run (section 1.1) for check_upstream_fork_register.py and its test.

Purpose
  Copies the checker and its hermetic test into a fresh directory per mutant, applies one source
  mutation to the checker copy, runs the copied test, and reports whether the test caught it (test
  exit != 0). An unmutated run is made last as the control: it must pass. A mutation whose text does
  not occur exactly once in the checker is STALE and fails the run (the checker changed under it).
Usage
  checker_mutations.py            (no arguments; the repository root is found from this file's path)
  All copies live in one temporary directory that is removed on exit; the test is run with TMPDIR set
  to it, so the test's own scratch directories are created and removed there too.
Outputs
  the checker and test sha256, one line per mutant, then the unmutated test's summary line.
Exit
  0 every mutant was caught and the unmutated test passed; 1 otherwise; 64 usage error.
Evidence class
  gate-logic only (section 11.4.289): it proves the test detects these defects of the checker; it
  proves nothing about any upstream repository.
"""
import hashlib
import os
import shutil
import subprocess
import sys
import tempfile

for _v in ("GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY "
           "GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE").split():
    os.environ.pop(_v, None)

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.normpath(os.path.join(HERE, "..", "..", "..", ".."))
SRC = os.path.join(REPO, "scripts", "upstream_forks", "check_upstream_fork_register.py")
TEST = os.path.join(REPO, "scripts", "upstream_forks", "tests", "test_check_upstream_fork_register.sh")

MUTANTS = [
    ("bare_name_accepted", '    if "/" not in path:', "    if False:"),
    ("security_private_unchecked", '            if v == "security-private":', "            if False:"),
    ("offline_reported_as_pass", "        return 3\n    print(\"VERDICT: PASS (%s)\" % summary)",
     "        return 0\n    print(\"VERDICT: PASS (%s)\" % summary)"),
    ("db_state_unchecked", '                report(got == (val or ""),', "                report(True,"),
    ("unmapped_words_ignored", '    report(not left, "every', '    report(True, "every'),
    ("vocab_second_group_dropped", "        while more is not None:", "        while False:"),
    ("sha256sums_unchecked", "                if parts[0] != sha256_of(full):", "                if False:"),
]


def run_test(tdir, env):
    r = subprocess.run(["bash", os.path.join(tdir, "tests", "test_check_upstream_fork_register.sh")],
                       capture_output=True, text=True, env=env)
    fails = [l[8:].split(" (exit")[0] for l in r.stdout.splitlines() if l.startswith("FAIL")]
    summary = (r.stdout.strip().splitlines() or [""])[-1]
    return r.returncode, fails, summary


def copy_pair(parent, prefix):
    tdir = tempfile.mkdtemp(prefix=prefix, dir=parent)
    os.makedirs(os.path.join(tdir, "tests"))
    shutil.copy(SRC, tdir)
    shutil.copy(TEST, os.path.join(tdir, "tests"))
    return tdir


def main():
    if len(sys.argv) != 1:
        print(__doc__)
        return 64
    for p in (SRC, TEST):
        if not os.path.isfile(p):
            print("BLIND: %s not found" % p)
            return 1
    print("checker sha256=%s" % hashlib.sha256(open(SRC, "rb").read()).hexdigest())
    print("test sha256=%s" % hashlib.sha256(open(TEST, "rb").read()).hexdigest())
    all_caught = True
    with tempfile.TemporaryDirectory(prefix="tp_register_mutations_") as parent:
        env = dict(os.environ, TMPDIR=parent)
        for name, old, new in MUTANTS:
            tdir = copy_pair(parent, "mut_%s_" % name)
            p = os.path.join(tdir, "check_upstream_fork_register.py")
            with open(p) as fh:
                text = fh.read()
            if text.count(old) != 1:
                print("mutant %s: STALE (mutation text found %d times)" % (name, text.count(old)))
                all_caught = False
                continue
            with open(p, "w") as fh:
                fh.write(text.replace(old, new))
            rc, fails, _ = run_test(tdir, env)
            caught = rc != 0
            all_caught = all_caught and caught
            print("mutant %s: test exit=%d %s; failing cases: %s" % (
                name, rc, "CAUGHT" if caught else "SURVIVED", "; ".join(fails) or "none"))
        rc, _, summary = run_test(copy_pair(parent, "unmutated_"), env)
        print("unmutated: test exit=%d %s" % (rc, summary))
    ok = all_caught and rc == 0
    print("RESULT: %s" % ("PASS (every mutant caught, control passed)" if ok else "FAIL"))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
