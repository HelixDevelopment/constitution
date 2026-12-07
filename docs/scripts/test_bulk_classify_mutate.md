# test_bulk_classify_mutate — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T11:46:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The defect the fix addresses](#the-defect-the-fix-addresses)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/test_bulk_classify_mutate.py` (113 lines).
Used by: [`test_bulk_classify_mutations`](test_bulk_classify_mutations.md).

## Overview

The mutant table for the sync **BULK-classification** fix: single-edit mutants of `codegraph_safe.sh`
and `codegraph_safe_helper.py`, "each of which MUST turn the named unit case(s) of
[`test_unit_safe`](test_unit_safe.md) RED".

## The defect the fix addresses

`codegraph_safe.sh` must decide whether a `sync` is **BULK** (which needs the proven patched runner,
detached execution, a watchdog and the disk tripwire) or incremental (which does not). The measured
defect: the classification read **stored rows** instead of the **pending backlog**, so a
tens-of-millions-reference bulk job ran stock, in the foreground, unsupervised.

Stored rows describe what is already indexed. Pending backlog describes what this run will do. Using
the first to decide the second is the class of mistake where the metric is easy to compute and the
answer is wrong — and its consequence is a multi-hour foreground job where the operator expected a
quick incremental sync.

## Prerequisites

- `python3`; the launcher and helper; the unit suite.

## Usage

```sh
python3 test_bulk_classify_mutate.py <id> <copy-dir>
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | mutation applied |
| `2` | unknown id, or the anchor is not exactly once |

## Edge cases

- Both files are in scope, so a copy must include the helper as well as the launcher — a mutant applied
  to the launcher that calls a missing helper fails for the wrong reason.
- At least one mutant must restore the **stored-rows** classification. A table that only mutates
  thresholds proves the threshold, not the fix.
- The named unit cases are `test_unit_safe.sh` cases; a mutant with no named case produces a survivor.

## Related scripts

- [`test_bulk_classify_mutations`](test_bulk_classify_mutations.md) — the harness.
- [`test_unit_safe`](test_unit_safe.md) — the oracle.
- [`test_memfloor_mutate`](test_memfloor_mutate.md) — the sibling table for the memory floor knob.

## Last verified date

2026-12-05 — the whole file (113 lines) header purpose read at this revision. Not executed.
