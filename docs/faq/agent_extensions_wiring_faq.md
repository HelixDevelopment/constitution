# Agent-extension wiring FAQ

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T00:00:00Z |
| Status | active |
| Authority | §11.4.228, §11.4.280, §11.4.275, §11.4.257 |

## Table of contents

- ["It says `unsupported` for codex — is Codex broken?"](#it-says-unsupported-for-codex-is-codex-broken)
- ["Why does gemini say `unsupported` when its MCP entry was written?"](#why-does-gemini-say-unsupported-when-its-mcp-entry-was-written)
- ["Why is there only ONE instruction block when eight agents were detected?"](#why-is-there-only-one-instruction-block-when-eight-agents-were-detected)
- ["Is my existing MCP server going to be lost?"](#is-my-existing-mcp-server-going-to-be-lost)
- ["Does the CodeGraph MCP server write the index while my build is running?"](#does-the-codegraph-mcp-server-write-the-index-while-my-build-is-running)
- ["Why isn't `~/.claude.json` wired?"](#why-isnt-claudejson-wired)
- ["Second run reported `installed=0 already=93` — did it do anything?"](#second-run-reported-installed0-already93-did-it-do-anything)
- ["Can I wire only one axis?"](#can-i-wire-only-one-axis)
- ["How do I know what is actually wired vs merely intended?"](#how-do-i-know-what-is-actually-wired-vs-merely-intended)
- [Related](#related)


Questions operators actually ask after running
`scripts/agent_extensions/install_agent_extensions.sh`.

## "It says `unsupported` for codex — is Codex broken?"

No. At `--scope project` Codex has no project-scope MCP file: its config is
`~/.codex/config.toml` only. The row names the scope that would work:

```text
RESULT	codex	codegraph	unsupported	no project-scope MCP config for codex; the user-scope config exists (~/.codex/config.toml) — re-run with --scope user
```

Re-run with `--scope user`. This is an honest gap, not a failure.

## "Why does gemini say `unsupported` when its MCP entry was written?"

Two different rows. `RESULT gemini codegraph installed` means the MCP axis
worked; `RESULT gemini skills unsupported` means its **skills** axis was not
probed — the `gemini` binary is absent on this host, so no skills loader could be
observed. The installer reports the axis it could not verify and wires the two it
could. Never a silent omission (§11.4.280).

## "Why is there only ONE instruction block when eight agents were detected?"

Because several agents read the **same** file. `pi`, `opencode`, `kilo`, `kimi`,
`codex` and `qwen` all read `AGENTS.md`; `claude` reads `CLAUDE.md`; `gemini`
reads `GEMINI.md`. A per-platform block would make each run rewrite the other's
text (never idempotent), so the block is identical for every platform and the
first writer wins — the rest report `already-present`.

## "Is my existing MCP server going to be lost?"

No. The merge is surgical: for JSON it replaces only the named server's node (and
preserves key order); for TOML it replaces only that `[mcp_servers.<name>]` table
span, keeping neighbouring tables, blank lines and the comments above them. A
file that is **already invalid** is refused with exit 2 and left untouched — an
operator's broken file is fixed by the operator, never rewritten blind.

## "Does the CodeGraph MCP server write the index while my build is running?"

No — that was the 2026-09-25 incident (~85 min of index work lost to
`database is locked`). Every registered entry launches
`scripts/codegraph/codegraph_mcp_serve.sh`, which always passes `--no-watch`
(no auto-sync ⇒ no write) and `--no-telemetry`. Indexing has exactly one writer:
`scripts/codegraph/codegraph_safe.sh`.

## "Why isn't `~/.claude.json` wired?"

Because it is Claude Code's **entire state file** (OAuth, projects, history).
Re-serialising it through a JSON merge would reformat 100 KB+ of operator state
for one MCP entry. User-scope MCP for Claude Code is delegated to
`claude mcp add --scope user`, which owns that file.

## "Second run reported `installed=0 already=93` — did it do anything?"

It did nothing, which is the point: a re-run is a byte-stable no-op (§11.4.228(D)
idempotent bootstrap). `installed=0 relinked=0` on a second run is the proof.

## "Can I wire only one axis?"

Yes: `--only skills`, `--only mcp,instructions`, `--no-mcp`, `--no-instructions`.
A skipped axis writes nothing at all.

## "How do I know what is actually wired vs merely intended?"

`--status` reads the filesystem (never a previous report) and prints one row per
axis plus the CodeGraph / Lumen / SpecKit readiness of the project. For the two
indexes it names the real verifiers — `scripts/lumen/lumen_verify.sh` (live
golden-query recall) and `scripts/extensions/probe_bridge_layers.sh` — rather
than claiming a file's existence proves the index works.

## Related

- `docs/guides/agent_extensions_installer.md` — the operator guide
- `docs/extensions/EXTENSIONS_CATALOG.md` — catalogue + per-platform matrices
- `docs/scripts/agent_ext_mcp_config.md`, `docs/scripts/codegraph_mcp_serve.md`
