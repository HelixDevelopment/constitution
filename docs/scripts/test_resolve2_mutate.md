# test_resolve2_mutate — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T12:15:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/test_resolve2_mutate.py` (44 lines).
Used by: [`test_resolve2_mutations`](test_resolve2_mutations.md).

## Overview

"the single-edit mutants of `runner_patches/resolve2.py`" — a data table the harness can list and apply
**without shell escaping**. Each mutant edits **EXACTLY ONE** place of a **COPY** of `resolve2.py`.

## Prerequisites

- `python3`; a copy of the patch.

## Usage

```sh
python3 test_resolve2_mutate.py <id> <copy-dir>
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | mutation applied |
| `2` | unknown id, or the anchor is not exactly once |

## Edge cases

- At least one mutant must **re-enable** bridge materialization: that is the defect the patch removes,
  and a table that only mutates neighbourhood code proves the patch's presence, not its necessity.
- Exactly-once anchors: a patch file is short, so a two-character anchor can match in several places.
- A mutant that makes the module unimportable is a false kill.
- Mutating the patch source (not the built artifact) is what makes the rebuilt runner a real test of the
  change.

## Related scripts

- [`test_resolve2_mutations`](test_resolve2_mutations.md) — the harness.
- [`test_resolve2`](test_resolve2.md) — the oracle.
- [`test_resolve1_mutate`](test_resolve1_mutate.md) — the sibling table.

## Last verified date

2026-12-05 — the whole file (44 lines) docstring read at this revision. Not executed.
