# Multitrack lane evidence of 2026-12-06 (tracked copy)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09 |
| Status | active |
| Item | CON-584 (round 3, finding R2-1) |

## What this directory is

These six files are the closure evidence of CON-078, CON-104 and CON-128.
On 2026-12-06 they were written to `qa-results/multitrack/lane_2026-12-06/`
in one host checkout. `qa-results/` is ignored by `.gitignore`, so the files
existed on one host only, and the closure rows in `docs/workable_items.db`
pointed at them by absolute host path.

## Why they are here

CON-584 round 2 masked the account name in those absolute paths with a raw
SQL `UPDATE` of the append-only `item_history.evidence_path` column. The
masked paths resolve nowhere, so `workable-items validate` reported three
violations. Round 3 copied the files into the tracked tree and pointed the
three closure rows here with the engine's `correct-history-evidence`
command. That command keeps the old value in an `Updated` audit row.

## What was changed in the copies

- The three `.out` files are byte-identical to the host originals.
- The three `.sh` files differ only in one line each: the `C=` variable
  held an absolute home path. The account name in it was replaced with
  `USER` by `scripts/security/local_user_path_scan.py mask-files`.
- No hash of the unmasked originals is recorded here, because such a hash
  would let anyone test guesses of the account name against it.

## Where the old values are

The pre-mask database is git blob `247e567b:docs/workable_items.db`.
