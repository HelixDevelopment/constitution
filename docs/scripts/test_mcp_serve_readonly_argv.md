# test_mcp_serve_readonly_argv.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

Proves the **ARGV invariant** of the read-only CodeGraph MCP route: that
`scripts/codegraph/codegraph_mcp.sh` passes `--no-watch` **on the argv it actually execs**, and that
every MCP registration in this repository routes through that entry.

The distinction is the whole point. "The wrapper mentions `--no-watch`" is not the claim under test —
a wrapper can contain the flag in a comment, in an unused variable, or on a branch that a given
invocation never takes, and still start a writing watcher. The test asserts the **executed argv**, so it
cannot be satisfied by text that merely looks right.

## Prerequisites

- `bash` >= 4
- the repo tree; no build step
- `scripts/codegraph/codegraph_mcp.sh` and the repo's `.mcp.json`

## Usage examples

```bash
bash scripts/codegraph/tests/test_mcp_serve_readonly_argv.sh
```

## Edge cases

- **A registration that uses stock `serve --mcp` is a FAIL**, even if the server happens not to write
  during a short probe — the watcher is the write path and it outlives its parent.
- **Quote-form variance is tolerated on purpose.** `--no-watch` may be quoted or unquoted; the test
  resolves the argv rather than string-matching, so an equivalent form passes and a missing flag does
  not.
- **It does not start a real server.** The argv is captured at the exec boundary; starting a server
  would make the test slow, daemonizing, and would itself risk the competing-writer collision this
  protects against.
- **A pass here is necessary, not sufficient** for the full single-writer invariant — the census that no
  other script writes the index is the companion gate's job
  ([`cm_codegraph_single_writer`](cm_codegraph_single_writer.md)).

## Internal behaviour

The test substitutes a recorder at the exec boundary, invokes the wrapper the way a registration would,
and asserts the recorded argv contains `serve`, `--mcp` and `--no-watch`. It then parses the repository's
`.mcp.json`, resolves each CodeGraph registration's command, and asserts every one resolves to the
wrapper rather than to a bare `codegraph serve --mcp`. Any deviation is reported with the resolved argv
so the fix is obvious.

## Related scripts

- [`codegraph_mcp`](codegraph_mcp.md) — the wrapper whose argv is asserted
- [`cm_codegraph_single_writer`](cm_codegraph_single_writer.md) — the gate covering the wider invariant
- [`codegraph_mcp_serve`](codegraph_mcp_serve.md) — thin forwarder to the canonical wrapper

## Last verified date

2026-12-05
