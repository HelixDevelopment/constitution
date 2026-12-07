# cm_item_operator_blocked_details_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T00:00:00Z |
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
The paired §1.1 mutation test for `cm_item_operator_blocked_details.sh` (`CM-ITEM-OPERATOR-BLOCKED-DETAILS`, §11.4.21).
Every case builds a whole scratch project root carrying its own `docs/Issues.md` and runs the gate against it with
`--root`: the mutation moves the DOCUMENT the assertion is about, never a ledger, registry or baseline the gate reads
(the D43 failure shape).

| Case | Mutation | Expectation |
| --- | --- | --- |
| `G1` | two compliant blocks | exit 0 |
| `G2` | a block with no details line | exit 1, naming the item |
| `G3` | a details line missing `WHO:` | exit 1 |
| `G4` | `WHY:` present with no content | exit 1 |
| `G5` | `G2`'s tree under `--warn-only` | exit 0 + `WARN` |
| `G6` | zero `Operator-blocked` items | exit 0, states `0 subjects checked` |
| `G7` | no tracker in the root | exit 3 (SKIP) |
| `L1` | the REAL tree | exit 0 |
| `M1` | gate with the `NO-DETAILS` branch deleted | gate's own C0 needle trips (exit 2 BLIND) |
| `M2` | gate with the empty-content check deleted | a blank `WHY` passes, so `G4` detects it |

## Prerequisites
- `bash`, `mktemp`, `sed`, and the gate plus `lib/issues_item_blocks.py` copied into each scratch root.

## Usage examples
```bash
scripts/gates/cm_item_operator_blocked_details_mutation_test.sh
scripts/gates/cm_item_operator_blocked_details_mutation_test.sh --quiet
```

## Edge cases
- The real trackers are never written: each case owns a `mktemp -d` copy.
- A missing extractor aborts the run with a message rather than silently passing.
- The `M` cases assert the gate's own control needle catches a broken instrument, which is why a neutered gate exits
  2 rather than 0.

## Internal behaviour
Prints one line per case, then `SUMMARY PASS|FAIL pass=N fail=M`; exits 1 if any case misbehaved.

## Related scripts
- `cm_item_operator_blocked_details.sh` — the gate under test.
- `docs/scripts/cm_item_operator_blocked_details.md` — the gate's own guide.

## Last verified
2026-12-07 — `SUMMARY PASS pass=11 fail=0`.
