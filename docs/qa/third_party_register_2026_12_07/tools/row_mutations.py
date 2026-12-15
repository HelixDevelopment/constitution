#!/usr/bin/env python3
"""row_mutations.py -- paired mutation run (section 1.1) for the full-suite row of the real register.

Purpose
  Applies one source mutation per run to a copy of scripts/upstream_forks/tests/test_real_upstream_fork_register.sh
  and runs scripts/upstream_forks/tests/test_real_row_judged.sh with ROW_UNDER_TEST pointing at the copy.
  That test judges the row with the full-suite runner's own judge(), so a mutant is CAUGHT when the
  test exits non-zero. A mutation whose text does not occur exactly once is STALE and fails the run.
  The unmutated row is run last as the control and must pass.
  A mutant that survives because another line of the row already enforces the same outcome is listed
  as EQUIVALENT in EXPECT below with the reason; any other survivor fails the run.
Usage
  row_mutations.py            (no arguments; the repository root is found from this file's path)
  ROW_JUDGED_TEST=<file> runs another revision of the judged-row test (used for the round-5 RED: the
  round-4 test against the RN mutants).
Outputs
  the row and test sha256, one line per mutant, then the control's summary line and a RESULT line.
Exit
  0 every mutant was caught or is a documented equivalent, and the control passed; 1 otherwise.
Evidence class
  gate-logic only (section 11.4.289): it proves the judged-row test detects these defects of the row.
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
ROW = os.path.join(REPO, "scripts", "upstream_forks", "tests", "test_real_upstream_fork_register.sh")
TEST = os.environ.get("ROW_JUDGED_TEST") or os.path.join(REPO, "scripts", "upstream_forks", "tests",
                                                         "test_real_row_judged.sh")

MUTANTS = [
    ("RM1_heading_always_present", "then heading=present; else heading=absent; fi",
     "then heading=present; else heading=present; fi"),
    ("RM2_summary_line_dropped", '    echo "SUMMARY: 1 passed, 0 failed"\n', ""),
    ("RM3_skip_exits_0", "  exit 77\n", "  exit 0\n"),
    ("RM4_skip_code_outside_set", 'SKIP_CODE="artifact_not_yet_built"', 'SKIP_CODE="not_built_yet"'),
    ("RM5_blind_accepted_with_heading", 'if [ "${rc}" -eq 3 ] && printf', 'if [ "${rc}" -ge 2 ] && printf'),
    ("RM6_checker_lines_unprefixed", "printf '%s\\n' \"${out}\" | sed 's/^/checker| /'", "printf '%s\\n' \"${out}\""),
    ("RM7_fail_lines_ignored", '[ "${fails}" -eq 0 ] || fail_row', 'true || fail_row'),
    ("RM8_controls_ignored", '[ "${controls_ok}" -ge 4 ] || fail_row', 'true || fail_row'),
    ("RM9_closed_set_emptied", 'SKIP_CODES="geo_restricted', 'SKIP_CODES="xx_geo_restricted'),
    ("RM10_missing_constitution_ignored", '[ -f "${ANCHOR_FILE}" ] || fail_row', 'true || fail_row'),
    ("RM11_skip_reason_dropped", '  echo "SKIP reason=${SKIP_CODE}"\n', '  echo "SKIP"\n'),
    ("RM12_fail_row_exits_0", 'echo "SUMMARY: 0 passed, 1 failed"; exit 1; }', 'echo "SUMMARY: 0 passed, 1 failed"; exit 0; }'),
    # reviewer round-4 row mutants RN1-RN7 (r4_mutants.py ROWS), verbatim
    ("RN1_heading_grep_unanchored", "grep -q '^### §11\\.4\\.305 —'", "grep -q '§11\\.4\\.305'"),
    ("RN2_heading_grep_prefix", "grep -q '^### §11\\.4\\.305 —'", "grep -q '^### §11\\.4\\.30'"),
    ("RN3_absent_branch_drops_every_other_check",
     "   && printf '%s' \"${verdict}\" | grep -q 'every other check passed'; then", "   ; then"),
    ("RN4_absent_branch_accepts_rc_ge_2", 'if [ "${rc}" -eq 2 ] && printf', 'if [ "${rc}" -ge 2 ] && printf'),
    ("RN5_first_verdict_line", "grep '^VERDICT: ' | tail -1", "grep '^VERDICT: ' | head -1"),
    ("RN6_fail_pattern_never_matches", "grep -c '^FAIL    ')", "grep -c '^FAIL: ')"),
    ("RN7_checker_stderr_dropped", "--offline 2>&1); rc=$?", "--offline 2>/dev/null); rc=$?"),
]
# survivors that are equivalent: another line of the row already forces the same outcome. Round 5 pins
# every former equivalent (RM5, RM7, RM8, RM10) and RN1, RN3-RN7 with checker-double cases, so none is left.
EXPECT = {}


def run_test(row_copy, env):
    r = subprocess.run(["bash", TEST], capture_output=True, text=True, env=dict(env, ROW_UNDER_TEST=row_copy))
    fails = [l[8:].split(" (row exit")[0] for l in r.stdout.splitlines() if l.startswith("FAIL")]
    summary = (r.stdout.strip().splitlines() or [""])[-1]
    return r.returncode, fails, summary


def main():
    if len(sys.argv) != 1:
        print(__doc__)
        return 1
    for p in (ROW, TEST):
        if not os.path.isfile(p):
            print("BLIND: %s not found" % p)
            return 1
    print("row sha256=%s" % hashlib.sha256(open(ROW, "rb").read()).hexdigest())
    print("test sha256=%s" % hashlib.sha256(open(TEST, "rb").read()).hexdigest())
    ok_all = True
    with tempfile.TemporaryDirectory(prefix="tp_row_mutations_") as parent:
        env = dict(os.environ, TMPDIR=parent)
        for name, old, new in MUTANTS:
            text = open(ROW).read()
            if text.count(old) != 1:
                print("mutant %s: STALE (mutation text found %d times)" % (name, text.count(old)))
                ok_all = False
                continue
            copy = os.path.join(parent, name + ".sh")
            open(copy, "w").write(text.replace(old, new))
            rc, fails, _ = run_test(copy, env)
            if rc != 0:
                state = "CAUGHT"
            elif name in EXPECT:
                state = "EQUIVALENT (%s)" % EXPECT[name]
            else:
                state, ok_all = "SURVIVED", False
            print("mutant %s: test exit=%d %s; failing cases: %s" % (name, rc, state, "; ".join(fails) or "none"))
        copy = os.path.join(parent, "unmutated.sh")
        shutil.copy(ROW, copy)
        rc, _, summary = run_test(copy, env)
        print("unmutated: test exit=%d %s" % (rc, summary))
    ok = ok_all and rc == 0
    print("RESULT: %s" % ("PASS (every mutant caught or a documented equivalent, control passed)" if ok else "FAIL"))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
