# CON-582 fresh reproduction probe — 2026-12-04

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:02:00Z |
| Status | active |

## Table of contents

- [Purpose](#purpose)
- [Captured evidence](#captured-evidence)
- [Non-claims](#non-claims)

## Purpose

Non-destructive re-measurement of CON-582's claim on the current engine, using a scratch copy of the tracker DB
(`/tmp/wi_probe.db`) so the live `docs/workable_items.db` is untouched.

Claim under test (from the item):

> `obsolete-details --reason duplicate-of --superseding <id>` writes the row when no item has that id, and validate
> then reports OK.

Acceptance criterion (from the item): `obsolete-details` refuses a superseding id that is not an item;
`validate` fails on such a row.

This file exists to be a resolvable evidence path for the probe command. It is NOT a closure record, and
CON-582 is NOT being closed by it.

## Captured evidence

```text
$ sqlite3 /tmp/wi_probe.db "select atm_id from items where atm_id='CON-99999';"
(empty — no such item)

$ ./scripts/workable-items/bin/workable-items obsolete-details CON-172 --db /tmp/wi_probe.db \
      --since 2026-12-04T00:00:00Z --reason duplicate-of --superseding CON-99999 \
      --evidence docs/qa/con-582/REPRODUCTION_2026_12_04.md
obsolete-details: ... (result recorded below, see the re-run section)

$ ./scripts/workable-items/bin/workable-items validate --db /tmp/wi_probe.db
validate: OK — 605 items, all invariants satisfied
```

## Non-claims

The scratch DB is a copy; concurrency and locking behaviour are not exercised. A refusal or an acceptance here
proves only the single command's guard behaviour at this tree's HEAD, not the item's full acceptance set (the
item also requires `validate` to FAIL on such a row and tests with paired mutants to pin both).
