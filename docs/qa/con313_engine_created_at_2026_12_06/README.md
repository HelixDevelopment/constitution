# CON-313 — workable-items engine keeps `items.created_at` (closure evidence, 2026-12-06)

| Field | Value |
| --- | --- |
| Item | CON-313 (`Bug`, `Fixed (→ Fixed.md)`) |
| Verification head | `549451ce962ef8ceb549de2330d68f487d58cc96` (2026-12-06T10:15Z) |
| Verdict | ALREADY FIXED in source — re-verified LIVE on this head and by a paired mutation |
| Evidence class | host-only / gate-logic and unit (§11.4.289) — the real command functions against a real SQLite database |

## The defect (stored root cause)

`close` (DELETE from Issues, INSERT into Fixed) and `sync md-to-db` (replaceDocument deletes a
document and re-inserts it) re-created an `items` row without naming `created_at`, so the column
DEFAULT `datetime('now')` stamped the write time over the item's creation time.

## What this pack proves

1. `live_close_created_at_preserved.txt` — LIVE: on a scratch copy of `docs/workable_items.db`,
   `close CON-249 --status completed` moved the item Issues→Fixed and left `created_at` at
   `2026-11-06 09:38:10`, not the command time (`2026-12-06 10:15:27`).
2. `live_sync_md_to_db_created_at.txt` — LIVE: `sync md-to-db` over the real `docs/Issues.md` +
   `docs/Fixed.md` re-inserted 616 items and changed no `created_at`. The single diff
   (`CON-652`) is a row another agent added to the database at 10:04:44 that the Markdown did
   not yet carry; md-to-db dropping such a row is the separate md→db data-loss class (CON-391),
   NOT the `created_at` defect.
3. `go_test_created_at_targeted.txt` — `go test -count=1 -run 'CON339|CreatedAt|createdAt|RestoreCreatedAt' ./cmd/workable-items/`
   → `ok` (446.9 s), on the current source.
4. `paired_mutation_red.txt` — the §1.1 mutation: in a scratch copy of the tree, drop `created_at`
   (column and value) from `closeCmd`'s `INSERT INTO items`. Two independent guards FAIL with
   the item's stored signature:
   - `TestCON339_CreatedAtPreservedByEveryMutatingCommand` (class-wide, runs every mutating
     command): `close-fixed: WIT-001|Fixed|section created_at "2026-12-06 10:14:14", want
     "2020-01-01 01:01:01" (CON-339: the command rewrote created_at)`;
   - `TestCON339_ItemsWriteSitesCarryCreatedAt` (source scan): `crud.go: closeCmd: INSERT INTO
     items without created_at re-stamps the column default (CON-339)`.

## Repair tool

`restore-created-at` (in the same vehicle) restores a value already rewritten by the pre-fix
engine from a committed evidence database (sha256-checked, audit history row, refuses a value
later than the item's first history event). The CON-243 row was restored at `464cd498`; the
CON-308 row was deliberately not applied and is tracked as CON-387.

## Limits (§11.4.6)

- No live-target device evidence: the engine runs on the host, so the surface is `host-only`.
- The class-wide command-enumeration test fails when a new subcommand is added without a case;
  that is by design, not a flake.
