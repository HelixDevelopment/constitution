# test_resolve2_mutations — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T12:17:00Z |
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

Source: `constitution/scripts/codegraph/tests/test_resolve2_mutations.sh` (81 lines).
Tests under test: [`test_resolve2`](test_resolve2.md), via
[`test_resolve2_mutate`](test_resolve2_mutate.md).

## Overview

The paired §1.1 mutation proof for runner patch `resolve2` (the Swift→ObjC bridge, ATM-1030). Same
standing rule as its siblings: "a test that cannot fail is decoration."

## Prerequisites

- `bash`, `python3`, a buildable runner, the bridge fixture.

## Usage

```sh
bash scripts/codegraph/tests/test_resolve2_mutations.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every mutant killed |
| non-zero | a survivor, or a harness refusal |

## Edge cases

- The patch is rebuilt from the mutated **source**; a mutant applied to the built artifact would not
  test the patch at all.
- The fixture must keep bridge resolution unavoidable. If a mutant could resolve locally, the oracle
  would pass for a reason unrelated to the mutation — a survivor that looks like a kill.
- A build failure in a mutant run is a harness problem, not a kill.
- The oracle asserts both "no materialization" and "same results", so a mutant that removes the bridge
  by resolving nothing is caught by the second assertion rather than passing the first.

## Internal behaviour

Per mutant: copy the patch, apply, rebuild the runner, generate the fixture, run the oracle, require
FAIL, record → summary.

## Related scripts

- [`test_resolve2_mutate`](test_resolve2_mutate.md) — the table.
- [`test_resolve2`](test_resolve2.md) — the oracle.
- [`test_resolve1_mutations`](test_resolve1_mutations.md) — the sibling proof.

## Last verified date

2026-12-05 — the whole file (81 lines) read at this revision. Not executed.
