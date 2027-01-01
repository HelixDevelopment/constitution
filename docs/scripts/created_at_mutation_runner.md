# created_at_mutation_runner.py — paired-mutation runner for CON-339 (`items.created_at` preservation)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:30:00Z |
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

Proves that **every** lifecycle command preserves `items.created_at`, and that `restore-created-at`
does what it says, by mutating the engine at the source layer and requiring the focused tests to
notice. Each mutant is an exact, unique source replacement applied to a private copy of the tree, then:

```text
go test -count=1 -run '^(TestCON339_|TestRestoreCreatedAt)' ./cmd/workable-items/
```

`KILLED` means that run failed **and** the package still compiled. A mutant that does not compile is
reported `BUILD-BROKEN` and is never counted as killed — a build failure is not evidence that the
test caught the defect.

## Prerequisites

`go` on `PATH`, and `states_mutation_runner.py` **sitting next to this runner**: the mirror builder
and the mutation replacer are loaded from that file rather than duplicated here, and a missing sibling
aborts immediately with that reason.

## Usage examples

```bash
python3 -I scripts/workable-items/mutation/created_at_mutation_runner.py
python3 -I scripts/workable-items/mutation/created_at_mutation_runner.py --list
python3 -I scripts/workable-items/mutation/created_at_mutation_runner.py --only CON339-1,CON339-2
python3 -I scripts/workable-items/mutation/created_at_mutation_runner.py --keep
```

Exit `0` only when the control passes, every mutant is killed, and every declared-equivalent mutant
still survives.

## Edge cases

Currently `EQUIVALENT` is empty: `md-to-db-sync-passes-nil` was declared equivalent until the round-3 test `TestCON339_SyncMDToDBKeepsCreatedAtOfRowDeletedInSnapshotWindow` started killing it, so it is a normal killed mutant (27 of 27).

**Declared-equivalent mutants are kept, not deleted.** A mutation can stop being observable when the
engine's own design supersedes it. Those are declared in `EQUIVALENT` **with the measured reason**,
still applied and still run: one that survives is reported `EQUIVALENT` and does not fail the run,
while one the suite now kills is reported `STALE-EQUIVALENCE` and **does** fail it — the declaration
has drifted and must be re-examined. Deleting such a mutant would hide the fact; declaring it keeps
the evidence visible.

**Three distinct failure classes are kept apart:** `STALE` (anchor absent or not unique — a runner
failure), `BUILD-BROKEN` (did not compile — a runner failure), `SURVIVED` (compiled and the tests
passed — a real hole in the coverage). Collapsing them into one red would make the diagnosis guesswork.

**The control comes first.** A mutant set is only meaningful against a mirror that passes unmutated;
if the control fails, nothing else is interpretable.

## Internal behaviour

`main()` parses `--only` / `--list` / `--keep`, loads the mirror and replacement helpers from
`states_mutation_runner.py` via `importlib`, builds the mirror, runs the control selection, then
iterates the mutant table: apply → `go test` → classify → restore the copy. One line per mutant goes
to stdout as the evidence record. Evidence class: **gate-logic / unit** — the real engine tests on
real SQLite files, not a simulation of them.

## Related scripts

`states_mutation_runner.py` (the sibling whose mirror/replacement helpers this file imports) ·
`created_at_r2_mutation_runner.py` (the round-2 runner, which works on a disposable git worktree
instead of a symlink mirror) · the engine tests under
`scripts/workable-items/cmd/workable-items/`.

## Last verified

2026-11-13.
