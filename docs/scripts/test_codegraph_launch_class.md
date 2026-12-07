# test_codegraph_launch_class — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T11:08:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [The mention-versus-launch distinction is the whole tool](#the-mention-versus-launch-distinction-is-the-whole-tool)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/test_codegraph_launch_class.py` (205 lines).
Tests under test: `codegraph_launch_class.py` — the launch-target classifier.

## Overview

Proves the classifier names **what an MCP entry LAUNCHES**, not what it mentions:

| Launch target | Class |
| --- | --- |
| a stock `codegraph` shape | `stock` |
| the sanctioned wrapper | `wrapper` |
| anything that merely mentions codegraph, or launches something else | `other` |
| malformed input | never raises |

## Prerequisites

- `python3` (standard library).

## Usage

```sh
python3 test_codegraph_launch_class.py
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every case matched |
| non-zero | at least one disagreed |

## The mention-versus-launch distinction is the whole tool

An MCP entry is a command line. Classifying it by substring finds `codegraph` in a wrapper's path, in
an argument, in a comment, and in an unrelated tool whose name happens to contain it. That produces
both errors at once: a stock launcher hidden behind a wrapper-looking path is classified `wrapper`
(false negative) and a mention-only entry is classified `stock` (false positive).

The classifier therefore parses the **launch target** — the resolved command and its argv — and the
tests pin the three classes plus the malformed-input case.

## Edge cases

- **Malformed input never raises.** The classifier is called on operator-supplied config; an exception
  there turns a preflight into a crash, and a crash in a preflight reads as "no problem found" if the
  caller treats a non-zero as a warning.
- An entry that launches a shell which then launches codegraph is `other`, not `stock`: the classifier
  does not speculate, and the preflight documents that limit (§11.4.6).
- The mutation table ([`test_codegraph_mcp_preflight_mutate`](test_codegraph_mcp_preflight_mutate.md))
  includes Y12 — a classifier made too broad by substring matching over argv — and F15, the
  over-correction guard that catches refusing a legitimate entry.

## Internal behaviour

Parse the entry → resolve the launch target and its argv → compare against the known stock shapes and
the wrapper → return one of the three classes; on unparsable input, return `other` without raising.

## Related scripts

- [`test_codegraph_mcp_preflight`](test_codegraph_mcp_preflight.md) — the preflight that consumes the
  classifier.
- [`test_codegraph_mcp_preflight_mutate`](test_codegraph_mcp_preflight_mutate.md) — Y12/F15.
- [`codegraph_mcp`](../codegraph_mcp.md), [`codegraph_mcp_preflight`](../codegraph_mcp_preflight.md) —
  the wiring this classifies.

## Last verified date

2026-12-05 — the whole file's header purpose read at this revision. Not executed.
