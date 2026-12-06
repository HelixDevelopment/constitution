# `scripts/agent_extensions/agent_ext_mcp_config.py`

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

Registers **one** MCP server entry in a CLI agent's own MCP configuration file,
without ever clobbering the operator's other entries or formatting.

It exists because every agent on this host keeps MCP servers in a different file
and a different syntax, and a single writer cannot assume otherwise:

| Syntax | Used by | Shape |
| --- | --- | --- |
| `json` | Claude Code `.mcp.json`, Pi `.pi/mcp.json`, Gemini and Qwen `settings.json` | `{"mcpServers": {"<name>": {"command": …, "args": […]}}}` |
| `jsonc` | OpenCode `opencode.json`, Kilo `kilo.jsonc` | `{"mcp": {"<name>": {"type": "local", "command": [cmd, …]}}}` |
| `toml` | Codex `~/.codex/config.toml`, Kimi `~/.kimi-code/config.toml` | `[mcp_servers.<name>]` + `command` + `args` |

The merge is **minimal and idempotent**: a file that already carries the exact
entry is reported `already-present` and **not rewritten** (byte-stable second
run). A different entry for the same server name is reported `relinked` and only
that server's own subtree/table is replaced. Every write is verified by
**re-reading** the file and asserting the entry now parses to exactly what was
asked for; a write that does not verify is reported `failed` with the reason.

## Prerequisites

- `python3` ≥ 3.11 for the `toml` format (`tomllib`); `json`/`jsonc` work on older
- read/write on the target file's directory (parent dirs are created)

## Usage examples

```bash
# register codegraph for Pi (json), idempotently
python3 scripts/agent_extensions/agent_ext_mcp_config.py \
  --file ~/.pi/agent/mcp.json --format json \
  --server codegraph --command /path/to/codegraph_mcp_serve.sh

# plan only
python3 scripts/agent_extensions/agent_ext_mcp_config.py \
  --file ~/.codex/config.toml --format toml --dry-run \
  --server codegraph --command /opt/cg --arg serve --arg --mcp

# machine-readable
python3 scripts/agent_extensions/agent_ext_mcp_config.py ... --json
```

`--arg` values that begin with a dash are supported (`--arg --mcp`); the parser
joins option/value pairs before argparse sees them, so a real MCP flag is never
mistaken for an unknown option.

## Edge cases

| Situation | Behaviour |
| --- | --- |
| target file does not exist | created (unless `--no-create` → `unsupported`) |
| existing file is **unparseable** | exit 2 and the file is left **untouched** — an already-invalid operator file is fixed by the operator, never rewritten blind |
| `jsonc` with comments, trailing commas, `//` inside a string | comments stripped by a string-aware scan, so a URL is never mistaken for a comment |
| TOML table followed by a blank line + `# comment` + the next table | the blank line and comment belong to the NEXT table and survive |
| sibling servers in the same file | preserved with their order (JSON) or their exact bytes (TOML) |
| `--env KEY=VALUE` malformed | exit 2 |

## Internal behaviour

1. Read + parse the file in its own syntax (missing → `{}`).
2. Compare the desired entry with the current one → `already-present` and stop
   (no write at all).
3. Otherwise replace only that server's node (JSON/JSONC) or only that server's
   `[mcp_servers.<name>]` table span (TOML).
4. Write atomically (temp file in the same directory → `os.replace`).
5. **Re-read** and assert equality; mismatch → `failed`.

Exit codes: `0` present or planned or unsupported, `1` failed/unverified,
`2` usage or an unparseable existing file.

## Related scripts

- `scripts/agent_extensions/install_agent_extensions.sh` — the caller (axis `mcp`)
- `scripts/codegraph/codegraph_mcp_serve.sh` — the command it registers
- `scripts/agent_extensions/platforms.tsv` — where each platform's file/format lives

## Last verified

2026-12-05 — exercised end-to-end against all eight platforms by
`tests/extensions/test_install_agent_extensions.sh` (T13 MCP axis, T15
idempotency, T17 sibling preservation), and the idempotency guarantee is
protected by paired mutant M4 (`test_install_agent_extensions_mutation.sh`),
which makes the merge always rewrite and is killed by T15.
