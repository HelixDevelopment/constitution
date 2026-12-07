# cm_idempotency_db_level_unique_guard.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Honest boundary](#honest-boundary)
- [Related](#related)
- [Last verified](#last-verified)


## Overview

`CM-IDEMPOTENCY-DB-LEVEL-UNIQUE-GUARD` — §11.4.253. §11.4.253 requires the dedup of a retryable write at the lowest durable layer — a DATABASE uniqueness constraint, never only an application-layer check-then-insert. This gate reads the shipped DDL and drives a duplicate through the database itself on a private copy.

## Prerequisites

`bash` 4+, `sqlite3`, `python3` (DDL parsing).

## Usage examples

```bash
bash scripts/gates/cm_idempotency_db_level_unique_guard.sh [--root DIR] [--ddl FILE] [--db FILE] [--quiet]
```

Exit codes: `0` PASS · `1` FAIL · `2` BLIND · `3` SKIP · `64` usage.

## Edge cases

- No DDL ⇒ exit 3 SKIP; DDL present with no database ⇒ exit 3 SKIP (constraint liveness unprovable), never a PASS.
- Line comments are stripped before parsing, so a commented-out constraint cannot satisfy the table check (a measured mutation).
- The needle builds a constrained and an unconstrained table and requires the probe to distinguish them; a probe that cannot is exit 2 BLIND.

## Internal behaviour

Every CREATE TABLE must carry PRIMARY KEY or UNIQUE; then a duplicate of the store's natural key is inserted into a private COPY and MUST be refused by SQLite.

## Honest boundary

proves the shipped schema enforces key uniqueness at the database layer and that the constraint is live; it does not prove every retryable path routes through such a key (that needs the §11.4.85 chaos replay) and does not inspect an external provider's idempotency support.

## Related

cm_idempotency_db_level_unique_guard_mutation_test.sh, CM-BUILD-ON-PROMOTE-DIGEST, scripts/workable-items/schema.sql

## Last verified

2026-12-06T00:00:00Z — the gate and its paired mutation test both run green on this tree.
