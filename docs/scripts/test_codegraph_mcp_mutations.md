# test_codegraph_mcp_mutations — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T11:14:00Z |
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

Source: `constitution/scripts/codegraph/tests/test_codegraph_mcp_mutations.sh` (32 lines).
Tests under test: [`test_codegraph_mcp`](test_codegraph_mcp.md), via the table in
[`test_codegraph_mcp_mutate`](test_codegraph_mcp_mutate.md).

## Overview

The paired §1.1 mutation proof for `codegraph_mcp.sh`: "each mutant re-opens exactly one hole in a COPY
of `codegraph_mcp.sh`; the named case(s) of `tests/test_codegraph_mcp.sh` MUST turn FAIL (mutant
KILLED). A survivor = a test blind to that hole."

## Prerequisites

- `bash`, `python3`, the entry, and the oracle suite.

## Usage

```sh
bash scripts/codegraph/tests/test_codegraph_mcp_mutations.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every mutant killed |
| non-zero | a survivor |

An applier refusal (unknown id, anchor not exactly once) surfaces as a non-zero from the mutator and is
reported as a harness problem, not as a kill — a distinction the harness must keep, since a
false kill is the one outcome that makes a mutation suite worthless while looking perfect.

## Edge cases

- The named case set matters: a mutant is killed only if **one of the W-list cases** fails. If the
  list is wrong, a killed mutant is credited to a case that had nothing to do with it.
- Copies only. `codegraph_mcp.sh` in the tracked tree is the sanctioned entry; editing it in place
  would make the mutant live for every later run.
- The oracle needs a fixture index; a mutant run that cannot build its fixture fails for the wrong
  reason and must not be scored as a kill.

## Internal behaviour

For each mutant id: copy the tooling, apply via the mutator, run the W-list cases, require FAIL for at
least the named cases, record kill/survive, discard the copy → summarise.

## Related scripts

- [`test_codegraph_mcp_mutate`](test_codegraph_mcp_mutate.md) — the table.
- [`test_codegraph_mcp`](test_codegraph_mcp.md) — the oracle.
- [`test_mcp_readonly_mutations`](test_mcp_readonly_mutations.md) — the sibling proof for the
  patch-built runner.

## Last verified date

2026-12-05 — the whole file (32 lines) read at this revision. Not executed.
