# test_memlimit_mutations — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T12:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/test_memlimit_mutations.sh` (87 lines).
Tests under test: [`test_unit_safe`](test_unit_safe.md), via
[`test_memlimit_mutate`](test_memlimit_mutate.md).

## Overview

The paired §1.1 mutation proof for the computed writer memory limits (unit cases U71-U87, U89-U90). A mutant
that leaves its named cases GREEN means those cases cannot detect that defect.

## Prerequisites

- `bash`, `python3`, `node` (the heap-probe cases), the launcher and the unit suite.

## Usage

```sh
bash scripts/codegraph/tests/test_memlimit_mutations.sh
ONLY=A1,M05 bash scripts/codegraph/tests/test_memlimit_mutations.sh   # a subset; ONLY=GOLD for the baseline
```

The mutant table is listed once into a file and its exit status is checked, so a failing or empty
lister fails the run instead of producing a vacuous zero-case PASS.

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | GOLD baseline GREEN, every mutant killed, the negative control GREEN |
| non-zero | a survivor, a RED baseline, a RED negative control, or a harness refusal |

## Edge cases

- The GOLD baseline runs from a relocated copy of the tooling (the reviewer's A8): a test that only
  passes from the original path would show up here.
- A mutant whose anchor does not apply is a refusal, never a kill.
- Copies only; no codegraph write command touches a live database.

## Internal behaviour

GOLD run of U71-U87 and U89-U90 → for each mutant: copy the tooling, apply, run its named cases, require FAIL →
NC run requires PASS → summary with the surviving ids.

## Related scripts

- [`test_memlimit_mutate`](test_memlimit_mutate.md) — the mutant table.
- [`test_memfloor_mutations`](test_memfloor_mutations.md) — the sibling proof for the floor knob.
- [`test_unit_safe`](test_unit_safe.md) — the oracle.

## Last verified date

2026-12-09 — the whole file read at this revision.
