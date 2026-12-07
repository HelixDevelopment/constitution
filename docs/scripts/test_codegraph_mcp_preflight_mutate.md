# test_codegraph_mcp_preflight_mutate — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T11:20:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [The two mutants worth studying](#the-two-mutants-worth-studying)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/test_codegraph_mcp_preflight_mutate.py` (53 lines).
Used by: [`test_codegraph_mcp_preflight_mutations`](test_codegraph_mcp_preflight_mutations.md).

## Overview

The mutant table for the MCP wiring preflight (and the launch-target classifier):
`test_codegraph_mcp_preflight_mutate.py <id> <copy-dir>` applies one named mutation in a copy and
prints the F-list that must FAIL. `Exit 2 on unknown id / anchor not exactly once`.

The mutant families, from the file:

| Range | Holes |
| --- | --- |
| `Y1`-`Y6` | original holes — P1 basename check, P3 hook check, P5 read-only proof, P1 argv allow-list, P2 stock detection, P6 WARN→FAIL |
| `Y7`-`Y11` | P7 holes — top-level scan, projects scan, invalid-JSON-as-clean, non-wrapper `codegraph` accepted, secret echoed |
| `Y12` | classifier too broad (substring over argv) ⇒ the mention-only entries are refused |

## Prerequisites

- `python3`; a copy of the tooling.

## Usage

```sh
python3 test_codegraph_mcp_preflight_mutate.py <id> <copy-dir>
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | mutation applied; F-list printed |
| `2` | unknown id, or the anchor is not exactly once |

## The two mutants worth studying

- **`Y11` (secret echoed)** is the §11.4.10 hole in a preflight: a check that prints the offending
  value to explain itself can print a token. The mutation re-opens that echo, and F-case failure is
  how the suite proves it does not.
- **`Y12` with `F15`** is a matched pair: `Y12` makes the classifier too broad (substring over argv),
  and `F15` is the over-correction guard that catches refusing a mention-only entry. A mutation suite
  that only had `Y12` would reward a classifier that refuses everything.

## Edge cases

- Anchors must match exactly once. `codegraph_mcp_preflight.sh` is a large file with repeated shell
  idioms; a non-unique anchor silently mutates the wrong branch.
- The classifier is a second file in scope; a mutation there must name a case in the preflight suite
  that consumes it.
- Copies only, and each mutation's F-list is fixed in the table: recomputing "which cases should fail"
  after the run would make the proof circular.

## Related scripts

- [`test_codegraph_mcp_preflight_mutations`](test_codegraph_mcp_preflight_mutations.md) — the harness.
- [`test_codegraph_mcp_preflight`](test_codegraph_mcp_preflight.md) — the oracle.
- [`test_codegraph_launch_class`](test_codegraph_launch_class.md) — the classifier.

## Last verified date

2026-12-05 — the whole file (53 lines) mutant families read at this revision. Not executed.
