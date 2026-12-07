# cm_workable_items_db_present.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T18:30:30Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [Why test files are excluded from the extraction](#why-test-files-are-excluded-from-the-extraction)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)

## Overview
The `CM-WORKABLE-ITEMS-DB-PRESENT` gate for **§11.4.93**, which names it as *"DB regen mechanism per
§11.4.77 + DB schema-version current"*. "Present" therefore means more than "a file exists": the file
must be a readable database in the shape the shipped engine expects, at the CURRENT schema version. A
database frozen two migrations behind is present-but-stale — it looks like the source of truth while
the engine would have to migrate it before anything could trust it.

| Id | Class | Asserts |
| --- | --- | --- |
| `C0` | instrument | control needle: both migration shapes are visible to the extractor on a synthetic sample, AND a `*_test.go` carrier is NOT read as a migration |
| `C1` | structural | the database file exists and is readable |
| `C2` | structural | the §11.4.77 regeneration mechanism is present (`scripts/workable-items/schema.sql`) |
| `C3` | structural | the engine's own `.go` migration sources declare a current version |
| `C4` | structural | the database opens and passes `PRAGMA integrity_check` |
| `C5` | structural | `meta.schema_version` is present and a positive integer |
| `C6` | structural | that value EQUALS the engine's declared version (lower = stale database, higher = a database written by an engine this checkout does not have) |

### Why test files are excluded from the extraction
The engine's own tests deliberately seed values such as `schema_version='10'` to catch a lexicographic
comparison regression. Those literals are TEST FIXTURES, not migrations (§11.4.201(7)(a) — carrier vs
thing). Measured while building this gate: including them raised the "current" version from 8 (`db.go`)
to 10 and reported the real, current database as stale — a §11.4.201(1) false-positive refusal. The
control needle therefore contains a `needle_test.go` declaring 99, and the gate goes BLIND if that 99 is
ever seen.

## Prerequisites
- `bash`, `sqlite3`, `grep`, `awk`, `mktemp`.
- A project root holding `docs/workable_items.db` and the engine tree under `scripts/workable-items`.

## Usage examples
```bash
# the pre-build check
bash scripts/gates/cm_workable_items_db_present.sh

# another root, another engine tree
bash scripts/gates/cm_workable_items_db_present.sh --root /path/to/project --engine vendor/workable-items

# quiet
bash scripts/gates/cm_workable_items_db_present.sh --quiet
```

## Edge cases
- **No database** → `C1` FAILs (exit 1). Unlike the tracked-ness gate, an absent SSoT is a §11.4.93
  violation for a project that maintains the tracker, so it is a FAIL here, not a SKIP.
- **Not a SQLite file** → `C4` FAILs with the sqlite3 error's first line; the run stops before `C6`.
- **Engine sources absent** → `C3` exits 2 (BLIND): the current version is undeterminable, which is
  never a pass.
- **Database ahead of the checkout** → `C6` FAILs and says so explicitly; it does not offer to "fix"
  anything (a gate must never migrate the artifact it judges — §11.4.84).
- **`-wal` sidecar holding un-checkpointed frames** → the read-only open does not replay them, so a
  version visible only there is not seen. Documented limit, not a silent one: the sidecar is gitignored
  (§11.4.95) and a checkpoint makes the value visible.
- **`sqlite3` unavailable** → exit 2 (BLIND), never a PASS.

## Internal behaviour
1. Builds the needle sample (`needle.go` with both migration shapes, `needle_test.go` with 99) and runs
   the real extractor over it; a miss on 5/7 or a hit on 99 → exit 2.
2. Extracts the declared versions from `<engine>/**/*.go` excluding `*_test.go`; the maximum is the
   engine's current version.
3. Opens the database through a read-only URI (`file:<path>?mode=ro`) so the gate can never migrate,
   checkpoint or otherwise write the tracked artifact; reads `PRAGMA integrity_check` and
   `meta.schema_version`; compares.
4. `FAILN` drives the exit code. Everything outside the scratch directory is read-only.

## Related scripts
- `scripts/gates/cm_workable_items_db_present_mutation_test.sh` — the paired §1.1 meta-test (8 golden
  cases on fixtures built from real `sqlite3` databases, 5 mutants, all caught).
- `scripts/gates/cm_workable_items_db_tracked.sh` — the sibling §11.4.95 gate.
- `scripts/workable-items/schema.sql` + `scripts/workable-items/cmd/workable-items/*.go` — the DDL and
  migrations this gate reads.

**Last verified:** 2026-12-06 — gate exit 0 on this repository; mutation test `SUMMARY pass=14 fail=0`,
`MUTATION PAIR VALID`.
