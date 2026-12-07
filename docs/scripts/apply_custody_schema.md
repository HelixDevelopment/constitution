# apply_custody_schema.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-06T18:03:11Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
  - [Exit codes](#exit-codes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Creates or upgrades the **§11.4.146(D3) status-custody store** — the sidecar
SQLite database carrying the `guard_registry` table, the `verdicts` table and the
`v_custody_verdict_pair` view that together encode links 2–5 of the custody chain,
plus the `evidence_closures` table that carries the `closure_kind` axis (the
`behaviour` / `evidence-only` distinction, and the only shape in which an item
that changed no executable surface can legitimately close). See
`docs/scripts/custody_schema.md` for that table's semantics and for why a `Bug`,
a `Feature` or any item holding a guard row can never use the `evidence-only`
path.

It is a separate script rather than an inline `sqlite3 < file` inside the sweep
because **creating schema is a mutation and the sweep is a read**
(§11.4.233(F) control-plane / data-plane separation). A gate that can write the
store it judges can make its own fixture true.

The applier is project-agnostic (§11.4.28(B)): it takes the database path as an
argument and carries no project literal. The consumer supplies the path as DATA
(§11.4.35) — `custody_sweep.py` reads the same value from `custody_db` in
`config/custody.conf`.

## Prerequisites

- `bash`, `sqlite3`.
- The sibling `custody_schema.sql` (or `--schema <path>`).

## Usage examples

```bash
# Create a fresh store
bash scripts/custody/apply_custody_schema.sh docs/custody.db
# -> SCHEMA: APPLIED docs/custody.db tables=4 version=2

# Re-run: every statement is IF NOT EXISTS, so this is a no-op
bash scripts/custody/apply_custody_schema.sh docs/custody.db

# An alternate schema file
bash scripts/custody/apply_custody_schema.sh /tmp/custody.db --schema ./my_schema.sql
```

## Edge cases

- **Target exists but is not a SQLite database** → `BLIND` (exit 2) and the file
  is left untouched. The applier never overwrites a non-database file.
- **Parent directory missing** → created. If it cannot be created, `BLIND`.
- **`sqlite3` unavailable** → `BLIND`, never a silent success.
- **Partial apply** → the read-back verification catches it: a store missing a
  table or the view is `FAIL` (exit 1) with the observed counts, not a PASS.
- **A newer store** → `IF NOT EXISTS` leaves existing objects alone; the recorded
  `custody_meta.schema_version` is read back, so an old store is detectable
  rather than silently missing a column.

## Internal behaviour

1. Validate the target (exists ⇒ must be a readable SQLite DB; absent ⇒ create).
2. Apply the schema file.
3. **Read the result back** — count the three promised tables and the one view,
   and read `schema_version` out of the store. A tool's own success message is
   not proof (§11.4.200); the read-back is.

### Exit codes

| Code | Verdict | Meaning |
| --- | --- | --- |
| 0 | `APPLIED` | Schema applied and verified by read-back |
| 1 | `FAIL` | Apply or read-back verification failed |
| 2 | `BLIND` | Environment error (no sqlite3, unreadable schema, unusable target) |

## Related scripts

- `scripts/custody/custody_schema.sql` — the schema this applies.
- `scripts/custody/custody_sweep.py` — the gate that reads the resulting store.
- `docs/scripts/custody_sweep.md`, `docs/scripts/custody_schema.md`.

## Last verified

2026-12-06 — a fresh store applies as `tables=4 version=2` (read-back verified),
exit 0; a second run is a verified no-op. A simulated v1 store — `evidence_closures`
dropped and `schema_version` set to `1` — upgrades in place to `tables=4 version=2`
on the next apply, so a stale store is detected and lifted rather than silently
accepted. The read-back compares the version, not merely its presence.
