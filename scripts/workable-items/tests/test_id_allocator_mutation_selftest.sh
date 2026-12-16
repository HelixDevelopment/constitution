#!/usr/bin/env bash
# test_id_allocator_mutation_selftest.sh -- tests the kill criteria of test_id_allocator_mutation.sh
# (revision 12, review r7 N7: a run in which no test ran, or that failed without a FAIL or ERROR
# line, was counted as a kill).
#
# Documentation (§11.4.18): docs/guides/id_allocator_guide.md, section "Tests".
# Builds a scratch tree with a tiny tool, a tiny test file and a mutant list, copies the runner
# into it, runs the runner and checks its exit status and its verdict line for five cases:
#   killed   - a mutant its test catches:                              KILLED,   exit 0
#   survived - a mutant its test does not catch:                       SURVIVED, exit 1
#   stale    - a test name that selects no test:                       BLIND,    exit 2
#   no-fail  - a run that prints 'Ran N' and exits non-zero without a
#              FAIL or ERROR line (beside a killed mutant):            NO-RUN,   exit 1
#   no-run   - a mutant that stops the test file before any test runs,
#              printing a line that starts 'ERROR:' (beside a killed
#              mutant):                                                NO-RUN,   exit 1
# RUNNER=<path> tests another copy of the runner (the RED of revision 12 runs this against the
# revision-11 runner, which counts the mutants of stale, no-fail and no-run as KILLED, exit 0).
# Usage: test_id_allocator_mutation_selftest.sh
# Exit 0: every case as expected. Exit 1: a case differs. Exit 2: the scratch tree could not be made.
# HOME is never changed. Cleanup uses safe_rm_rf (scripts/lib/safe_rm.sh) on the mktemp directory.
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
runner="${RUNNER:-$here/test_id_allocator_mutation.sh}"
# shellcheck source=../../lib/safe_rm.sh
. "$here/../../lib/safe_rm.sh"

base="${TMPDIR:-/tmp}"
base="${base%/}"
scratch="$(mktemp -d "$base/idalloc-mutself.XXXXXXXX")"
[ -n "${scratch:-}" ] && [ -d "$scratch" ] || { echo "BLIND: mktemp -d failed" >&2; exit 2; }
trap 'safe_rm_rf "${scratch:?}" || echo "WARN: ${scratch:?} left in place" >&2' EXIT

wi="$scratch/scripts/workable-items"
mkdir -p "$wi/tests" "$scratch/scripts/lib" || exit 2
cp "$here/../../lib/safe_rm.sh" "$scratch/scripts/lib/safe_rm.sh" || exit 2
cp "$here/../../lib/protected_paths.list" "$scratch/scripts/lib/protected_paths.list" || exit 2
cp "$runner" "$wi/tests/test_id_allocator_mutation.sh" || exit 2
printf '# comment\nVALUE = 1\nEXIT_AFTER = None\n' > "$wi/id_allocator.py"
cat > "$wi/tests/test_id_allocator.py" <<'PYEOF'
import importlib.util, os, sys, unittest
_p = os.environ.get("ID_ALLOCATOR") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "..",
                                                    "id_allocator.py")
_s = importlib.util.spec_from_file_location("fake_tool", _p)
tool = importlib.util.module_from_spec(_s)
_s.loader.exec_module(tool)


class FakeTest(unittest.TestCase):
    def test_value(self):
        self.assertEqual(tool.VALUE, 1)


if __name__ == "__main__":
    prog = unittest.main(exit=False, verbosity=2)
    if tool.EXIT_AFTER is not None:
        sys.exit(tool.EXIT_AFTER)
    r = prog.result
    sys.exit(5 if not r.testsRun else (0 if r.wasSuccessful() else 1))   # 5: no test ran (3.12+)
PYEOF

mutants() { # $@: python list items (name, find, replace, tests)
  {
    echo "MUTANTS = ["
    printf '    %s,\n' "$@"
    echo "]"
    cat <<'PYEOF'


def apply_all(tool, sandbox):
    import os
    import sys
    src = open(tool).read()
    for name, find, repl, tests in MUTANTS:
        if src.count(find) != 1:
            sys.exit(f"BLIND: {name}: mutation site found {src.count(find)} times")
        with open(os.path.join(sandbox, name + ".py"), "w") as fh:
            fh.write(src.replace(find, repl))
        print(name + "\t" + ",".join(tests))


if __name__ == "__main__":
    import sys
    apply_all(sys.argv[1], sys.argv[2])
PYEOF
  } > "$wi/tests/id_allocator_mutants.py"
}

fails=0
case_() { # $1 case, $2 expected exit, $3 expected verdict regex; mutants already written
  local out rc
  out="$(TMPDIR="$scratch" bash "$wi/tests/test_id_allocator_mutation.sh" 2>&1)"
  rc=$?
  if [ "$rc" -eq "$2" ] && printf '%s\n' "$out" | grep -qE "$3"; then
    echo "ok   $1: exit $rc, verdict /$3/"
  else
    echo "FAIL $1: exit $rc (want $2), verdict /$3/ $(printf '%s\n' "$out" | grep -cE "$3") times"
    printf '%s\n' "$out" | sed 's/^/     | /'
    fails=$((fails + 1))
  fi
}

mutants '("M-value", "VALUE = 1\n", "VALUE = 2\n", ["test_value"])'
case_ killed 0 '^KILLED +M-value by: FAIL: test_value'
mutants '("M-comment", "# comment\n", "# changed\n", ["test_value"])'
case_ survived 1 '^SURVIVED M-comment'
mutants '("M-value", "VALUE = 1\n", "VALUE = 2\n", ["test_value"])' \
        '("M-stale", "VALUE = 1\n", "VALUE = 3\n", ["no_such_test_name"])'
case_ stale 2 '^BLIND: test names that select no test: no_such_test_name'
mutants '("M-value", "VALUE = 1\n", "VALUE = 2\n", ["test_value"])' \
        '("M-exit", "EXIT_AFTER = None\n", "EXIT_AFTER = 1\n", ["test_value"])'
case_ no-fail 1 '^NO-RUN +M-exit \(exit 1, Ran 1, no FAIL or ERROR line\)'
mutants '("M-value", "VALUE = 1\n", "VALUE = 2\n", ["test_value"])' \
        '("M-load", "EXIT_AFTER = None\n", "raise SystemExit(\"ERROR: the tool refused to load\")\n", ["test_value"])'
case_ no-run 1 "^NO-RUN +M-load \\(exit 1, no 'Ran N tests' with N > 0\\)"

echo "cases: failed=$fails"
[ "$fails" -eq 0 ]
