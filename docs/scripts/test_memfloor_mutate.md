# test_memfloor_mutate — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T11:50:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The knob and why it has a floor](#the-knob-and-why-it-has-a-floor)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/test_memfloor_mutate.py` (97 lines).
Used by: [`test_memfloor_mutations`](test_memfloor_mutations.md).

## Overview

The mutant table for the **consumer-data `MemAvailable` floor** knob (`resolve_mem_floor` / preflight):
single-edit (or, where noted, coordinated multi-edit) mutants of `codegraph_safe.sh`, each of which
must turn the named unit cases **U47-U63, U66-U70 and U88** of [`test_unit_safe`](test_unit_safe.md) RED.

## The knob and why it has a floor

The heap budget is computed from the host's live `MemAvailable` (§12.11 — never hardcode). A host under
real memory pressure therefore yields a tiny or even nonsensical budget, and a launcher that honours it
either refuses everything or starts a build that the kernel will kill. The floor is the consumer-data
knob that keeps the computed budget sane, and it must be **enforced by refusal**, not clamped silently:
a silent clamp hides the pressure from the operator.

## Prerequisites

- `python3`; the launcher; the unit suite.

## Usage

```sh
python3 test_memfloor_mutate.py <id> <copy-dir>
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | mutation applied |
| `2` | unknown id, or the anchor is not exactly once |

## Edge cases

- Some mutants are **coordinated multi-edit** by design (the header says so): a single edit cannot
  produce the state being tested, e.g. a floor that is read but never compared. The harness must apply
  the whole group as one mutant, or the table's claim is false.
- The author's mutants are `MF1-MF8`; an independent reviewer's are `R01-R15`. Keeping both families is
  deliberate: an author's mutation set is necessary but not sufficient (§11.4.194(6)(d)).
- A mutant that makes `resolve_mem_floor` raise is a crash, not a kill — the unit cases must fail
  because the *policy* changed.

## Related scripts

- [`test_memfloor_mutations`](test_memfloor_mutations.md) — the harness.
- [`test_unit_safe`](test_unit_safe.md) — the oracle (U47-U63, U66-U70, U88).
- [`test_bulk_classify_mutate`](test_bulk_classify_mutate.md) — the sibling table.

## Last verified date

2026-12-05 — the whole file (97 lines) header purpose read at this revision. Not executed.
