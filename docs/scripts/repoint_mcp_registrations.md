# repoint_mcp_registrations.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:35:00Z |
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

The **APPLY** step for the CodeGraph single-writer invariant. It repoints each host agent-platform
config so a CodeGraph MCP server always starts through the read-only wrapper
`scripts/codegraph/codegraph_mcp.sh` (argv `serve --mcp --no-watch`), instead of stock
`codegraph serve --mcp`.

Why this exists, measured: stock `serve --mcp` enables a **file watcher that writes the index**, and
the server **daemonizes past its parent**. One manual run against a live checkout spawned a stray
daemon that collided with an in-flight bulk `sync` — `database is locked` — losing ~85 minutes of
indexing. With `--no-watch` a tracked-file edit leaves the DB mtime unchanged (verified, not assumed).

The gate that keeps this applied is
[`cm_codegraph_single_writer`](cm_codegraph_single_writer.md); this script is the thing that makes it
pass the first time.

## Prerequisites

- `python3` >= 3.8
- a constitution checkout (the wrapper path is resolved from it at run time and is never hardcoded)
- read access to the host agent-platform configs; write access only when `--apply` is given

## Usage examples

```bash
# DRY RUN (the default) — shows every registration it would repoint
python3 scripts/codegraph/repoint_mcp_registrations.py --repo /path/to/constitution

# apply
python3 scripts/codegraph/repoint_mcp_registrations.py --repo /path/to/constitution --apply
```

`--repo DIR` is **required**: the wrapper is resolved from that checkout, so the script never guesses a
path. Without `--apply` nothing is written.

## Edge cases

- **Dry run is the default, deliberately.** Writing another tool's config is not something a mistyped
  command should do.
- **A config that references a path which no longer exists is reported, not silently skipped** — a
  dangling registration is a defect you want to see.
- **It does not create host configs.** If an agent has no MCP config file, there is nothing to repoint;
  the installer (`install_agent_extensions`) is what creates registrations.
- **Running it twice is a no-op** — an already-repointed registration is detected by argv inspection,
  not by string matching, so a differently-quoted equivalent is still recognised as compliant.
- **It never removes a server.** Repointing changes the command, not the set of servers.

## Internal behaviour

For each known host platform config it parses the declared MCP servers, resolves the command each
would execute, and compares the resolved argv against the read-only shape (`<wrapper>` … `serve --mcp
--no-watch`). A registration that already resolves to that shape is left untouched. A registration that
resolves to stock `serve --mcp` is rewritten to the wrapper form, preserving every other field of the
entry. The script prints a per-config line for every change and a summary; under `--apply` it writes
each modified config atomically (write-temp-then-rename) so an interrupted run cannot leave a truncated
config. Credentials are never read or printed.

## Related scripts

- [`cm_codegraph_single_writer`](cm_codegraph_single_writer.md) — the gate that keeps this applied
- [`codegraph_mcp`](codegraph_mcp.md) — the wrapper this installs as the MCP command
- [`codegraph_mcp_serve`](codegraph_mcp_serve.md) — thin forwarder to the canonical wrapper
- [`install_agent_extensions`](install_agent_extensions.md) — creates MCP registrations in the first place

## Last verified date

2026-12-05
