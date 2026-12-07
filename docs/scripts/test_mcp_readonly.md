# test_mcp_readonly — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T11:24:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [What "read-only" has to mean here](#what-read-only-has-to-mean-here)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/test_mcp_readonly.sh` (354 lines).
Tests under test: the read-only CodeGraph MCP runner built by `fk_index_patch.py --patches mcpro1`
(`runner_patches/mcpro1.py`).

## Overview

Proves, **on fixtures only (never a real project)**, that the runner built by the patch serves MCP tool
calls read-only. This is the patch-built counterpart of
[`test_codegraph_mcp`](test_codegraph_mcp.md): that suite tests the sanctioned entry, this one tests
what the entry ends up running after the runner patch is applied.

## Prerequisites

- `bash`, `jq`, `python3`, `node`; a buildable installed codegraph for the patch to apply to.

## Usage

```sh
bash scripts/codegraph/tests/test_mcp_readonly.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every case passed |
| `1` | at least one failed |

## What "read-only" has to mean here

Four assertions, and all four are needed:

1. a tool call is **answered** (so the runner is really serving, not failing quietly);
2. the index fingerprint is **unchanged** ([`cg_fp`](cg_fp.md), logical hash);
3. **no daemon** survives the session;
4. the write path is **absent from the built artifact**, not merely unused.

(4) is the one a black-box test misses: a runner that still contains the watcher but happens not to
write during this test is a regression waiting for a different call pattern.

## Edge cases

- The patch targets **two upstream code shapes**; the test builds against whichever the installed
  package has. A shape the patch does not match must be reported `N/A`, not as a pass — see
  [`test_mcp_readonly_mutate`](test_mcp_readonly_mutate.md)'s exit `3`.
- Fixtures only: a live-run against a real checkout is the recorded incident that cost ~85 minutes of
  indexing through a "database is locked" collision with a stray watcher daemon.
- The logical hash must be taken **before** the session starts and after it ends, with the same
  connection semantics, or page-reuse churn produces a false violation.

## Internal behaviour

Build the runner with the patch → create a fixture index → start the runner → handshake and call a
read-only tool → stop → compare fingerprints → assert no surviving process → report.

## Related scripts

- [`test_mcp_readonly_mutations`](test_mcp_readonly_mutations.md),
  [`test_mcp_readonly_mutate`](test_mcp_readonly_mutate.md) — the falsifiability proof.
- [`test_mcpro1_shape`](test_mcpro1_shape.md) — the shape contract that a codegraph upgrade must keep.
- [`test_codegraph_mcp`](test_codegraph_mcp.md) — the entry-level suite.

## Last verified date

2026-12-05 — the whole file's header purpose read at this revision. Not executed.
