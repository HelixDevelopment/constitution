# cm_tracker_sync_idempotent

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T21:02:18Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Why](#why)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related](#related)
- [Last verified](#last-verified)

**Script:** `scripts/gates/cm_tracker_sync_idempotent.sh`  
**Gate:** `CM-TRACKER-SYNC-IDEMPOTENT`  

## Overview
Regenerating the trackers from the single-source-of-truth database TWICE must produce
byte-identical output. The gate is behavioural: it runs the declared renderer twice into
two throwaway directories and compares the bytes.

## Why
§11.4.106 D5 / §11.4.148: if two renders of the same database differ, the renderer
carries nondeterminism (a clock, a map iteration order, a random id) and "the database
is the source of truth" stops being true in practice — a re-render reports spurious
change and the docs-sync chain cannot tell a real edit from renderer noise.

## Prerequisites
The project's renderer (default `scripts/workable-items/workable-items`) and its
database (default `docs/workable_items.db`), both executable/readable.

## Usage
```bash
bash scripts/gates/cm_tracker_sync_idempotent.sh
# PASS on this tree: issues.md 1,021,434 bytes and fixed.md 229,973 bytes identical
```

## Edge cases
- Renderer or DB absent, or DB zero-byte → exit 2 BLIND (an honest "cannot check", never
  a PASS; a zero-byte DB would otherwise yield two identical EMPTY renders, the
  §11.4.201(6) false null).
- A render that produces no bytes FAILs — emptiness is not determinism.
- A renderer that exits non-zero FAILs.
- `WI_BIN` / `WI_DB` are honoured only under `HELIX_TEST_MODE=1` and only for a path
  OUTSIDE the project root, so the gate cannot be pointed at a stub renderer to pass.

## Internal behaviour
Resolves renderer + DB, runs `sync db-to-md` twice into `mktemp -d` subdirs, compares
with `cmp`, prints a diff head on mismatch, and always removes its temp root via a trap.

## Related
`sync_all_upstreams.sh` (§11.4.299); §11.4.93, §11.4.106; `docs_chain` submodule;
`cm_tracker_sync_idempotent_mutation_test.sh`.

## Last verified
2026-12-06 — PASS on this tree, mutation test 6/6.
