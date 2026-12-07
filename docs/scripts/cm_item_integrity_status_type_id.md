# cm_item_integrity_status_type_id.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T20:56:39Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview
Implements **CM-ITEM-INTEGRITY-STATUS-TYPE-ID** (§11.4.15, §11.4.16, §11.4.33, §11.4.54):
every row of the workable-items store carries a well-formed unique id, a Type from the closed
set `{Bug, Feature, Task}`, a Status from the §11.4.15/.33/.90 closed set, and a type-aware
closure word (`Bug → Fixed (→ Fixed.md)`, `Feature → Implemented (→ Fixed.md)`,
`Task → Completed (→ Fixed.md)`).

## Prerequisites
`bash`, `sqlite3`, a workable-items store (default `docs/workable_items.db`).

## Usage examples
```bash
scripts/gates/cm_item_integrity_status_type_id.sh
scripts/gates/cm_item_integrity_status_type_id.sh --db /tmp/store.db
```
Exit codes: `0` PASS, `1` FAIL, `2` BLIND (no `sqlite3`, or the store does not open),
`3` SKIP (no store, or an empty `items` table).

## Edge cases
- `atm_id` is the store's PRIMARY KEY, so a duplicate is structurally unrepresentable in the live
  store; the DUPLICATE-ID rule is exercised against a synthetic store without a PK.
- An absent store is `SKIP`, never `PASS` — a consumer with no tracker has nothing to violate.
- The id key is per-project DATA (§11.4.54 extension): the `<KEY>-<number>` shape is asserted,
  not the literal `ATM`.
- Type-aware closure applies only to the three terminal closure words; `Obsolete (→ Fixed.md)`
  is type-agnostic.

## Internal behaviour
Five independent `sqlite3` queries (malformed ids, duplicate ids, invalid Type, invalid Status,
closure-word/Type mismatch); each offending id is printed, then a `VERDICT:` line.

## Related scripts
`scripts/gates/cm_item_integrity_status_type_id_mutation_test.sh` (paired §1.1 test),
`scripts/gates/cm_closure_vocab_type_aware.sh`, `scripts/workable-items/` engine.

## Last verified date
2026-12-06 — gate PASS over 637 items; mutation test 8 passed / 0 failed.
