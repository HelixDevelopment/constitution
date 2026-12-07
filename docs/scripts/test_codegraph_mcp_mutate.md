# test_codegraph_mcp_mutate — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T11:12:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Why the table is data, separated from the harness](#why-the-table-is-data-separated-from-the-harness)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/test_codegraph_mcp_mutate.py` (29 lines).
Used by: [`test_codegraph_mcp_mutations`](test_codegraph_mcp_mutations.md).

## Overview

The mutant table for `codegraph_mcp.sh`: `test_codegraph_mcp_mutate.py <id> <copy-dir>` applies **one**
named mutation to the entry in a **copy** of the tooling and prints the W-list that must FAIL.

Usage contract from the file: `Exit 2 on unknown id / anchor not exactly once`.

## Prerequisites

- `python3`; a copy of the tooling (the harness makes it).

## Usage

```sh
python3 test_codegraph_mcp_mutate.py <id> <copy-dir>
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | the mutation was applied; its W-list was printed |
| `2` | unknown id, or the anchor did not match **exactly once** |

The exit `2` rule is the important one. An anchor that matches zero times means the mutation was never
applied — the harness would then run the unmutated tool, see it pass, and score a **false kill**. An
anchor matching twice would apply to an ambiguous location. Refusing both is what makes the mutant
ids meaningful.

## Why the table is data, separated from the harness

Each mutant is a literal (OLD, NEW) pair kept as data so the harness needs no shell quoting to apply
it — the same reason [`hook_mutants`](../hook_mutants.md) keeps its table in Python. A shell-escaped
mutation literal is the classic source of "the mutant was applied differently than intended".

## Edge cases

- The example visible in the file neutralises a patch-set assertion
  (`assert rc.get("patch_set") == ["mcpro1"]` → `assert True or …`) — the shape of a mutant that
  removes a **verification** while leaving the tool running. That is the only useful mutation shape: a
  syntax error kills for the wrong reason.
- Mutations are applied to a copy; the tracked `codegraph_mcp.sh` is never edited.
- A new hole in the entry needs a new row here **and** a named case in
  [`test_codegraph_mcp`](test_codegraph_mcp.md); a row with no case produces a survivor.

## Related scripts

- [`test_codegraph_mcp_mutations`](test_codegraph_mcp_mutations.md) — the harness.
- [`test_codegraph_mcp`](test_codegraph_mcp.md) — the oracle.
- [`test_codegraph_mcp_preflight_mutate`](test_codegraph_mcp_preflight_mutate.md) — the sibling table
  for the preflight.

## Last verified date

2026-12-05 — the whole file (29 lines) read at this revision. Not executed.
