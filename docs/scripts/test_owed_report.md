# test_owed_report — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T11:54:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [(b) is the whole difficulty](#b-is-the-whole-difficulty)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/test_owed_report.py` (163 lines).
Tests under test: [`owed_report`](../owed_report.md).

## Overview

Executing tests for the generated owed-report (§11.4.224 test-first — "the tool was written AFTER this
file"). It proves the report:

- **(a)** discovers **every** governed indexing tool and runner patch;
- **(b)** attributes a test only on a **bounded, exact reference** (never a substring — control needles
  per §11.4.273);
- **(c)** attributes a guide only [on the same discipline].

## Prerequisites

- `python3`; a tree with the indexing tools, patches, tests and guides.

## Usage

```sh
python3 test_owed_report.py
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every case matched |
| non-zero | at least one disagreed |

## (b) is the whole difficulty

Attribution answers "does this tool have a test?" by looking for a reference to it. The naive
implementation is a substring search, which produces two failures at once:

- **false attribution** — `codegraph_safe` is a substring of `codegraph_safe_helper`, so a test of the
  helper credits the launcher;
- **carrier attribution** — a tool whose name appears in a *comment about* another tool is credited.

Both make the report say "documented/tested" where nothing is. That is why the case asserts a
**bounded, exact** reference, and why the assertions are control-needled: a zero-hit result must first
be shown to be a sighted zero.

## Edge cases

- A newly added tool must appear in the report **without editing the report generator**: discovery is
  the property under test, not a maintained list.
- A patch under `runner_patches/` is a governed artefact even though it is not a standalone executable;
  discovery must cover it or a patch can ship untested and undetected.
- The report's honesty is the point: a missing guide is a finding, and a generator that quietly skips
  an undocumentable entry turns the report into a green badge.

## Related scripts

- [`test_owed_report_mutations`](test_owed_report_mutations.md) — the paired mutation harness.
- [`owed_report`](../owed_report.md) — the tool.
- §11.4.273 — the control-needle rule the attribution cases follow.

## Last verified date

2026-12-05 — the whole file's docstring purpose list read at this revision. Not executed.
