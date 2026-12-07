# test_mcp_readonly_mutate — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T11:26:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/test_mcp_readonly_mutate.py` (94 lines).
Used by: [`test_mcp_readonly_mutations`](test_mcp_readonly_mutations.md).

## Overview

Applies **one** named mutation to a **copy** of the codegraph tooling (never the tracked tree) and
prints the R-list that must FAIL.

## Usage

```sh
python3 test_mcp_readonly_mutate.py <id> <copy-dir>
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | mutation applied; R-list printed |
| `2` | unknown id, or the anchor matched other than exactly once |
| `3` | **the mutant has no meaning for the stock package shape under test** — reported `N/A` by the harness, never counted |

Exit `3` is the distinguishing feature of this table. The patch targets two upstream code shapes; a
mutant defined against shape A is meaningless when the installed package is shape B. Reporting it
`N/A` is honest; counting it as a **kill** would inflate the proof, and counting it as a **survivor**
would fail a build for a mutation that was never applicable.

## Edge cases

- A mutation must leave a runner that still starts. If the mutant cannot build, every case fails for an
  import error and the harness records a false kill.
- The copy must include whatever the patch machinery needs to rebuild the runner; a copy missing the
  build inputs fails for the wrong reason.
- `N/A` must be visible in the harness summary with its reason, not folded into the kill count — a
  silent `N/A` is how a table of 20 mutants quietly becomes 12.

## Related scripts

- [`test_mcp_readonly_mutations`](test_mcp_readonly_mutations.md) — the harness that interprets `3`.
- [`test_mcp_readonly`](test_mcp_readonly.md) — the oracle.
- [`test_mcpro1_shape`](test_mcpro1_shape.md) — the shape contract this table depends on.

## Last verified date

2026-12-05 — the whole file (94 lines) exit contract read at this revision. Not executed.
