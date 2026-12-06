# `scripts/codegraph/codegraph_mcp_serve.sh`

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)


## Overview

The one command every agent's MCP configuration should launch for CodeGraph.

`codegraph serve --mcp` on its own is not safe to register as an agent's MCP
server. By default the server starts a **file watcher that auto-syncs** — i.e.
**writes** — the index, and it daemonises past its parent. An agent that only
wants to read the graph can therefore collide with an in-flight
`codegraph_safe.sh` run. That is not hypothetical: it cost ~85 minutes of index
work to `database is locked` plus a stray daemon on 2026-09-25.

This wrapper makes the server a **true reader** by always passing `--no-watch`
(no auto-sync, so it never writes the index) and `--no-telemetry`. The single
writer stays `scripts/codegraph/codegraph_safe.sh`.

## Prerequisites

- the `codegraph` CLI on `PATH`, or `--bin` / `CODEGRAPH_BIN` pointing at it
- `bash`, `git` (optional, only for project-root discovery)

## Usage examples

```bash
# what an agent's MCP config launches (no arguments needed)
scripts/codegraph/codegraph_mcp_serve.sh

# what it will exec, without launching a server — used by the installer and tests
scripts/codegraph/codegraph_mcp_serve.sh --print-command
# /usr/local/bin/codegraph	serve	--mcp	--no-watch	--no-telemetry	--path	/home/me/proj

# serve a specific project with a specific binary
scripts/codegraph/codegraph_mcp_serve.sh --project /path/to/proj --bin /opt/codegraph
```

Registered automatically by
`scripts/agent_extensions/install_agent_extensions.sh` (axis `mcp`) into every
MCP-capable platform's own config file.

## Edge cases

| Situation | Behaviour |
| --- | --- |
| `codegraph` not on `PATH` and no `--bin` | exit 2, message on **stderr** (stdout stays clean for MCP framing) |
| `--project` points at a file or a non-existent path | exit 2, names the path |
| the project root is a git worktree | resolved to the git top level, so the index matches the tree the agent is in |
| the caller passes extra flags | exit 2 — the argv is a contract, not a suggestion |

## Internal behaviour

1. Resolve the project root: `--project` → `$CODEGRAPH_MCP_PROJECT` → the git
   top level of `$PWD` → `$PWD`, then canonicalise it.
2. Resolve the binary: `--bin` → `$CODEGRAPH_BIN` → `codegraph` on `PATH`.
3. Build the argv as a **single contract array**:
   `serve --mcp --no-watch --no-telemetry --path <root>`. A missing `--no-watch`
   turns the server back into a writer; a missing `--no-telemetry` ships usage
   data off the host. Both are asserted by test T13 and by the paired mutant M5.
4. `exec` the binary, so the process the agent manages *is* the server (no
   wrapper process to leak).

Nothing is written: no index write, no lock, no temp file, no telemetry.

## Related scripts

- `scripts/codegraph/codegraph_safe.sh` — the ONE writer entry for indexing
- `scripts/agent_extensions/install_agent_extensions.sh` — registers this wrapper
  as the MCP command for every MCP-capable platform
- `scripts/agent_extensions/agent_ext_mcp_config.py` — the config merge it uses

## Last verified

2026-12-05 — `--print-command` returns the six-part argv above; `--bin /nope`
and `--project /nope/x` both exit 2. Exercised by
`tests/extensions/test_install_agent_extensions.sh` (T13) and killed-by-mutation
M5 (`tests/extensions/test_install_agent_extensions_mutation.sh`).
