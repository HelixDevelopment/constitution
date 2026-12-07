# test_resolve1_mutations — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T12:08:00Z |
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

Source: `constitution/scripts/codegraph/tests/test_resolve1_mutations.sh` (81 lines).
Tests under test: [`test_resolve1`](test_resolve1.md), via
[`test_resolve1_mutate`](test_resolve1_mutate.md).

## Overview

The paired §1.1 mutation proof for runner patch `resolve1`. It opens with the standing rule: "a test
that cannot fail is decoration." Each single-edit mutant of `runner_patches/resolve1.py` must be killed
by the oracle.

## Prerequisites

- `bash`, `python3`, `sqlite3`, a buildable runner.

## Usage

```sh
bash scripts/codegraph/tests/test_resolve1_mutations.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every mutant killed |
| non-zero | a survivor, or a harness refusal |

## Edge cases

- The oracle needs a **built** runner and a generated fixture. A mutant run that fails at build time
  fails for the wrong reason and must not be counted as a kill.
- Because the oracle compares two things (results and the query pattern), a mutant can be killed by
  either. The harness's per-mutant case list is what keeps the attribution honest.
- Mutations are applied to a copy of the patch, then the runner is rebuilt from the mutated patch — a
  mutant applied to the *built* artifact would not test the patch source at all.
- The fixture must be large enough that a restored `O(#files)` scan is observable; a tiny fixture makes
  a survivor look like a kill.

## Internal behaviour

For each mutant: copy the patch, apply, rebuild the runner, generate the fixture, run the oracle,
require FAIL, record → summary.

## Related scripts

- [`test_resolve1_mutate`](test_resolve1_mutate.md) — the table.
- [`test_resolve1`](test_resolve1.md) — the oracle.
- [`test_resolve2_mutations`](test_resolve2_mutations.md) — the sibling proof.

## Last verified date

2026-12-05 — the whole file (81 lines) read at this revision. Not executed.
