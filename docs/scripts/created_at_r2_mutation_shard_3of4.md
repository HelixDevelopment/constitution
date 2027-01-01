# created_at_r2_mutation_shard_3of4.sh — shard 3 of 4 of the CON-339 round-2 mutation run

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-22 |
| Last modified | 2026-12-22T18:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

A one-line wrapper that runs shard 3 of 4 of `created_at_r2_mutation_runner.py`: the mutants whose
position in the runner's list is congruent to 3 modulo 4 (33 or 34 of the 135). It exists because
`config/full_suite_manifest.tsv` has no column for arguments, so one manifest row can only run one
command, and the recent-work validator (section 11.4.46) gives a `heavy` row 3600 s. The un-sharded
runner (135 mutants) did not fit that budget on a loaded host and ended `TIMEOUT` (rc 124) in the
validator artefact for HEAD 2c9c09f5; each shard fits it with a wide margin (CON-313).

## Prerequisites

`git`, `go` and `python3`, and a committed HEAD of the repository the wrapper sits in (the runner adds a
temporary git worktree of HEAD, so uncommitted changes are not covered).

## Usage examples

```bash
bash scripts/workable-items/mutation/created_at_r2_mutation_shard_3of4.sh
bash scripts/workable-items/mutation/created_at_r2_mutation_shard_3of4.sh --mode full
```

Extra arguments go to the runner after `--shard 3/4`.

## Edge cases

**Exit codes are the runner's.** 0 = no unexplained survivor, no `STALE` and no `BUILD-BROKEN` mutant;
1 = one of those; 3 = a `BLIND` control; 4 = a failed restore; 64 = a malformed `--shard`.

**All four shards are needed.** One shard proves one quarter of the mutants. The partition (disjoint, union
equal to all 135) is checked by `tests/workable_items/test_created_at_r2_shards_partition.sh`.

**Excused survivors (EQUIVALENT, per the runner's table; verify with `--list --shard 3/4`):** `RR09-no-roundtrip-format-check`, `RR13-sha-of-other-file`, `MS11-git-show-failure-ignored` and `MV12-earliest-row-not-after`. Every other mutant of this shard must be KILLED. `RM04-sync-snapshot-after-issues` and `VE02-fixed-transaction-nil-prior` are not excused: they are killed by
`TestCON339_SyncMDToDBKeepsCreatedAtOfRowDeletedInSnapshotWindow` (a concurrent write between sync's snapshot
and the rebuild transaction). An empty selection (`--only`/`--shard` matching no mutant, or a shard number outside the list) exits 3 (BLIND), never 0. `--dry-run` lists the shard's mutants without
running anything. The label `CON-339` in the file header is the older number of this work; see the runner guide.

## Internal behaviour

The script resolves its own directory and `exec`s `python3 created_at_r2_mutation_runner.py --shard 3/4`
with the caller's arguments. It holds no state and starts no process of its own.

## Related scripts

`created_at_r2_mutation_runner.py` (the runner, guide `created_at_r2_mutation_runner.md`) and the other
three shard wrappers `created_at_r2_mutation_shard_<j>of4.sh`.

## Last verified

2026-12-22 (shard timing measured at 235 s for 23 mutants at load 5; see the CON-313 pull request).
