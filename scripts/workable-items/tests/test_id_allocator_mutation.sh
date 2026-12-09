#!/usr/bin/env bash
# test_id_allocator_mutation.sh -- paired mutation proof (§1.1) for scripts/workable-items/id_allocator.py.
#
# Documentation (§11.4.18): docs/guides/id_allocator_guide.md, section "Tests".
# The mutants are data in id_allocator_mutants.py (name, find, replace, tests): the author's M1-M8,
# the review-round-1 reviewer mutants RM1-RM6 verbatim, and R2-* for the round-2 fixes.
# For each mutant: copy the tool into a mktemp sandbox, apply ONE textual mutation (the find text
# must occur exactly once), run the named tests against the mutant (ID_ALLOCATOR=...), and require
# at least one FAIL. The unmutated tool must pass the same tests first.
# Exit 0: baseline green and every mutant killed. Exit 1: a mutant survived or the baseline failed.
# Exit 2: the sandbox or a mutation could not be applied.
# HOME is never changed. Cleanup uses safe_rm_rf; when that refuses (for example HOME unset, which
# safe_rm_rf treats as a config error) the sandbox is removed only if it is still the directory
# this script created under its recorded base, so the sandbox never leaks.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u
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
  case "${sandbox:?}" in
    "${sandbox_base:?}"/idalloc-mut.*) [ ! -d "${sandbox:?}" ] || rm -rf -- "${sandbox:?}" ;;
    *) echo "WARN: sandbox ${sandbox:?} left in place (unexpected path)" >&2 ;;
  esac
}
trap cleanup EXIT

run_tests() { # $1 tool, rest: test names
  local t="$1"; shift
  local ks=() k
  for k in "$@"; do ks+=(-k "$k"); done
  ID_ALLOCATOR="$t" python3 "$tests" "${ks[@]}" >"$sandbox/last.log" 2>&1
}

# apply every mutant into $sandbox/<name>.py; list.tsv = name<TAB>tests(comma)
if ! python3 "$here/id_allocator_mutants.py" "$tool" "$sandbox" >"$sandbox/list.tsv"; then
  echo "BLIND: mutants could not be applied"; exit 2
fi

all_tests="$(cut -f2 "$sandbox/list.tsv" | tr ',' '\n' | sort -u)"
# shellcheck disable=SC2086
if ! run_tests "$tool" $all_tests; then
  echo "FAIL baseline: unmutated tool fails the selected tests"; cat "$sandbox/last.log"; exit 1
fi
echo "baseline: green on $(echo "$all_tests" | wc -l) tests"

killed=0 survived=0
while IFS=$'\t' read -r name tlist; do
  # shellcheck disable=SC2046
  if run_tests "$sandbox/$name.py" $(echo "$tlist" | tr ',' ' '); then
    echo "SURVIVED $name"; survived=$((survived + 1))
  else
    echo "KILLED   $name"; killed=$((killed + 1))
  fi
done <"$sandbox/list.tsv"
echo "mutants: killed=$killed survived=$survived"
[ "$survived" -eq 0 ] && [ "$killed" -gt 0 ]
