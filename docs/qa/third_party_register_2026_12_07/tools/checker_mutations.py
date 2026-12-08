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
    # round-2 reviewer code mutants C1-C12, re-expressed on the round-3 checker
    ("C1_shared_item", "report(item not in seen_item,", "report(True,"),
    ("C2_duplicate_tp", "report(tp not in seen_tp,", "report(True,"),
    ("C3_glob_always_true", "            if not hits:", "            if False:"),
    ("C4_tsv_item_in_db", "report(hit is not None,", "report(True,"),
    ("C5_field_line_header", 'report(col in header, "TSV field line', 'report(True, "TSV field line'),
    ("C6_lifecycle_dash", "ok = v in members or (v == EMPTY and col != life_col)", "ok = v in members or v == EMPTY"),
    ("C7_path_negative_blinded",
     '("path-negative", bool(tree.expand("docs/findings/zz-fabricated-needle-q9.md")[0]), False)',
     '("path-negative", False, False)'),
    ("C8_db_negative_blinded", '("db-negative", fab is not None, False)', '("db-negative", False, False)'),
    ("C9_tsv_duplicate_column", 'report(len(set(header)) == len(header), "TSV header', 'report(True, "TSV header'),
    ("C10_cell_count", "        if len(cells) != len(cols):", "        if False:"),
    ("C11_investigation_unchecked", "report(got_i == i_state,", "report(True,"),
    ("C12_reproduction_unchecked", "report(got_r == want_r,", "report(True,"),
    # round-3 classes
    ("manifest_hash_unchecked", "report(got == entries[key],", "report(True,"),
    ("manifest_missing_entry_ignored", "        if key not in entries:\n            report(False,",
     "        if key not in entries:\n            report(True,"),
    ("manifest_stale_ignored", "    for key in sorted(set(entries) - set(cited)):", "    for key in []:"),
    ("manifest_duplicate_ignored", "        if parts[1] in entries:", "        if False:"),
    ("ancestor_sums_unchecked", "and parts[0] != whole:", "and False:"),
    ("binding_unchecked", "report(binds == [tp],", "report(True,"),
    ("unbound_item_accepted", "            if not binds:\n                report(False,",
     "            if not binds:\n                report(True,"),
    ("deleted_row_accepted", "report(tp in row_items,", "report(True,"),
    ("licence_unchecked", "report(got_lic == licences[repo],", "report(True,"),
    ("fork_pin_count_unchecked", "report(pins == n_tsv,", "report(True,"),
    ("tsv_item_not_in_register", "report(row[item_col] in register_items,", "report(True,"),
    ("reversed_range_accepted", "            if a > b:", "            if False:"),
    ("dotdot_accepted", 'if any(s in ("", ".", "..") for s in segs):', "if False:"),
    ("token_grammar_unchecked", "        if m is None:  # refuses", "        if False and m is None:  # refuses"),
    ("second_header_accepted", "report(len(headers) == 1,", "report(True,"),
    ("anchor_blind_as_pass", "    if anchor_blind is not None:", "    if False:"),
    # round-2 mutants kept
    ("bare_name_accepted", "        if len(segs) < 2:", "        if False:"),
    ("security_private_unchecked", '            if v == "security-private":', "            if False:"),
    ("offline_reported_as_pass", "        return 3\n    print(\"VERDICT: PASS (%s)\" % summary)",
     "        return 0\n    print(\"VERDICT: PASS (%s)\" % summary)"),
    ("unmapped_words_ignored", '    report(not left, "every', '    report(True, "every'),
    ("vocab_second_group_dropped", "        while more is not None:", "        while False:"),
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
