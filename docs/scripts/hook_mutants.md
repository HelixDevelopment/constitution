# hook_mutants — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:35:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Why literal, not regex](#why-literal-not-regex)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/label-sync/hook_mutants.py` (247 lines).

## Overview

The **§1.1 mutant table** for the label-sync hooks + wiring stream, plus the **literal (non-regex)**
mutator that applies one mutant to a scratch copy.

The table is kept as data in its own file so every OLD/NEW literal is a plain Python string — "no
shell-quoting layer between the mutant and the code", which is the difference between a mutation test
that tests the code and one that tests the quoting.

## Prerequisites

- `python3` (standard library).
- A scratch copy of the tree (the caller makes it: [`prove_hook_mutations`](prove_hook_mutations.md)).

## Usage

Driven by `prove_hook_mutations.sh`; each mutant is identified by id and applied to one scratch copy.

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | the mutant was applied (the caller then runs the suite and requires FAIL) |
| non-zero | the mutant could not be applied — a **survived-by-construction** mutant, which is itself a defect |

A mutant whose OLD literal is not found in the target file proves nothing: the suite cannot fail for
a defect that was never introduced. The applier must therefore refuse loudly rather than silently do
nothing, and a mutation runner that treats "old string not found" as a pass is the bluff this file's
literal design exists to prevent.

## Why literal, not regex

- A regex mutant (e.g. `s/==/!=/`) applies in more places than intended, so a kill no longer
  identifies which change the suite caught.
- A literal's expected diff is exact, so a mutant that changes two lines by accident is detectable.
- Shell-quoting of a multi-line snippet is where mutation harnesses traditionally rot; keeping the
  strings in Python removes that layer entirely.

## Edge cases

- A mutant **equivalent** to the original (refactor-only) is a legitimate outcome and must be recorded
  as equivalent with a reason, not silently dropped. Deleting it later is how a table of 40 mutants
  shrinks to 12 while the reports still say "all killed".
- Mutants are applied to a **copy**; a mutant left in the real tree turns the next run into a false
  red (or, worse, ships).
- Each mutant must be independent: one mutant per copy, never two at once, or a kill cannot be
  attributed.

## Internal behaviour

A list of records (id, file, old literal, new literal, rationale) exposed as data; a function that
applies exactly one record to a given root by text replacement, refusing when the old literal is
absent or ambiguous.

## Related scripts

- [`prove_hook_mutations`](prove_hook_mutations.md) — the runner for the hooks stream.
- [`prove_adapter_mutations`](prove_adapter_mutations.md) — the adapters' proof.
- [`prove_mcp_mutations`](prove_mcp_mutations.md) — the MCP server's proof.
- [`test_label_sync_hooks`](../test_label_sync_hooks.md) — the oracle suite.

## Last verified date

2026-12-05 — the whole file's docstring and the literal-mutator rationale read at this revision. Not
executed.
