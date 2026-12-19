#!/usr/bin/env bash
# test_id_allocator_mutation.sh -- paired mutation proof (§1.1) for scripts/workable-items/id_allocator.py.
#
# Documentation (§11.4.18): docs/guides/id_allocator_guide.md, section "Tests".
# The mutants are data in id_allocator_mutants.py (name, find, replace, tests): the author's M1-M8,
# the reviewer mutants RM1-RM6 (review round 1), RV1-RV6 (review round 2) and RX1-RX4 (review
# round 3; RX2 ported), RY1/RY2/RY4/RY5/RY16/RY17/RY18/RY23/RY26 (review round 4, verbatim; RY15
# ported, RY7 inverted as R5-no-link-is-proof), and the author's R2-* / R3-* / R4-* / R5-* for
# tool revisions 2 to 5, RZ2/RZ4/RZ5/RZ6/RZ8/RZ9/RZ13 (review round 5) and R6-* (revision 6, the
# structural replacement; most revision-5 extraction mutants PORTED) (labels and ports explained
# in id_allocator_mutants.py), RB15/RB22/RB32 (review of revision 6) and R7-* (its follow-ups),
# RC1-RC10 (review of revision 7, verbatim) and R8-* (revision 8, the structural round),
# RD1-RD4/RD6-RD9 (review of revision 8, verbatim), R9-* (revision 9), RE1-RE8 (review of
# revision 9; RE1-RE3/RE7 ported), R10-* / R10-decoder-* / *-PORTED (revision 10, the
# structural replacement of the database read), RW1/RW9 (review of revision 10, verbatim; RW2
# equivalent, not run) and R11-* / *-PORTED11 (revision 11), RR2/RR3/RR4/RR13/RR16/RR30/RR46/
# RR47 (review of revision 11, verbatim), R12-* (revision 12), X2/X3/X6/X8/X12 (review r8 of
# revision 12, verbatim) and R13-* (revision 13). X8 is killed only on sqlite 3.48 or later (its
# layouts need contentless_unindexed): run this script with a 3.53 python3 first on PATH. A test name may be a
# substring (unittest -k): it selects every generated cell whose name contains it.
# For each mutant: copy the tool into a mktemp sandbox, apply ONE textual mutation (the find text
# must occur exactly once), run the named tests against the mutant (ID_ALLOCATOR=...), and require
# a FAIL. The unmutated tool must pass the same tests first.
# A mutant counts as KILLED only when its run printed 'Ran N tests' with N > 0 AND at least one
# 'FAIL:' or 'ERROR:' line (revision 12, review r7 N7: Python 3.12+ unittest exits 5 when no test
# ran, which a bare non-zero exit counted as a kill). Anything else that is not a pass is NO-RUN,
# and any NO-RUN fails the run. Before any run, every test name must select at least one test
# (a stale name is BLIND, exit 2).
# --full: run the WHOLE suite against every mutant instead of its named tests (slower; the mode
# the independent reviewer uses). Usage: test_id_allocator_mutation.sh [--full]
# Exit 0: baseline green and every mutant killed. Exit 1: a mutant survived or did not run, or the
# baseline failed. Exit 2: the sandbox or a mutation could not be applied, or a test name selects
# no test.
# HOME is never changed. Cleanup uses safe_rm_rf first. safe_rm_rf fails closed when HOME is
# unset (scripts/lib/safe_rm.sh: "HOME is unset or empty (failing closed)"), which is the normal
# state under `bwrap --clearenv` (the reviewer's sandbox); this script must not set HOME to
# satisfy it (section 11.4.287(C)(2)). The fallback is the guarded form of section 11.4.287(C)(1):
# `${VAR:?}` expansions, a base that is /tmp or absolute and at least two components deep, a sandbox
# that is exactly "$base/idalloc-mut.<8 chars>" as made by mktemp here. Anything else is left in
# place with a warning, never deleted.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u
full=0
case "${1:-}" in
  --full) full=1 ;;
  "") ;;
  *) echo "usage: $0 [--full]" >&2; exit 2 ;;
esac
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tool="$here/../id_allocator.py"
tests="$here/test_id_allocator.py"
# shellcheck source=../../lib/safe_rm.sh
. "$here/../../lib/safe_rm.sh"

sandbox_base="${TMPDIR:-/tmp}"
sandbox_base="${sandbox_base%/}"
sandbox="$(mktemp -d "$sandbox_base/idalloc-mut.XXXXXXXX")"
[ -n "${sandbox:-}" ] && [ -d "$sandbox" ] || { echo "BLIND: mktemp -d failed" >&2; exit 2; }
cleanup() {
  safe_rm_rf "${sandbox:?}" 2>/dev/null && return 0
  [ -d "${sandbox:?}" ] || return 0
  local leaf="${sandbox##*/}"
  case "${sandbox_base:?}" in
    /tmp|/*/*) ;;
    *) echo "WARN: sandbox ${sandbox:?} left in place (base too shallow)" >&2; return 0 ;;
  esac
  if [ "${sandbox:?}" = "${sandbox_base:?}/$leaf" ] && [[ "$leaf" =~ ^idalloc-mut\.[A-Za-z0-9]{8}$ ]]; then
    rm -rf -- "${sandbox:?}"
  else
    echo "WARN: sandbox ${sandbox:?} left in place (unexpected path)" >&2
  fi
}
trap cleanup EXIT

run_tests() { # $1 tool, rest: test names (ignored with --full: the whole suite runs)
  local t="$1"; shift
  local ks=() k
  if [ "$full" -eq 0 ]; then
    for k in "$@"; do ks+=(-k "$k"); done
  fi
  ID_ALLOCATOR="$t" python3 "$tests" "${ks[@]}" >"$sandbox/last.log" 2>&1
}

ran_count() { # the N of the last run's 'Ran N tests in' line, 0 when there is none
  local n
  n="$(sed -nE 's/^Ran ([0-9]+) tests? in .*/\1/p' "$sandbox/last.log" | tail -1)"
  echo "${n:-0}"
}

# apply every mutant into $sandbox/<name>.py; list.tsv = name<TAB>tests(comma)
if ! python3 "$here/id_allocator_mutants.py" "$tool" "$sandbox" >"$sandbox/list.tsv"; then
  echo "BLIND: mutants could not be applied"; exit 2
fi

# MUTANT_FILTER (an extended regular expression on the mutant name) runs only the mutants it matches: a partial run
# for a fix round, never a substitute for the whole run (the summary line says "filtered").
if [ -n "${MUTANT_FILTER:-}" ]; then
  grep -E -- "${MUTANT_FILTER}" "$sandbox/list.tsv" >"$sandbox/list.f" || { echo "BLIND: MUTANT_FILTER matches no mutant"; exit 2; }
  mv "$sandbox/list.f" "$sandbox/list.tsv"
  echo "filtered: $(wc -l <"$sandbox/list.tsv") mutants match MUTANT_FILTER"
fi
all_tests="$(cut -f2 "$sandbox/list.tsv" | tr ',' '\n' | sort -u)"
# every test name must select at least one test (unittest -k: '*name*' on the full test name)
if ! (cd "$here" && python3 - "$sandbox/list.tsv" <<'PYEOF'
import sys, unittest
import test_id_allocator as t
names = sorted({n for line in open(sys.argv[1]) for n in line.rstrip("\n").split("\t")[1].split(",") if n})
loader = unittest.TestLoader()
bad = []
for n in names:
    loader.testNamePatterns = [f"*{n}*"]
    if loader.loadTestsFromModule(t).countTestCases() == 0:
        bad.append(n)
if bad or not names:
    sys.exit("BLIND: test names that select no test: " + (", ".join(bad) or "(no names)"))
print(f"test names: {len(names)}, each selects at least one test")
PYEOF
); then
  exit 2
fi
# shellcheck disable=SC2086
if ! run_tests "$tool" $all_tests || [ "$(ran_count)" -eq 0 ]; then
  echo "FAIL baseline: unmutated tool fails the selected tests (or none ran)"; cat "$sandbox/last.log"; exit 1
fi
if [ "$full" -eq 1 ]; then
  echo "baseline: full suite green ($(grep -E '^Ran ' "$sandbox/last.log"))"
else
  echo "baseline: green on $(echo "$all_tests" | wc -l) tests"
fi

killed=0 survived=0 norun=0 timeouts=0
while IFS=$'\t' read -r name tlist; do
  # shellcheck disable=SC2046
  run_tests "$sandbox/$name.py" $(echo "$tlist" | tr ',' ' ')
  rc=$?
  ran="$(ran_count)"
  if [ "$ran" -eq 0 ]; then
    echo "NO-RUN   $name (exit $rc, no 'Ran N tests' with N > 0)"; norun=$((norun + 1))
  elif [ "$rc" -eq 0 ]; then
    echo "SURVIVED $name"; survived=$((survived + 1))
  elif grep -qE '^(FAIL|ERROR):' "$sandbox/last.log"; then
    mark="KILLED  "
    if grep -q 'TimeoutExpired' "$sandbox/last.log"; then   # review s4 S4-7: a kill by a hung run is said to be one
      mark="KILLED(TIMEOUT)"; timeouts=$((timeouts + 1))
    fi
    echo "$mark $name by: $(grep -E '^(FAIL|ERROR):' "$sandbox/last.log" | sed 's/ (__main__.*//' | sort -u | tr '\n' ' ')"
    killed=$((killed + 1))
  else
    echo "NO-RUN   $name (exit $rc, Ran $ran, no FAIL or ERROR line)"; norun=$((norun + 1))
  fi
done <"$sandbox/list.tsv"
echo "mutants: killed=$killed (of which by timeout: $timeouts) survived=$survived no-run=$norun"
[ "$survived" -eq 0 ] && [ "$norun" -eq 0 ] && [ "$killed" -gt 0 ]
