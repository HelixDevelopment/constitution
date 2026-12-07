# prove_hook_mutations — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:38:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Why `--fail-fast`](#why---fail-fast)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/label-sync/prove_hook_mutations.sh` (149 lines).
Tests under test: the hooks + wiring stream; oracle =
[`test_label_sync_hooks`](../test_label_sync_hooks.md) run with `--fail-fast`.

## Overview

The §1.1 / §11.4.115 paired-mutation proof for the label-sync **hooks + wiring** stream. It copies
the label-sync tree and the files the suite needs into a **scratch constitution root**, applies ONE
mutant per scratch copy, and **requires** `scripts/hooks/test_label_sync_hooks.sh --fail-fast` to
FAIL for each.

## Prerequisites

- `bash`, `python3`, `jq`.
- The mutant table [`hook_mutants`](hook_mutants.md).

## Usage

```sh
bash scripts/label-sync/prove_hook_mutations.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every mutant was **killed** (the suite failed for each injected defect) |
| `1` | at least one mutant **survived** |

The inversion is the contract: success means a defect was detected. A mutation runner whose success
means "nothing failed" is measuring nothing.

## Why `--fail-fast`

Without it, each mutant runs the whole suite; with it, the first FAIL ends that run. The kill is what
matters, so stopping early costs nothing and makes a table of dozens of mutants finish in seconds
instead of minutes.

A side effect worth knowing: `--fail-fast` means the oracle only proves **at least one** assertion
catches the mutant, not that every assertion does. That is the correct trade for a mutation proof —
per-assertion discrimination is the suite's own job.

## Edge cases

- **A scratch copy, never the live tree.** A mutant applied in place that is interrupted leaves a
  defective hook behind — and this stream's hooks run on every tool call, so a leftover mutant is
  live immediately.
- **A survivor is a finding.** The response is to fix the suite (or record the mutant as equivalent
  with a reason), never to re-run until it kills. Retrying a mutation is retry-until-green.
- An unappliable mutant (OLD literal not found) is a **survived-by-construction** result: the applier
  must fail loudly rather than report a kill for a defect it never introduced.
- The scratch root must include the files the suite needs (helpers, fixtures, the canonical labeler).
  A missing helper makes the suite fail for the wrong reason — a false kill, which is as misleading as
  a survivor.

## Internal behaviour

Create a scratch constitution root → copy the label-sync tree + suite dependencies → for each mutant:
apply, run the oracle with `--fail-fast`, record kill/survive, restore → summarise with the ids that
survived.

## Related scripts

- [`hook_mutants`](hook_mutants.md) — the table.
- [`test_label_sync_hooks`](../test_label_sync_hooks.md) — the oracle.
- [`prove_adapter_mutations`](prove_adapter_mutations.md), [`prove_mcp_mutations`](prove_mcp_mutations.md)
  — the sibling proofs.

## Last verified date

2026-12-05 — header, the scratch-copy rule and the inverted exit semantics read at this revision. Not
executed.
