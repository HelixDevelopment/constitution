# test_owed_report_mutations — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T11:56:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [What the mutants must target](#what-the-mutants-must-target)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/test_owed_report_mutations.sh` (42 lines).
Tests under test: [`owed_report`](../owed_report.md), via
[`test_owed_report`](test_owed_report.md).

## Overview

The paired §1.1 mutation harness for the owed-report generator: "the GOLDEN tool passes
`test_owed_report.py`; each mutant [must be killed]". It proves every guard of the tool is load-bearing.

## Prerequisites

- `bash`, `python3`; the tool and its suite.

## Usage

```sh
bash scripts/codegraph/tests/test_owed_report_mutations.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | golden passes and every mutant is killed |
| non-zero | the golden failed, or a survivor |

## What the mutants must target

The report's guards are exactly the ones whose failure is invisible:

- **discovery** — a mutant that drops one class of artefact (tools, or runner patches);
- **exact attribution** — a mutant that replaces the bounded reference with a substring match, which
  re-introduces the `codegraph_safe` / `codegraph_safe_helper` confusion;
- **carrier rejection** — a mutant that accepts a mention in a comment as attribution;
- **guide attribution** — the same discipline for `docs/scripts/`.

A table that mutates only the output formatting would leave the report able to claim coverage it has
not measured.

## Edge cases

- Golden first, in the same invocation: an always-failing tool kills every mutant and proves nothing.
- Mutations are applied to a copy; the tracked tool is the one the report is generated with.
- Discovery mutants must be behavioural (change what is found), not syntactic (change a string that is
  never used).

## Internal behaviour

Run the golden tool against the suite, require PASS → per mutant: copy, apply, run, require FAIL,
record → summary.

## Related scripts

- [`test_owed_report`](test_owed_report.md) — the oracle.
- [`owed_report`](../owed_report.md) — the tool.
- [`test_fk_cascade_probe_mutations`](test_fk_cascade_probe_mutations.md) — the same
  golden-then-mutants pattern.

## Last verified date

2026-12-05 — the whole file (42 lines) read at this revision. Not executed.
