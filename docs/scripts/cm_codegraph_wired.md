# cm_codegraph_wired.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T20:56:39Z |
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
Implements **CM-CODEGRAPH-WIRED** (§11.4.78 / §11.4.80(5)): the structural CodeGraph index is
reachable by an agent as a registered MCP tool through the sanctioned in-repo wrapper. A
registration whose wrapper does not resolve, or a `serve --mcp` that omits `--no-watch`, is the
measured incident configuration (a watcher writing the index collides with an in-flight bulk
`sync`, `database is locked`) — so the wiring is asserted, not assumed.

## Prerequisites
`bash`, `python3`, a `.mcp.json` at the project root and `scripts/codegraph/codegraph_mcp.sh`.

## Usage examples
```bash
scripts/gates/cm_codegraph_wired.sh
scripts/gates/cm_codegraph_wired.sh --root /path/to/project --mcp-file /path/to/.mcp.json
```
Exit codes: `0` PASS, `1` FAIL, `2` BLIND (no/unparseable registration), `3` SKIP (no servers declared).

## Edge cases
- No `.mcp.json` → `BLIND`, never PASS: an absent registration is not proof of wiring.
- A file with no `mcpServers` → `SKIP no_mcp_servers_declared`.
- `${CLAUDE_PROJECT_DIR:-.}` (and the bare form) is substituted with `--root` before resolution,
  so an unsubstituted placeholder still resolves to the real project tree.
- The wrapper must be executable; a present-but-non-executable wrapper FAILs.
- `--no-watch` is required only when the args carry both `serve` and `--mcp`.

## Internal behaviour
Parses the registration with `python3`, takes the first arg ending in `.sh` as the wrapper,
resolves it against `--root`, then checks existence, executable bit and the watch posture.

## Related scripts
`scripts/gates/cm_codegraph_wired_mutation_test.sh` (paired §1.1 test),
`scripts/codegraph/codegraph_mcp.sh`, `scripts/gates/cm_codegraph_mcp_health.sh`.

## Last verified date
2026-12-06 — gate PASS against the live `.mcp.json`; mutation test 5 passed / 0 failed.
