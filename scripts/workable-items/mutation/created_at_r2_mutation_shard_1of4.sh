#!/usr/bin/env bash
# created_at_r2_mutation_shard_1of4.sh -- shard 1 of 4 of the CON-339 round-2 created_at mutation run.
#
# Purpose   Run one quarter (mutants whose position in the list is congruent to 1 modulo 4) of the 135
#           mutants of created_at_r2_mutation_runner.py, so that each manifest row fits the 3600 s budget the
#           recent-work validator gives a heavy test (CON-313). Together the four shards cover every mutant
#           exactly once (checked by tests/workable_items/test_created_at_r2_shards_partition.sh).
# Usage     bash scripts/workable-items/mutation/created_at_r2_mutation_shard_1of4.sh
#           (no arguments; extra arguments are passed to the runner, e.g. --mode full)
# Inputs    the committed HEAD of the repository this file sits in (the runner adds a temporary git worktree).
# Outputs   the runner's per-mutant lines and TALLY on stdout; exit 0 = no unexplained survivor and no STALE or
#           BUILD-BROKEN mutant, 1 = one of those, 3 = BLIND control, 4 = restore failed, 64 = usage.
# Side-effects  none in the live checkout; a temporary worktree and scratch directory, both removed at the end.
# Dependencies  git, go, python3 (the runner).
# See       docs/scripts/created_at_r2_mutation_shard_1of4.md, docs/scripts/created_at_r2_mutation_runner.md
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 3
python3 "$HERE/created_at_r2_mutation_runner.py" --shard 1/4 "$@"
exit $?
