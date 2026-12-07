# cm_label_sync_mcp_mutation_test.sh — the §1.1 proof that no MUTATING tool is auto-approved and the protocol version stays pinned

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:38:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_label_sync_mcp.sh` (`CM-LABEL-SYNC-MCP`, §11.4.182). The gate asserts the
label-sync MCP server surface: `server.go` and `server_test.go` present, the launcher executable, the
MCP config valid JSON pointing at something real, the auto-approve list free of **mutating** tools, the
server implementing `label_switch_alias`, `MCP.md` documenting `label_done`, and the protocol version
pinned.

A CLEAN disposable fixture root that MUST PASS under `--structural-only`, then eleven mutations on
fresh copies:

| # | Mutation |
| --- | --- |
| 1–3 | `server.go` missing / `server_test.go` missing / launcher not executable |
| 4–5 | mcp config not valid JSON / mcp config `command` points at nothing |
| 6 | **`autoApprove` contains a MUTATING tool** (`label_switch_alias`) |
| 7 | `server.go` no longer implements `label_switch_alias` |
| 8–9 | `MCP.md` no longer documents `label_done` / protocol version not pinned |
| 10–11 | `-32601` no longer answered / `MCP.md` missing |

Case 6 is the one to read. An auto-approved *mutating* tool is a session-wide hazard: the agent can
switch the operator's alias track without a prompt, and the failure is invisible because the tool was
explicitly blessed. Cases 6 and 7 are deliberately paired — 6 says the mutating tool must not be
auto-approved, 7 says it must still exist. Dropping the tool would "fix" case 6 while removing the
capability, and the pair makes that impossible.

Case 10 is the JSON-RPC contract detail: a server that does not answer `-32601` (method not found) hangs
a client instead of failing it.

## Prerequisites

`bash`, `python3`, `sed`, `mktemp -d`, and the gate. Temp fixture under `$TMPDIR`, removed on `EXIT`.
No network, no real-tree edit.

## Usage examples

```bash
bash scripts/gates/cm_label_sync_mcp_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | gate FAILs on every mutation AND PASSes on the clean fixture |
| `1` | an expectation was violated |
| `2` | the gate script is missing |

## What a FAIL means, and the top three causes

1. **Case 6 survived** — a mutating tool is auto-approved. Every session using this server can switch
   the operator's track or alias with no confirmation, and nothing in the logs looks wrong.
2. **Case 9 survived** — the protocol version is unpinned, so a client upgrade silently changes
   behaviour mid-session.
3. **Case 4/5 survived** — the MCP config points at nothing or is not JSON. The server then "exists" in
   documentation and never starts, which is the §11.4.275 configured-≠-declared defect.

## Related scripts

- `scripts/gates/cm_label_sync_mcp.sh` — the gate.
- `scripts/gates/cm_label_sync_adapters_mutation_test.sh`, `cm_label_sync_core_mutation_test.sh`, `cm_label_sync_hooks_mutation_test.sh`, `cm_label_sync_render_mutation_test.sh` — the other four label-sync pairs.
- `scripts/label-sync/label-mcp/` — the server and its test.
- `Constitution.md` §1.1, §11.4.182, §11.4.275, §11.4.201.

## Last verified

2026-12-05T04:38:00Z — read directly from `scripts/gates/cm_label_sync_mcp_mutation_test.sh`
(lines 1–28 and the tail). Not executed here.
