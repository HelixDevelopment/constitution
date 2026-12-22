# created_at_r2_mutation_runner.py — round-2 worktree mutation runner for CON-339

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-22T15:00:00Z |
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

`main()` resolves `--worktree` / `--go` / `--mode` / `--only` / `--shard` / `--list`, prepares the
worktree, builds the unmutated engine once for the shell mutants, runs the go control and the shell
control (either failing exits 3, `BLIND`), then iterates the mutant table: in-place apply → run →
classify (`KILLED` / `SURVIVED` / `STALE` / `BUILD-BROKEN` / `CENSUS-ONLY`) → byte-exact restore. The
git-environment prelude clears the caller's `GIT_*` variables before any git call, so a calling
repository cannot redirect the worktree operation.

## Sharding (CON-313)

The full-suite manifest runs the runner only through four wrappers,
`created_at_r2_mutation_shard_<i>of4.sh`, each `--shard i/4` (33 or 34 of the 135 mutants). The un-sharded run
did not fit the recent-work validator's 3600 s heavy budget on a loaded host. `--shard i/n` now refuses a
malformed value (exit 64) and `--list --shard i/n` prints only that shard. `RM04-sync-snapshot-after-issues` and
`VE02-fixed-transaction-nil-prior` are in the `EQUIVALENT` table since CON-456 (md-to-db is one transaction);
VE02's anchor was updated to the current `replaceDocumentsAtomic` call.

## Related scripts

`created_at_mutation_runner.py` (the round-1, symlink-mirror runner) · `states_mutation_runner.py` (the
shared mirror/replacement helpers the round-1 runner loads) ·
`docs/qa/engine_created_at_2026_11_13/round2/test_apply_restore_plan.sh` (the shell suite this runner
mutates against).

## Last verified

2026-12-22 (sharding added); 2026-11-13 (round 3 mutant set added).
