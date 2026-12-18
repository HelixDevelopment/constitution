#!/usr/bin/env bash
# scripts/pr/selftest.sh -- the deterministic, hermetic self-test of the pull-request delivery engine.
#
# Purpose
#   Run EVERY test suite of scripts/pr/ and print one summary line per suite plus a total. This is the entry
#   point a consumer wires into its pre-build sweep (see docs/guides/pr_delivery_engine_guide.md, "Wiring").
#   Nothing here contacts a provider: the `gh`, `glab` and `curl` command lines are replaced by replay shims
#   (tests/pr/fixtures/bin) that answer from JSON scenarios, and the "provider repository" is a local bare
#   repository reached through a `url.<path>.insteadOf` rewrite. No socket is opened, no account is used.
#
# Usage
#   scripts/pr/selftest.sh [--suite NAME] [--quiet]
#     --suite NAME   run one suite (config | preflight | lifecycle | recovery | edge_cases | independence)
#     --quiet        print only the totals
#   -h | --help      this text
#
# Inputs
#   tests/pr/test_pr_*.sh   the suites; tests/pr/lib.sh the harness; tests/pr/fixtures the replay shims
#
# Outputs
#   one line per suite (`suite: N passed, M failed`), then the total. Exit 0 when every assertion passed,
#   1 when any failed.
#
# Side-effects
#   Creates and removes temporary sandboxes under $TMPDIR (tests/pr/lib.sh owns them; each is a mktemp child
#   with the `prtest.` prefix and is removed by the suite's own EXIT trap). Changes no repository state and
#   creates no branch, commit, push or pull request.
#
# Dependencies
#   bash >= 4, git, python3 (the replay shims), and the real coreutils the suites use. No network.
#
# Cross-references
#   docs/scripts/selftest.md, docs/manuals/pr_delivery_engine_manual.md, docs/guides/pr_delivery_task_guide.md,
#   scripts/pr/selftest_mutations.sh,
#   11.4.18 (this block), 11.4.50 (determinism), 11.4.289(C)(2) (the shims are gate-logic doubles).
#
# Classification: universal (11.4.17) -- no project literal.
#
# Last verified: 2026-12-04 (see docs/scripts/selftest.md for the recorded counts).

for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u
PR_SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
PR_ROOT="$(cd "$PR_SELF_DIR/../.." && pwd -P)"
SUITES="config preflight lifecycle recovery edge_cases independence"
QUIET=0
ONLY=""

while [ $# -gt 0 ]; do
  case "$1" in
    --suite) ONLY="${2:-}"; shift 2 ;;
    --suite=*) ONLY="${1#*=}"; shift ;;
    --quiet|-q) QUIET=1; shift ;;
    -h|--help) sed -n '2,40p' "$0"; exit 0 ;;
    *) echo "selftest: unknown argument: $1" >&2; exit 2 ;;
  esac
done

if [ -n "$ONLY" ]; then
  case " $SUITES " in *" $ONLY "*) SUITES="$ONLY" ;; *) echo "selftest: unknown suite: $ONLY" >&2; exit 2 ;; esac
fi

total_pass=0
total_fail=0
failed_suites=""
for s in $SUITES; do
  t="$PR_ROOT/tests/pr/test_pr_$s.sh"
  if [ ! -f "$t" ]; then
    echo "selftest: missing suite: $t" >&2
    failed_suites="$failed_suites $s"
    total_fail=$((total_fail + 1))
    continue
  fi
  # ONE run per suite: the output is captured once and then both printed and parsed. Running the suite twice
  # (once to display, once to parse) doubled the wall clock and re-ran stateful cases for no gain.
  out="$(bash "$t" 2>&1)"
  if [ "$QUIET" -eq 0 ]; then printf '%s\n' "$out" | sed -e 's/^/  /'; fi
  line="$(printf '%s\n' "$out" | tail -1)"
  p="$(printf '%s' "$line" | sed -n 's/.*: \([0-9]*\) passed.*/\1/p')"
  f="$(printf '%s' "$line" | sed -n 's/.*, \([0-9]*\) failed.*/\1/p')"
  [ -n "$p" ] || p=0
  [ -n "$f" ] || f=1
  total_pass=$((total_pass + p))
  total_fail=$((total_fail + f))
  [ "$f" -eq 0 ] || failed_suites="$failed_suites $s"
  printf 'suite %-12s %s passed, %s failed\n' "$s" "$p" "$f"
done

printf 'TOTAL: %d passed, %d failed\n' "$total_pass" "$total_fail"
if [ -n "$failed_suites" ]; then
  printf 'FAILED SUITES:%s\n' "$failed_suites"
  exit 1
fi
printf 'RESULT: PASS\n'
exit 0
