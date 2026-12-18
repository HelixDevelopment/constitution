#!/usr/bin/env python3
"""Apply the review-r5 reviewer mutants RV1-RV8 VERBATIM to revision 9 and run this suite against each.

Revision 10 replaced the database read (a private snapshot instead of a read-only URI, the
catalogue instead of CREATE-text tests), so five of the reviewer's find texts no longer occur in
id_allocator.py; tests/id_allocator_mutants.py carries them as RE1-RE8 (RE1, RE2, RE3, RE7, RE8
PORTED; RE4, RE5 verbatim; RE6 the same change on a shorter find text). This script shows the verbatim ones die too: it takes revision 9 of the tool from git
(REV9 below), checks that each find text occurs exactly once, applies the replacement, and runs
the named revision-10 tests with ID_ALLOCATOR pointing at the mutant. The find/replace texts are
the reviewer's (/mnt/DATA7TB/claude-tmp/reviews/ida_r5_review.dzqDtb/mut/RV*.py, the one changed
line each, diffed against revision 9).

For every mutant it reports two runs:
  baseline  the named tests against UNMUTATED revision 9 (shows whether the test's behaviour
            already held on revision 9, i.e. whether the mutant demonstrably applies there)
  mutant    the named tests against the mutant (KILLED = at least one test failed)
A mutant counts as killed-on-behaviour only when baseline PASSES and mutant FAILS. A baseline
that fails means revision 9 lacked the behaviour; the result is reported as "baseline-red", never
as a kill.

Usage: python3 tests/id_allocator_rv_verbatim.py [--work DIR]
Exit: 0 every mutant killed-on-behaviour; 1 otherwise; 2 setup error (git, find text count).
The work directory (default: a new mktemp directory) holds only the extracted tool copies.
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)

for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 - the census gate accepts this scrub only in the "...".split() shape (git_env_class_census.py py_top_scrub)
    _ge_os.environ.pop(_ge_v, None)
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
SUITE = os.path.join(HERE, "test_id_allocator.py")
REV9 = "882ae75e7d270fef6d589fc77c235533f84afaf2"
PATH = "scripts/workable-items/id_allocator.py"

_CONNECT = "        con = sqlite3.connect(ro_uri(path), uri=True)"
_CONTENT_RX = """                          r"\\bcontent\\s*=\\s*(?:''|\\"\\")")"""
_APPEND = 'scan.db_ids.setdefault(n, []).append((label, atm_id, _text(title) or "", _text(created)))'

# (name, find, replace, tests) -- find/replace copied verbatim from the reviewer's mutant files
RV = [
    ("RV1-wal-ignored-for-sibling", _CONNECT,
     '        con = sqlite3.connect(ro_uri(path) + ("&immutable=1" if label.startswith("worktree:/") else ""), uri=True)',
     ["test_r9_db_sibling_wal_only"]),
    ("RV2-sibling-opened-read-write", _CONNECT,
     '        con = sqlite3.connect(ro_uri(path).replace("?mode=ro", "?mode=rw") if label.startswith("worktree:/") else ro_uri(path), uri=True)',
     ["test_r9_db_sibling_wal_only"]),
    ("RV3-contentless-fts4-dropped", _CONTENT_RX,
     """                          r"\\bcontent\\s*=\\s*(?:'')")""",
     ["test_r9_db_own_contentless_fts4_content_1"]),
    ("RV4-items-decoded-backslashreplace", '        return v.decode("utf-8", "surrogateescape")',
     '        return v.decode("utf-8", "backslashreplace")', ["test_r10_adv13_decoder_matrix"]),
    ("RV5-reservation-case-insensitive", '            m = re.fullmatch(re.escape(prefix) + r"-([0-9]+)", tail)',
     '            m = re.fullmatch(re.escape(prefix) + r"-([0-9]+)", tail, re.I)',
     ["test_r10_lowercase_reservation_name_is_not_a_reservation"]),
    ("RV6-union-without-root", "                    parent[find(i)] = find(j)",
     "                    parent[i] = find(j)", ["test_audit_is_order_independent"]),
    ("RV7-every-fts-cannot-read", _CONTENT_RX, '                          r"")',
     ["test_r9_db_own_fts5_external_table", "test_r9_db_own_stored_fts5"]),
    ("RV8-created-at-replace", _APPEND,
     _APPEND.replace("_text(created)", 'created.decode("utf-8", "replace") if isinstance(created, bytes) else created'),
     ["test_r10_adv13_decoder_matrix"]),
]


def run(tool, tests):
    args = [sys.executable, SUITE]
    for t in tests:
        args += ["-k", t]
    env = dict(os.environ, ID_ALLOCATOR=tool)
    r = subprocess.run(args, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=1800, check=False)
    return r.returncode == 0


def main():
    work = None
    if len(sys.argv) == 3 and sys.argv[1] == "--work":
        work = sys.argv[2]
    elif len(sys.argv) != 1:
        print(__doc__)
        return 2
    work = work or tempfile.mkdtemp(prefix="rv-verbatim.")
    top = subprocess.run(["git", "-C", HERE, "rev-parse", "--show-toplevel"],
                         stdout=subprocess.PIPE, text=True, check=False).stdout.strip()
    src = subprocess.run(["git", "-C", top, "show", f"{REV9}:{PATH}"],
                         stdout=subprocess.PIPE, text=True, check=False)
    if src.returncode != 0 or not src.stdout:
        print(f"cannot read {PATH} at {REV9}")
        return 2
    base = os.path.join(work, "rev9.py")
    with open(base, "w") as f:
        f.write(src.stdout)
    bad = 0
    for name, find, repl, tests in RV:
        n = src.stdout.count(find)
        if n != 1:
            print(f"{name}: find text occurs {n} times in revision 9")
            return 2
        mut = os.path.join(work, name + ".py")
        with open(mut, "w") as f:
            f.write(src.stdout.replace(find, repl))
        b = run(base, tests)
        m = run(mut, tests)
        verdict = "KILLED-ON-BEHAVIOUR" if b and not m else ("baseline-red" if not b else "SURVIVED")
        if verdict != "KILLED-ON-BEHAVIOUR":
            bad += 1
        print(f"{name}: baseline={'PASS' if b else 'FAIL'} mutant={'PASS' if m else 'FAIL'} {verdict}",
              flush=True)
    print(f"{len(RV) - bad}/{len(RV)} killed on behaviour")
    return 0 if bad == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
