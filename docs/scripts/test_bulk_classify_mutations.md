# test_bulk_classify_mutations — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T11:48:00Z |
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

Source: `constitution/scripts/codegraph/tests/test_bulk_classify_mutations.sh` (62 lines).
Tests under test: [`test_unit_safe`](test_unit_safe.md), via
[`test_bulk_classify_mutate`](test_bulk_classify_mutate.md).

## Overview

The paired §1.1 mutation proof for the sync BULK-classification fix. Its first line states the rule
plainly: **"a test that cannot fail is decoration."**

Each single-edit mutant of `codegraph_safe.sh` / `codegraph_safe_helper.py` must turn the named unit
cases RED; a survivor means the suite is blind to that hole.

## Prerequisites

- `bash`, `python3`; the launcher, the helper, and the unit suite.

## Usage

```sh
bash scripts/codegraph/tests/test_bulk_classify_mutations.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every mutant killed |
| non-zero | a survivor, or a harness refusal |

## Edge cases

- The unit suite runs against **stubs**; a mutant that also changes stub-visible behaviour may be
  killed for the wrong reason. The named case list is what keeps the attribution honest.
- A mutant applied to the launcher while the helper is absent from the copy fails at import — that is a
  harness problem and must be reported as such, not counted as a kill.
- The BULK decision has more than one input (pending backlog, configured thresholds, an explicit
  override). Each input needs its own mutant; mutating only the threshold leaves the stored-rows
  regression unpinned.
- Copies only: the tracked launcher is the production writer path.

## Internal behaviour

For each mutant id: copy the launcher and helper, apply the edit, run the named unit cases, require
FAIL, record, discard → summary.

## Related scripts

- [`test_bulk_classify_mutate`](test_bulk_classify_mutate.md) — the table.
- [`test_unit_safe`](test_unit_safe.md) — the oracle.
- [`test_memfloor_mutations`](test_memfloor_mutations.md) — the sibling proof for the memory floor.

## Last verified date

2026-12-05 — the whole file (62 lines) read at this revision. Not executed.
