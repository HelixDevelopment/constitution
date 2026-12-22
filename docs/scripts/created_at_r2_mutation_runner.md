# created_at_r2_mutation_runner.py — round-2 worktree mutation runner for CON-339

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-05 |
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

The round-2 mutation runner for the engine `created_at` vehicle (`CON-339`, `restore-created-at`,
`apply_restore_plan.sh`). Where the round-1 runner works on a symlink mirror, this one runs on a
**disposable git worktree of the committed HEAD**, mutates files **in place inside that worktree**,
runs the tests, and then restores each file byte-exactly with a sha256 re-check.

It covers two mutant families: `go` mutants (run against `./cmd/workable-items/` — targeted
`-run '^(TestCON339|TestRestoreCreatedAt)'` or the whole package under `--mode full`) and `sh` mutants
(`docs/qa/engine_created_at_2026_11_13/round2/test_apply_restore_plan.sh`, run with `APPLY_TEST_ENGINE`
pointing at an engine built **once** from the unmutated worktree, so the shell mutants test the script
rather than a stale binary).

## Prerequisites

`git` and `go` (or `--go` naming a specific binary). The round-2 QA evidence directory must exist for
the `sh` mutants. A clean-enough repository to add a worktree from.

## Usage examples

```bash
python3 -I scripts/workable-items/mutation/created_at_r2_mutation_runner.py
python3 -I scripts/workable-items/mutation/created_at_r2_mutation_runner.py --mode full
python3 -I scripts/workable-items/mutation/created_at_r2_mutation_runner.py --shard 2/4
python3 -I scripts/workable-items/mutation/created_at_r2_mutation_runner.py --only 5,6 --list
```

## Edge cases

**Without `--worktree` the runner makes its own.** It adds a detached worktree of the committed `HEAD`
in a private temporary directory, runs there, and removes it with `git worktree remove`. The consequence
is stated plainly: **uncommitted changes are not covered**, so a fresh fix must be committed before this
runner can say anything about it.

**A failed restore aborts the run with exit 4.** The restore is verified by sha256 rather than assumed,
and the worktree's `git status` is asserted clean at the end — an in-place mutation runner that leaves
the tree modified would corrupt every subsequent run.

**`CENSUS-ONLY` is a distinct outcome.** A mutant that is failed only by a test reading the source text
(as listed in `CENSUS_TESTS`) is counted like `SURVIVED` for grading purposes, because a test that
matches source text has not demonstrated behaviour.

**Reviewer mutants are copied verbatim.** `REVIEWER_MUTANTS` comes from the round-1 review's
`rev_mutants.py` and `REVIEWER_R2_MUTANTS` from the round-2 review's `probes/rev2_mutants.py`; only the
`MT*`/`MU*` mutants are the author's own. Keeping the provenance in the table is what stops the set from
drifting into "mutants the author already knew would be caught".

## Internal behaviour

`main()` resolves `--worktree` / `--go` / `--mode` / `--only` / `--shard` / `--list` / `--dry-run`, prepares the
worktree, builds the unmutated engine once for the shell mutants, runs the go control and the shell
control (either failing exits 3, `BLIND`; so does a selection that matches no mutant: `--only`/`--shard` leaving nothing, also with `--list` and `--dry-run`), then iterates the mutant table: in-place apply → run →
classify (`KILLED` / `SURVIVED` / `STALE` / `BUILD-BROKEN` / `CENSUS-ONLY`) → byte-exact restore. The
git-environment prelude clears the caller's `GIT_*` variables before any git call, so a calling
repository cannot redirect the worktree operation.

## Sharding (CON-313)

The full-suite manifest runs the runner only through four wrappers,
`created_at_r2_mutation_shard_<i>of4.sh`, each `--shard i/4` (33 or 34 of the 135 mutants). The un-sharded run
did not fit the recent-work validator's 3600 s heavy budget on a loaded host. `--shard i/n` takes `i` and `n`
as plain ASCII digits in one separate argument (`--shard 1/4`); `--shard ""`, `--shard=1/4`, a bare `--shard`,
`+1/4`, `1/ 4` and `4/4` all fail with the usage exit 64 and no traceback. One function, `select_mutants`,
decides which mutants a shard holds for `--list`, `--dry-run` and the real run. `--list --shard i/n` prints
only that shard; `--dry-run` walks the real run loop, prints `DRY <name>` per mutant and stops before any
control or mutation (no worktree, no `go`); `tests/workable_items/test_created_at_r2_shards_partition.sh`
runs every wrapper that way.

`RM04-sync-snapshot-after-issues` and `VE02-fixed-transaction-nil-prior` are NOT equivalent mutants. They
were once recorded as equivalent on the argument that the outer snapshot adds nothing to the one the rebuild
transaction takes itself; that holds only when no other process writes between the two reads. The Go test
`TestCON339_SyncMDToDBKeepsCreatedAtOfRowDeletedInSnapshotWindow` drives `sync md-to-db` with a concurrent
delete in that window (the test seam `afterSnapshotHook` in `sync.go`, nil in production) and kills both.
VE02's anchor was updated to the current `replaceDocumentsAtomic` call, with a replacement that keeps `snap`
used so that it compiles.

The label `CON-339` in the file headers of the runner and the wrappers is the older number of this work;
at this tree `CON-339` is another item and the created_at work is `CON-313`, which is already in
`docs/Fixed.md`. Whether the sharding is a reopen of `CON-313` or an item of its own is an owner decision,
recorded as `CON-PENDING-R2RUNNER-ITEM`; no id is minted here.

The recent-work validator maps the runner through one item and runs at most `--max-tests` tests per item; it
now selects all four sibling shards together and counts them as one test (`docs/scripts/recent_work_validate.md`).

## Related scripts

`created_at_mutation_runner.py` (the round-1, symlink-mirror runner) · `states_mutation_runner.py` (the
shared mirror/replacement helpers the round-1 runner loads) ·
`docs/qa/engine_created_at_2026_11_13/round2/test_apply_restore_plan.sh` (the shell suite this runner
mutates against).

## Last verified

2026-12-22 (sharding added); 2026-11-13 (round 3 mutant set added).
