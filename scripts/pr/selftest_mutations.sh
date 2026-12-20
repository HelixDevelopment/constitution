#!/usr/bin/env bash
# scripts/pr/selftest_mutations.sh -- the paired mutation test (section 1.1) of the pull-request delivery engine.
#
# Purpose
#   Prove that the engine's load-bearing assertions can FAIL. For each case the engine is run once for real
#   (it must refuse) and once as a MUTANT copy with exactly one assertion removed (it must then do the wrong
#   thing). A mutation the engine survives proves the assertion was decoration. This is the entry point a
#   consumer wires next to scripts/pr/selftest.sh.
#
# Usage
#   scripts/pr/selftest_mutations.sh [--quiet]
#   -h | --help   this text
#
# Inputs
#   tests/pr/test_pr_mutations.sh (the cases) and the same hermetic harness the other suites use.
#
# Outputs
#   one line per case plus the totals; exit 0 when every mutant was killed, 1 otherwise.
#
# Side-effects
#   Builds throwaway mutant copies under $TMPDIR and runs them there. No repository state changes, no provider
#   contact, no network.
#
# Dependencies
#   bash >= 4, git, python3.
#
# Cross-references
#   docs/scripts/selftest_mutations.md, docs/manuals/pr_delivery_engine_manual.md,
#   docs/guides/pr_delivery_task_guide.md, scripts/pr/selftest.sh,
#   1.1 (mutation-paired gates), 11.4.18, 11.4.289(C)(2).
#
# Classification: universal (11.4.17) -- no project literal.
#
# Last verified: 2026-12-04 (see docs/scripts/selftest_mutations.md for the recorded counts).

for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u
PR_SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
PR_ROOT="$(cd "$PR_SELF_DIR/../.." && pwd -P)"
QUIET=0
while [ $# -gt 0 ]; do
  case "$1" in
    --quiet|-q) QUIET=1; shift ;;
    -h|--help) sed -n '2,33p' "$0"; exit 0 ;;
    *) echo "selftest_mutations: unknown argument: $1" >&2; exit 2 ;;
  esac
done
T="$PR_ROOT/tests/pr/test_pr_mutations.sh"
[ -f "$T" ] || { echo "selftest_mutations: missing $T" >&2; exit 2; }
if [ "$QUIET" -eq 1 ]; then
  out="$(bash "$T" 2>&1)"; rc=$?
else
  bash "$T" 2>&1 | sed -e 's/^/  /'
  out="$(bash "$T" 2>&1)"; rc=$?
fi
printf '%s\n' "$out" | tail -1
if [ "$rc" -ne 0 ]; then
  printf 'RESULT: FAIL (a mutant survived; the assertion it targets is not load-bearing)\n'
  exit 1
fi
printf 'RESULT: PASS (every mutant was killed)\n'
exit 0
