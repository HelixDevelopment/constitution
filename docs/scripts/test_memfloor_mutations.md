# test_memfloor_mutations — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T11:52:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Why two mutant families are kept](#why-two-mutant-families-are-kept)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/test_memfloor_mutations.sh` (85 lines).
Tests under test: [`test_unit_safe`](test_unit_safe.md), via
[`test_memfloor_mutate`](test_memfloor_mutate.md).

## Overview

The paired §1.1 mutation proof for the consumer-data `MemAvailable` floor knob. It opens with the same
rule as its siblings: "a test that cannot fail is decoration."

## Prerequisites

- `bash`, `python3`; the launcher and the unit suite.

## Usage

```sh
bash scripts/codegraph/tests/test_memfloor_mutations.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every mutant killed (both the author's `MF1-MF8` and the reviewer's `R01-R15`) |
| non-zero | a survivor, or a harness refusal |

## Why two mutant families are kept

`MF*` are the author's mutants; `R01-R15` come from an independent reviewer. The recorded lesson
(§11.4.194(6)(d)) is that an author's self-authored mutations are necessary but not sufficient: an
author mutates what they thought of, and the reviewer's first few different mutations are exactly the
ones that found holes. Keeping both in one table makes the coverage claim measurable instead of
rhetorical.

## Edge cases

- **Coordinated multi-edit mutants** must be applied as a group. Half of a group is not a mutant; it is
  a different edit whose survival means nothing.
- The floor interacts with the §12.6 60 %-of-total-RAM ceiling; a mutant that only moves the ceiling
  belongs to a different case range and would be killed by an unrelated assertion.
- A host-dependent result must be pinned by a fixture: a case whose expectation depends on the real
  host's free memory is not deterministic (§11.4.50).
- Copies only.

## Internal behaviour

For each mutant (single or group): copy the launcher, apply, run the named cases (U47-U63, U66-U70, U88), require
FAIL, record → summary with the surviving ids.

## Related scripts

- [`test_memfloor_mutate`](test_memfloor_mutate.md) — the table with its two families.
- [`test_unit_safe`](test_unit_safe.md) — the oracle.
- [`test_bulk_classify_mutations`](test_bulk_classify_mutations.md) — the sibling proof.

## Last verified date

2026-12-05 — the whole file (85 lines) read at this revision. Not executed.
