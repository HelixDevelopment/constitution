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
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd) || exit 3
root=$(cd -- "$here/../../.." && pwd) || exit 3
exec python3 "$root/scripts/workable-items/mutation/created_at_r2_mutation_runner.py" --shard 1/4 "$@"
