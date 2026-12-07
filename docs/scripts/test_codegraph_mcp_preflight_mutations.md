# test_codegraph_mcp_preflight_mutations — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T11:22:00Z |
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

Source: `constitution/scripts/codegraph/tests/test_codegraph_mcp_preflight_mutations.sh` (32 lines).
Tests under test: [`test_codegraph_mcp_preflight`](test_codegraph_mcp_preflight.md), via
[`test_codegraph_mcp_preflight_mutate`](test_codegraph_mcp_preflight_mutate.md).

## Overview

The paired §1.1 proof for the MCP wiring preflight: each mutant re-opens exactly one hole in a copy of
`codegraph_mcp_preflight.sh` or `codegraph_launch_class.py`, and the named cases of
[`test_codegraph_mcp_preflight`](test_codegraph_mcp_preflight.md) must turn FAIL.

"A survivor = a test blind to that hole."

## Prerequisites

- `bash`, `python3`, `jq`; the preflight, the classifier, and the oracle suite.

## Usage

```sh
bash scripts/codegraph/tests/test_codegraph_mcp_preflight_mutations.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every mutant killed |
| non-zero | a survivor, or a harness refusal (unknown id / non-unique anchor) |

The harness keeps those two apart deliberately: a refusal means no mutation happened, and scoring it as
a kill would report a perfect mutation suite while nothing was tested.

## Edge cases

- Two files are in scope, so the harness must copy **both** and keep the classifier resolvable from the
  preflight's own path. A copy missing the classifier makes every mutant fail for an import error — a
  false kill for the whole table.
- The F-list per mutant is data, not derived after the run.
- Any mutant that leaves the tool unable to start is a false kill; the table's shape rule (Y-list) is
  what keeps mutations behavioural.
- The oracle needs a fixture `.mcp.json` per case; a fixture that fails to write makes the preflight
  fail for the wrong reason.

## Internal behaviour

For each mutant: copy both tools, apply the edit, run the F-list cases, require FAIL, record, discard →
summarise survivors by id.

## Related scripts

- [`test_codegraph_mcp_preflight_mutate`](test_codegraph_mcp_preflight_mutate.md) — the table (Y1-Y12).
- [`test_codegraph_mcp_preflight`](test_codegraph_mcp_preflight.md) — the oracle.
- [`test_codegraph_mcp_mutations`](test_codegraph_mcp_mutations.md) — the sibling for the entry itself.

## Last verified date

2026-12-05 — the whole file (32 lines) read at this revision. Not executed.
