# test_codegraph_mcp — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T11:10:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Why "no daemon left behind" is a first-class assertion](#why-no-daemon-left-behind-is-a-first-class-assertion)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/test_codegraph_mcp.sh` (194 lines).
Tests under test: [`codegraph_mcp`](../codegraph_mcp.md) — the sanctioned read-only MCP entry.

## Overview

Proves, **on fixtures and never on a real project**, that `codegraph_mcp.sh` serves a real MCP session
read-only. The named cases include:

- **W1** — a real MCP session is served; the allowlist is honoured (search + node + explore listed, a
  query answered);
- the **database byte/logical hash is unchanged** (via [`cg_fp`](cg_fp.md));
- **no daemon** is left behind.

## Prerequisites

- `bash`, `jq`, `python3`, `node`, a built runner, and a fixture index.

## Usage

```sh
bash scripts/codegraph/tests/test_codegraph_mcp.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every case passed |
| `1` | at least one failed |

## Why "no daemon left behind" is a first-class assertion

This is the measured incident class. A stock `serve --mcp` writes the index from a file watcher **and
daemonizes past its own parent**; a single manual test against a live checkout spawned a stray daemon
that collided with an in-flight bulk `sync`, crashing it with "database is locked" and losing roughly
85 minutes of indexing.

The sanctioned entry therefore passes `--no-watch` **always** (never optional) and stays in the
foreground. A test that only asserted "a query answered" would pass while the daemon leak returned.

## Edge cases

- **Fixtures only.** Running this against a real project would create exactly the collision it guards
  against; the fixture index is built and discarded under `$TMPDIR`.
- The hash comparison must use the **logical** database hash, not raw bytes: SQLite page reuse makes a
  byte hash differ after a read.
- The allowlist assertion is on the **tool list**, not only on a successful call: a server that exposes
  a mutating tool is a write path even if this test never calls it.
- `test_codegraph_mcp_mutations.sh` re-opens each hole in a copy and requires these cases to fail — a
  case that cannot fail is decoration.

## Internal behaviour

Start the entry against the fixture → perform an MCP handshake and one query → capture the tool list →
compare the fingerprint before and after → assert no child/daemon survives → tear down → report.

## Related scripts

- [`test_codegraph_mcp_mutations`](test_codegraph_mcp_mutations.md),
  [`test_codegraph_mcp_mutate`](test_codegraph_mcp_mutate.md) — the falsifiability proof.
- [`test_codegraph_mcp_preflight`](test_codegraph_mcp_preflight.md) — the wiring preflight.
- [`test_mcp_readonly`](test_mcp_readonly.md) — the same guarantee for the patch-built runner.

## Last verified date

2026-12-05 — the whole file's header case list read at this revision. Not executed.
