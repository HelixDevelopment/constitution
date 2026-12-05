# repoint_mcp_registrations.py
**Revision:** 3
**Last modified:** 2026-12-05T00:53:35Z

## Overview
Moves every **live** agent-platform CodeGraph MCP registration off the stock `codegraph serve --mcp`
and onto the read-only wrapper `scripts/codegraph/codegraph_mcp.sh`, which always execs
`<receipt-verified mcpro1 runner> serve --mcp --no-watch`.

Why the stock form must go: `serve --mcp` writes the index from a **file watcher** and daemonizes past
its parent. Registered that way it collided with an in-flight bulk `sync` — `database is locked` — and
destroyed roughly 85 minutes of indexing (2026-09-25). The wrapper refuses to start while a live writer
exists, verifies its runner against a receipt, and pins the environment.

This script is the **apply** step. The thing that keeps it applied is the gate
`scripts/gates/cm_codegraph_single_writer.sh` — run that any time to audit the host:

```bash
bash scripts/gates/cm_codegraph_single_writer.sh --host-configs
```

## Prerequisites
`python3` (stdlib only). The constitution checkout named by `--repo` must contain
`scripts/codegraph/codegraph_mcp.sh`; otherwise the script refuses (exit 1) rather than wiring a path that
does not exist.

## Usage
```bash
# Dry run — the DEFAULT, writes nothing:
python3 scripts/codegraph/repoint_mcp_registrations.py --repo /path/to/constitution

# Apply (writes; one-time backup per file at <file>.pre-con654):
python3 scripts/codegraph/repoint_mcp_registrations.py --repo /path/to/constitution --apply
```

Sites handled, each with the shape that platform actually uses:

| Platform | File | Edited shape |
| --- | --- | --- |
| Claude Code | `~/.claude.json` | `mcpServers.codegraph.command` + `.args` |
| Gemini CLI | `~/.gemini/settings.json` | `mcpServers.codegraph.command` + `.args` |
| opencode | `~/.config/opencode/opencode.jsonc` | `mcp.servers.codegraph.command` (an ARRAY) |
| Codex CLI | `~/.codex/config.toml` | `[mcp_servers.codegraph]` `command` + `args` |

Resulting entry (Claude Code / Gemini form):

```json
{"command": "bash", "args": ["<repo>/scripts/codegraph/codegraph_mcp.sh", "serve", "--mcp", "--no-watch"]}
```

## Edge cases
* **`--apply` is required to write.** A run without it is a dry run; there is no other switch that
  changes that.
* **An absent file is `SKIP`.** A platform that is not installed is not a finding.
* **A file with no matching stock entry is `NO-OP`.** It may already be correct, or shaped differently.
  The script does not guess: the **gate** is the authority on whether every registration is compliant.
* **The edit is textual and minimal.** Only the codegraph entry's `command`/`args` change; the surrounding
  file is byte-identical. A JSON re-serialisation was measured to rewrite unicode escapes and key order
  across a 2 000-line `~/.claude.json`, so it is deliberately avoided. opencode's `.jsonc` is never parsed
  and re-dumped for the same reason.
* **Backups are one-time.** `<file>.pre-con654` is written on the first `--apply` and never overwritten
  on a re-run, so the original stays recoverable.
* **Not touched:** `~/.claude/settings.json` (hooks/permissions), `~/.claude/.mcp.json`, and the index.
  Repointing a registration is a config change, not a reason to restart or reindex anything.
* **A server already running keeps running the old command** until the platform restarts it. The script
  does not kill processes (§11.4.180: never reap what you did not start).

## Internal behaviour
Per site the script matches the exact stock text — `"command": "codegraph"` followed by an args array of
`"serve"`, `"--mcp"` (plus any further literal flags), or opencode's array form — and replaces only that
span. If a site's pattern is not present exactly once, the site is reported `NO-OP` and nothing is written
for it. Exit status is 0 for ok/nothing-to-do and 1 for a refusal (missing wrapper), so a caller can gate on
it without parsing output.

## Related scripts
* `scripts/codegraph/codegraph_mcp.sh` — the read-only wrapper every registration must point at.
* `scripts/gates/cm_codegraph_single_writer.sh` — `--host-configs` audits exactly these sites.
* `mcp/codegraph-mcp.json`, `.mcp.json` — the inheritable declarations that already use the wrapper.
* `scripts/codegraph/codegraph_launch_class.py` — resolves what an entry actually launches.

## Last verified date
2026-12-05 — dry run against four live configs reported `WOULD FIX` for all four; the same edit applied to
copies left each file valid JSON/JSONC/TOML with a 28-line total diff confined to the codegraph entries.
