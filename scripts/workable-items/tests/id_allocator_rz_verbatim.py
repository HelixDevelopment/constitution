#!/usr/bin/env python3
"""Apply the review-round-5 reviewer mutants VERBATIM to revision 5 and run this suite against each.

Revision 6 replaced the text-extraction code, so the reviewer's find texts no longer occur in
id_allocator.py; tests/id_allocator_mutants.py carries PORTED versions. This script shows the
verbatim ones die too: it takes revision 5 of the tool from git (REV5 below), checks that each
find text occurs exactly once, applies the replacement, and runs the named revision-6 tests with
ID_ALLOCATOR pointing at the mutant.

For every mutant it reports two runs:
  baseline  the named tests against UNMUTATED revision 5 (shows whether the test's behaviour
            already held on revision 5, i.e. whether the mutant demonstrably applies there)
  mutant    the named tests against the mutant (KILLED = at least one test failed)
A mutant counts as killed-on-behaviour only when baseline PASSES and mutant FAILS. A baseline
that fails means revision 5 lacked the behaviour; the result is reported as "baseline-red", never
as a kill.

Usage: python3 tests/id_allocator_rz_verbatim.py [--work DIR]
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
REV5 = "25a3ad53deabf2e6bec502e1f34bd864998365d3"
PATH = "scripts/workable-items/id_allocator.py"

# (name, find, replace, tests) -- find/replace copied verbatim from the reviewer's rz_mutants.py
RZ = [
    ("RZ2-no-utf32-alignment-2", '("utf-32-le", 1), ("utf-32-le", 2),', '("utf-32-le", 1),',
     ["test_r6_utf32_le_at_alignment_2_is_read"]),
    ("RZ4-wide-views-only-in-first-8000", 'if b"\\0" in data:\n        base +=',
     'if b"\\0" in data[:8000]:\n        base +=', ["test_r6_wide_text_after_8000_bytes_is_read"]),
    ("RZ5-markup-strip-raw-only", 'if b"<" in b and b">" in b:',
     'if b is data and b"<" in b and b">" in b:', ["test_r6_markup_split_in_wide_text_is_read"]),
    ("RZ6-skip-encrypted-zip-members", "if info.is_dir():\n                        continue",
     "if info.is_dir() or info.flag_bits & 1:\n                        continue",
     ["test_r6_encrypted_zip_member_is_unknown"]),
    ("RZ8-budget-not-shared-across-levels", "yield from texts(x, budget, depth + 1)",
     "yield from texts(x, None, depth + 1)", ["test_r6_budget_shared_across_nesting_levels"]),
    ("RZ9-tag-message-raw-only", 'note_texts(tag_text, rx, scan, "tag:" + msg_sha[:8])',
     'for m in rx.finditer(tag_text):\n            scan.note_mention(m.group(1), "tag:" + msg_sha[:8])',
     ["test_r6_wide_tag_message_is_read"]),
    ("RZ13-runtimeerror-not-caught", "RuntimeError, NotImplementedError) as e:",
     "NotImplementedError) as e:", ["test_r6_encrypted_zip_with_a_found_id_is_used"]),
]


def run(tool, tests):
    args = [sys.executable, SUITE]
    for t in tests:
        args += ["-k", t]
    env = dict(os.environ, ID_ALLOCATOR=tool)
    r = subprocess.run(args, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=1800)
    return r.returncode == 0


def main():
    work = None
    if len(sys.argv) == 3 and sys.argv[1] == "--work":
        work = sys.argv[2]
    elif len(sys.argv) != 1:
        print(__doc__)
        return 2
    work = work or tempfile.mkdtemp(prefix="rz-verbatim.")
    top = subprocess.run(["git", "-C", HERE, "rev-parse", "--show-toplevel"],
                         stdout=subprocess.PIPE, text=True, check=False).stdout.strip()
    src = subprocess.run(["git", "-C", top, "show", f"{REV5}:{PATH}"],
                         stdout=subprocess.PIPE, text=True, check=False)
    if src.returncode != 0 or not src.stdout:
        print(f"cannot read {PATH} at {REV5}")
        return 2
    base = os.path.join(work, "rev5.py")
    with open(base, "w") as f:
        f.write(src.stdout)
    bad = 0
    for name, find, repl, tests in RZ:
        n = src.stdout.count(find)
        if n != 1:
            print(f"{name}: find text occurs {n} times in revision 5")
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
    print(f"{len(RZ) - bad}/{len(RZ)} killed on behaviour")
    return 0 if bad == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
