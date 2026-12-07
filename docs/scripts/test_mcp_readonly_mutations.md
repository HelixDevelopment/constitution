# test_mcp_readonly_mutations — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T11:28:00Z |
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

Source: `constitution/scripts/codegraph/tests/test_mcp_readonly_mutations.sh` (39 lines).
Tests under test: [`test_mcp_readonly`](test_mcp_readonly.md), via
[`test_mcp_readonly_mutate`](test_mcp_readonly_mutate.md).

## Overview

The paired §1.1 proof for patch `mcpro1`: each mutant re-opens exactly one hole in a copy of the
tooling, and the named cases of [`test_mcp_readonly`](test_mcp_readonly.md) must turn FAIL.

## Prerequisites

- `bash`, `python3`, a buildable codegraph installation.

## Usage

```sh
bash scripts/codegraph/tests/test_mcp_readonly_mutations.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every applicable mutant killed |
| non-zero | a survivor, or a harness failure |

`N/A` mutants (exit `3` from the mutator) are **not** failures and **not** kills: they are reported
separately with their reason. The three-way outcome is the contract — a two-way one forces an
inapplicable mutation into a lie in one direction or the other.

## Edge cases

- The read-only guarantee has several independent holes (the watcher, the write-capable tool list, a
  daemon that outlives its parent, a post-session write). Each needs its own mutant: a single "make it
  write" mutant would be killed by the first assertion and prove nothing about the others.
- A mutant run that cannot build its fixture produces a suite failure for the wrong reason; the
  harness must treat "the oracle could not run" differently from "the oracle failed".
- Copies only — the tracked tooling is the production writer path.

## Internal behaviour

For each mutant: copy the tooling, apply via the mutator, run the R-list, require FAIL, record
killed / survived / N/A → summarise with reasons.

## Related scripts

- [`test_mcp_readonly_mutate`](test_mcp_readonly_mutate.md) — the table and its exit `3`.
- [`test_mcp_readonly`](test_mcp_readonly.md) — the oracle.
- [`test_mcpro1_shape`](test_mcpro1_shape.md) — the shape contract.

## Last verified date

2026-12-05 — the whole file (39 lines) read at this revision. Not executed.
