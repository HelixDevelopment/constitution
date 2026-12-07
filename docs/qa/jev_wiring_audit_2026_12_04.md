# Jev decision-layer wiring audit — every agent platform on this host

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:48:05Z |
| Status | active |

## Table of contents

- [1. Per-platform table](#1-per-platform-table)
  - [Audit-trail facts that change the picture](#audit-trail-facts-that-change-the-picture)
- [2. Does anything actually call the Jev API today?](#2-does-anything-actually-call-the-jev-api-today)
- [3. Honest coverage gaps (§11.4.280 — per platform)](#3-honest-coverage-gaps-114280-per-platform)
- [4. Shortest list of what must be DONE, per platform](#4-shortest-list-of-what-must-be-done-per-platform)
- [5. Explicit UNCONFIRMED list (never guessed)](#5-explicit-unconfirmed-list-never-guessed)

**Scope:** read-only audit, CON-643, operator report *"Decision model(s) MUST BE used during regular development from all coding agents! Claude Code, Pi, OpenCode, and any other!"*
**Method:** config reads, on-disk existence/executable checks, and aggregation of the gate's own evidence log (~/.local/state/jev/decisions.jsonl, 208,656 records, 0 unparseable). No config was changed, nothing was installed, no credential value is reproduced here.

**Mechanism under audit.** The Jev decision layer is a PreToolUse-class gate: `jev-gate.sh` (23,652 B, mode 775) posts `POST $JEV_BASE_URL/v1/systemone` and returns allow/ask/deny. Two sha256-identical copies are registered across trees; both are executable:

- `/home/milosvasic/Projects/claude_toolkit/scripts/jev-gate.sh`
- `/home/milosvasic/.local/share/claude-multi-account/jev/jev-gate.sh`
- shared helper: `/home/milosvasic/.local/share/helix/claude_toolkit/scripts/jev_mcp.py` (30,513 B, 775)

---

## 1. Per-platform table

| Platform | Mechanism available | Registered? | Points at a real executable script? | Would it FIRE on a tool call? | Mode | Calls Jev? |
| --- | --- | --- | --- | --- | --- | --- |
| **Claude Code** (`~/.claude`) | PreToolUse hook | **YES** — `~/.claude/settings.json` hooks.PreToolUse matcher `*`: `JEV_BASE_URL=https://api.typesafe.ai JEV_KEY_VAR=TYPESAFE_API_KEY JEV_MODE=shadow JEV_MODEL=jev-latest JEV_AGENT=claude bash .../claude_toolkit/scripts/jev-gate.sh` | YES (775) | **FIRES** — 159 records `agent=claude`, 2026-10-29 20:40 → 2026-10-30 08:36 only; **silent since** (UNCONFIRMED why: tree unused vs. hook error) | `shadow` (inline env + `~/.config/jev/env`) | Yes, historically |
| **Claude Code shared / provider fleet** (`~/.claude-shared` + 75 sibling trees) | PreToolUse hook | **YES in 76 trees** — e.g. `~/.claude-shared/settings.json` matcher `Bash\|Agent\|Task` → `.../claude-multi-account/jev/jev-gate.sh` (no `JEV_AGENT`, no `JEV_BASE_URL`) | YES (775, identical sha256) | **FIRES** — 204,856 records `agent=unknown`, 2026-10-29 → **2026-12-04 17:44** (current traffic) | `shadow` | Yes, but **85 % fail-open** (see §2) |
| **Claude Code MCP `jev`** | MCP server | YES — `~/.claude/.mcp.json` and `~/.claude-shared/.mcp.json`: `mcpServers.jev` = `python3 .../jev_mcp.py` | YES | Only when the model *chooses* to call the tool — **never a gate** | n/a | UNCONFIRMED (no per-tool call telemetry) |
| **Pi** (`~/.pi/agent`) | Extension `pi.on("tool_call")` (proven live by `~/.pi/agent/extensions/pi-constitution.ts:464`) + MCP (`~/.pi/agent/mcp.json`) | **NO** — `settings.json` has no hooks block; `mcp.json` servers = `["ory-lumen"]` only; `extensions/` = `pi-constitution.ts`, `pi-model-customize.json`, `rtk.ts` — **zero jev references** | n/a | **WOULD NEVER FIRE** | none | **NO — zero records attributable to Pi** |
| **OpenCode** | Plugin `tool.execute.before` + MCP | **YES** — `~/.config/opencode/opencode.json`: `plugin: ["file:///home/milosvasic/.config/opencode/plugins/jev-gate.js", ...]` and `mcp.jev` = `python3 ~/.local/share/helix/claude_toolkit/scripts/jev_mcp.py` | YES (plugin 15,400 B; exports `JevGate` / `"tool.execute.before"`) | **Ambiguous** — 1 record total (`agent=opencode`, 2026-10-26 16:39). Registered and loadable, but **1 hit in 6 weeks** | `shadow` twice over: `~/.config/jev/env` says shadow **and** hosted endpoints are clamped to shadow by design | **Effectively NO** |
| **Kimi Code** | `config.toml [[hooks]]` | **NO today** — no `~/.kimi`, no `~/.config/kimi`; `kimi-config.lock` orphaned (2026-10-23) | n/a | Would not fire (absent) | n/a | Was: 3,639 records 2026-11-19 → 2026-11-23 |
| **Codex** | MCP only (`~/.codex/config.toml`: `[mcp_servers.codegraph]`, `[mcp_servers.headroom]`) | **NO** (0 jev refs) | n/a | Would not fire | none | NO |
| **Gemini CLI** | MCP only (`~/.gemini/settings.json` top keys = `["mcpServers"]`) | **NO** (0 jev refs) | n/a | Would not fire | none | NO |
| **Qwen Code** | MCP + `permissions` (`~/.qwen/settings.json`) | **NO** (0 jev refs) | n/a | Would not fire | none | NO |
| **Cursor** | MCP (`~/.cursor/mcp.json`) | **NO** (0 jev refs) | n/a | Would not fire | none | NO |

### Audit-trail facts that change the picture

1. **`jev-status.sh` line "Wiring: claude=true" is a text grep, not a firing test.** It enumerates 76+ trees because a `jev-gate.sh` string appears in each `settings.json`. It cannot see that Pi has none, that OpenCode fired once, or that the firing path is failing.
2. **98 % of the evidence is unattributed.** 204,856 of 208,656 records carry `"agent":"unknown"` because the two hook trees that actually fire set no `JEV_AGENT` and the Claude payload has no `agent` field (`jev-gate.sh:130-131`). The layer works but cannot say *who* it worked for — which is exactly how "it's wired for everyone" survived unchallenged.
3. **8 records ever ran in `enforce`** (all 2026-10-31, `agent=unknown`, all `fallback:"unreachable"`). Everything else is shadow. Enforcement has effectively never run.

---

## 2. Does anything actually call the Jev API today?

Yes — and it is **mostly failing open**:

| Endpoint id | Requests | Real answers (no fallback) | Last genuine decision |
| --- | --- | --- | --- |
| `jev-openrouter` | 177,853 | **159** | 2026-10-30 08:36 |
| `jev-typesafe` | 26,028 | **25,948** | **2026-12-02 07:26** |
| `api.typesafe.ai` | 3,587 | 3,587 | 2026-11-23 19:24 |
| `none` | 1,133 | 0 | — |
| `unknown` | 55 | 0 | — |

Global fallback distribution: `endpoint_error` **177,439 (85 %)**, no-fallback 29,694 (14 %), `timeout` 1,513, `unreachable` 10.

Root cause, stated as measured fact and not inference: `~/.local/state/jev/credits-cache.json` reports the OpenRouter account as **`"exhausted": true` (20.0 credits, 20.20000642 used, remaining −0.2)**, and `endpoint-health.json` records `jev-openrouter` reason `out_of_credits`. The currently firing hook tree (`.claude-shared`) sets no `JEV_BASE_URL`, so endpoint detection resolves to the **exhausted OpenRouter endpoint** every time, while the **working TypeSafe endpoint** (`jev-typesafe`, 25,948/26,028 successful) sits unused. The last successful decision is 2026-12-02 07:26; every record since (2026-12-02 → 2026-12-04 17:44) is `endpoint_error`.

Grep result for the endpoint and key **variable name** (never the value): `/v1/systemone` appears in `jev-gate.sh`, `jev_mcp.py`, `jev-gate.js` and `submodules/claude_toolkit/scripts/providers/jev.json`; key variables resolved by name only — `TYPESAFE_API_KEY`, `OPENROUTER_API_KEY`, `LLMCTL_API_KEY`, `JEV_KEY_VAR`.

**Honest observation (§11.4.6):** because every recent decision is a fail-open `allow` with `risky_p: 0` and no answer, the decision layer is currently **decoration that costs 2 s of latency per tool call** — it neither decides nor blocks. Calling this "in use" would be a §11.4 PASS-bluff at the orchestration layer.

---

## 3. Honest coverage gaps (§11.4.280 — per platform)

| Platform | Call classes it CANNOT intercept |
| --- | --- |
| Claude Code | Nothing tool-mediated is missed (matcher `*`). **Cannot** intercept: the model's own reasoning/generative tokens (§11.4.284 boundary — the decision stage precedes, it does not sit inside the LLM), or direct provider calls made **outside** a tool (none exist in this harness). |
| Pi | **Everything.** With no registration, 100 % of call classes are ungated: `bash`, `write`, `edit`, agent dispatch, MCP tools. `~/.pi/jev-package.md` itself states the gap ("free-form tool invocations are not gated") — accurate, and still unaddressed. |
| OpenCode | The plugin's own header documents it: **`tool.execute.before` does NOT intercept MCP tool calls.** So every `mcp.*` invocation (github, shell, filesystem, postgres, `jev` itself) bypasses the gate. |
| Kimi / Codex / Gemini / Qwen / Cursor | **100 % ungated** — no hook, no plugin, no MCP registration. |
| All platforms | Latent, unavoidable: a decision is made on the *shape* of the call, not its effect (§11.4.279 boundary); a tool that passes the gate can still damage when executed. |

---

## 4. Shortest list of what must be DONE, per platform

**Blocker first (all platforms benefit):** point the firing hook at a **working** endpoint. `jev-openrouter` is out of credits; `jev-typesafe` answers. Either set `JEV_BASE_URL=https://api.typesafe.ai` + `JEV_KEY_VAR=TYPESAFE_API_KEY` on every firing hook tree, or make detection skip endpoints failing `endpoint-health.json`. Until this is fixed, wiring more platforms only multiplies fail-opens.

1. **Claude Code** — already registered and firing. Actions: (a) fix the endpoint (above); (b) add `JEV_AGENT=claude` to the `.claude-shared` and provider-tree hooks so records stop saying `agent=unknown`; (c) confirm whether `~/.claude` itself is still a live config (its records stop 2026-10-30).
2. **Pi** — (a) add `"jev"` to `~/.pi/agent/mcp.json` (MCP gives on-demand decisions only); (b) **the real fix**: a Pi extension registering `pi.on("tool_call")` that shells the same `jev-gate.sh` payload contract — the mechanism is proven present at `pi-constitution.ts:464`; (c) keep the honest gap statement until (b) lands.
3. **OpenCode** — plugin is already registered and loadable. Actions: (a) fix the endpoint; (b) document/accept the MCP-tool coverage gap or add a wrapper; (c) explain the 1-hit-in-6-weeks — either OpenCode is unused or the plugin throws at load (UNCONFIRMED).
4. **Kimi / Codex / Gemini / Qwen / Cursor** — each needs its native seam before any claim: Kimi `config.toml [[hooks]]`; Codex/Gemini/Qwen/Cursor have no pre-tool hook wired today (MCP registration is the only available path, and MCP is model-invoked, not a gate). Do not claim coverage without a captured fire.
5. **Security defect found in passing (§11.4.10)** — `~/.config/opencode/opencode.json` `mcp.jev.environment` carries **plaintext API credentials inline in a tracked-style config**, and `~/.claude/.mcp.json` / `~/.claude-shared/.mcp.json` carry the same four keys. Values are not reproduced here; they must be rotated and moved to `api_keys.sh` variable-name references.

---

## 5. Explicit UNCONFIRMED list (never guessed)

- Why `~/.claude`'s own hook has produced no records since 2026-10-30 08:36 (tree unused vs. hook failing).
- Whether OpenCode's `jev-gate.js` currently loads without error (only 1 evidence record exists; no plugin-load log was inspected).
- Whether any model actually invokes the `jev` MCP tool on Claude Code or OpenCode (no per-tool MCP telemetry).
- Which of the 76 registered Claude trees are live configs versus dormant backups (`CLAUDE_CONFIG_DIR` per session was not enumerable read-only).
- Whether Kimi is installed on this host under a path not searched (`~/.kimi`, `~/.config/kimi` both absent).
- Whether the constitution repo's `scripts/jev/bootstrap.sh` has ever been run for Pi (no `jev-detection.json` exists in the project root, consistent with never).

**Verdict.** The decision layer is **registered on Claude Code (76 trees, firing) and OpenCode (registered, ~never fires)**, and is **completely absent on Pi, Kimi, Codex, Gemini, Qwen and Cursor**. It is in **shadow** everywhere, **enforcement has run 8 times ever**, and the currently firing path is **85 % fail-open because it routes to an exhausted OpenRouter account while a healthy TypeSafe endpoint is available**. The operator's report is correct: only one platform genuinely uses the decision layer, and even there it has not made a real decision since 2026-12-02 07:26.
