# Agent-extension installer — operator guide

| Field | Value |
| --- | --- |
| Revision | 5 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05 |
| Status | active |
| Authority | §11.4.228 (A)-(D), §11.4.280, §11.4.272, §11.4.201, §11.4.18, §11.4.289 |
| Last verified | 2026-12-05 — installer exercised against `mktemp -d` fixture homes (18 assertions, run 3x identically + 5 paired mutants), and `--list`/`--dry-run`/`--status` against the real host home (read-only) |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Reading the report](#reading-the-report)
- [The ONE link authority (CON-655 — read this before changing any wiring)](#the-one-link-authority-con-655-read-this-before-changing-any-wiring)
- [Edge cases and what the installer does](#edge-cases-and-what-the-installer-does)
- [Wiring a NEW platform (consumer DATA, §11.4.35)](#wiring-a-new-platform-consumer-data-11435)
- [Rolling back](#rolling-back)
- [Internal behaviour](#internal-behaviour)
- [Per-platform wiring (measured 2026-12-05)](#per-platform-wiring-measured-2026-12-05)
  - [Applying it](#applying-it)
  - [Why a platform can be "unsupported" and still useful](#why-a-platform-can-be-unsupported-and-still-useful)
- [The host surface the installer does NOT own (and the gate that says so)](#the-host-surface-the-installer-does-not-own-and-the-gate-that-says-so)
- [Counter semantics in the SUMMARY line (SC-08)](#counter-semantics-in-the-summary-line-sc-08)
- [Related](#related)


## Overview

`scripts/agent_extensions/install_agent_extensions.sh` makes this repository's
extensions (the skills under `skills/`, the Pi extension under
`plugins/pi-constitution/`) **reachable** to every CLI coding agent installed on
the host. Reachability means a symlink from the agent's own extension directory
to the canonical source in this repository — never a copy.

It is the seam §11.4.228(D) requires: detect the platforms that really exist,
wire each one, self-validate, stay idempotent, and report honestly what it could
not do.

## Prerequisites

- bash ≥ 4.2, coreutils (`readlink`, `ln`, `mv`); `git` for project-root
  discovery; `python3` only for `--json`.
- No network, no credentials, no daemon.
- Nothing else: it does not need the agent CLIs to run (it inspects their config
  directories), and it does not need Claude Code's `claude` binary.

## Usage

```bash
# 1. What is on this host, and what can be wired? (writes nothing)
bash scripts/agent_extensions/install_agent_extensions.sh --list

# 2. What WOULD be done? (writes nothing)
bash scripts/agent_extensions/install_agent_extensions.sh --dry-run --non-interactive \
     --project-root /path/to/project

# 3. Do it (project scope: <project>/.pi, .claude, .opencode — never your HOME)
bash scripts/agent_extensions/install_agent_extensions.sh --non-interactive \
     --project-root /path/to/project

# 4. Wire the user scope instead (writes inside ~/.pi/agent, ~/.claude, ~/.opencode)
bash scripts/agent_extensions/install_agent_extensions.sh --scope user --non-interactive

# 5. Opt out
bash scripts/agent_extensions/install_agent_extensions.sh --off
HELIX_AGENT_EXTENSIONS=off bash scripts/agent_extensions/install_agent_extensions.sh

# 6. Guards only, with a narrower guard set
bash scripts/agent_extensions/install_agent_extensions.sh --only hooks --non-interactive \
     --project-root /path/to/project
bash scripts/agent_extensions/install_agent_extensions.sh --guards destructive-paths --non-interactive \
     --project-root /path/to/project
```

Axes: `skills,mcp,instructions,hooks` (`--no-mcp`, `--no-instructions`,
`--no-hooks`, or `--only <list>` to narrow). `--guards default|all|none|<ids>`
selects which PreToolUse guards the hooks axis registers.

It also runs automatically:

- `scripts/setup.sh` → section **2d** (after the post-update hook);
- `scripts/post_update_hook.sh` → **STEP 4g** (on every pull, including a
  no-change pull, because a platform may have been installed since the last one).

Both honour the `AGENT_EXTENSIONS` env: `apply` (default) | `dry-run` | `off`.
`setup.sh --dry-run` forces `dry-run`. `AGENT_EXTENSIONS_STRICT=1` makes a
failure fatal in `setup.sh` (default: a recorded warning).

## Reading the report

One line per decision, TAB separated:

```text
RESULT  <platform>  <extension>  <status>  <detail>
SUMMARY detected=3 installed=24 already=0 relinked=0 unsupported=7 failed=0 mode=apply scope=project
```

| Status | Meaning |
| --- | --- |
| `installed` | the link was created and then re-read and verified |
| `relinked` | an existing link pointed elsewhere; it was replaced and verified |
| `already-present` | the link already pointed at the canonical source — nothing written |
| `would-install` / `would-relink` | `--dry-run` plan |
| `unsupported` | honest refusal: either the extension declares `UNSUPPORTED` for that platform, the platform has no verified wiring directory, or this scope has none for that extension kind |
| `detection-unsupported` | the platform is not installed on this host |
| `failed` | the write or the verify failed, or a foreign file/directory sits at the link path (CONFLICT) — the detail carries the OS/verify message |

Exit codes: `0` pass · `1` failed/conflict · `2` usage, unreadable data, or no
TTY without `--non-interactive` · `4` BLIND (no platform detected — reported,
never a pass).

## The ONE link authority (CON-655 — read this before changing any wiring)

`install_agent_extensions.sh` is the **only** script in this repository that authors agent-extension symlinks.
`scripts/setup.sh`, `scripts/update.sh` and `scripts/post_update_hook.sh` all call it, and
`scripts/install_cli_agent_plugins.sh` **delegates** its `.claude/skills` wiring here (`--platforms claude`) and
then verifies the result read-only on disk. It writes no agent link of its own.

**Why.** Two installers used to write the same links with different target spellings — one relative (portable),
one absolute (host-baked) — and each run flipped the other's work. Because the absolute one ran last, the
host-baked form ended up committed: at CON-655 audit time 24 tracked links (11 `.opencode/skills`, 11
`.pi/skills`, 2 `.pi/extensions`) stored `/home/<operator>/Projects/constitution/...` and resolved nowhere else.

**The rules that follow from it.**

1. **One writer per destination.** A second script that creates a link under a destination declared in
   `platforms.tsv` is refused by gate `CM-TRACKED-SYMLINK-NOT-ABSOLUTE` (checks `TSA-A3`/`TSA-A4`).
2. **Repo-internal links are RELATIVE**, computed by `scripts/portable_symlink_lib.sh` (`hc_want_relative` is the
   single definition of the stored text). A link whose target is inside the repository must never be absolute, and
   must never be tracked as absolute.
3. **Links whose target is OUTSIDE the repository are never tracked** — they are machine-specific by nature. They
   live in a host directory (`~/.pi`, `~/.claude`, `~/.config/opencode`), which no repository contains, and the
   project-scope destination `.claude/` is gitignored so a project link can never be committed either. The
   installer is able to recreate every one of them on demand, which is exactly why they are not shared state
   (§11.4.30 recreatable-content test).
4. **No flip.** The stored text is always what `hc_want_relative` reports, so a second run re-derives the same
   bytes and reports `already-present`. A hand-planted absolute link is repaired to the portable text in one run.
5. **No writing outside the project.** A project-scope agent directory that is itself a symlink escaping the
   project root is `REFUSED` before `mkdir`, so nothing can be created through it.

## Edge cases and what the installer does

| Situation | Behaviour |
| --- | --- |
| Second run | every row `already-present`, zero writes, byte-identical tree (asserted) |
| A link stored with an ABSOLUTE host path | repaired to the portable text in one run; `relinked=1`, then `relinked=0` |
| A project-scope agent dir symlinked OUTSIDE the project | `failed` with `REFUSED`, nothing written (checked before `mkdir`) |
| An explicit `--platforms claude` on a host where Claude is undetected | wired anyway — an explicit list is the caller's declared intent (used by the delegating installer) |
| A hand-made directory where a link belongs | `failed` with `CONFLICT`, the directory is **not** touched, exit 1 |
| A skill link whose target lost `SKILL.md` | `failed` (verify-after-write) |
| A Pi extension link without a `.ts`/`.js` suffix | `failed` — Pi would never discover it |
| Platform installed but no skills/extension dir (Kimi/Qwen/Codex/Gemini/Cursor today) | `unsupported` with the reason; nothing is guessed |
| No agent at all | exit 4 BLIND, `detection-unsupported` per platform |
| stdin not a TTY, no consent flag | exit 2 immediately — never waits |
| `--off` | exit 0, prints `OFF`, writes nothing |
| `--json` without `python3` | a WARN on stderr and TSV output — never fabricated JSON |

## Wiring a NEW platform (consumer DATA, §11.4.35)

1. Verify the mechanism from that platform's own documentation or an existing
   directory on disk — not from memory.
2. Add one row to `scripts/agent_extensions/platforms.tsv` (9 TAB-separated
   fields; the header comment is the schema) with the evidence in field 9.
3. Add/extend that platform's pairs in `scripts/agent_extensions/extensions.tsv`
   (`platform:STATUS` from the §11.4.228(A)(1) closed set).
4. `--list` then `--dry-run` against a fixture home before applying.

Do **not** edit the engine for a layout difference: point
`HELIX_AGENT_PLATFORMS_FILE` at your own table instead.

## Rolling back

Each wired link is a symlink this installer created; removing it restores the
previous state exactly:

```bash
rm -- .claude/skills/<name> .pi/skills/<name> .pi/extensions/pi-constitution.ts
```

A `--remove` mode is deliberately not shipped yet (it would be an unattended
recursive remover; §11.4.287 class). Say so and it becomes a tracked item.

## Internal behaviour

- Sources are resolved as `<installer dir>/../..` — the repository that owns the
  installer, so a §1.1 mutant tree wires its OWN sources.
- Planning, applying and verifying are one pass; the report is built from the
  filesystem state actually observed, never from the plan.
- Detection is `command -v <cli>` OR the existence of a config directory; with
  `--home` (test mode) CLI detection is disabled so a fixture can never be
  polluted by the host's real CLIs.
- Extension declarations that are missing for a skill in the tree produce a
  `WARN declaration-missing` on stderr and the skill is still wired (§11.4.228(B)(3)
  UNCATALOGUED is tracked, not a reason to leave an agent blind).

## Per-platform wiring (measured 2026-12-05)

Four INDEPENDENT axes are wired per detected platform, because a platform
supports any subset of them. Collapsing them into one "mechanism" verdict is what
previously reported five installed agents as unwireable.
| Platform | skills → | MCP config ← | instructions | PreToolUse hooks |
| --- | --- | --- | --- | --- |
| pi | `.pi/skills`, `~/.pi/agent/skills` | `.pi/mcp.json`, `~/.pi/agent/mcp.json` (json) | `AGENTS.md` | UNSUPPORTED (TypeScript extension only) |
| claude | `.claude/skills`, `~/.claude/skills` | `.mcp.json` (json); **user scope delegated** to `claude mcp add --scope user` | `CLAUDE.md` | **SUPPORTED** — `.claude/settings.json` / `~/.claude/settings.json` |
| opencode | `.opencode/skills`, `~/.opencode/skills` | `opencode.json`, `~/.config/opencode/opencode.json` (jsonc) | `AGENTS.md` | UNSUPPORTED (JS plugin module) |
| kilo | `.agents/skills` | `~/.config/kilo/kilo.jsonc` (jsonc) | `AGENTS.md` | UNSUPPORTED (JS plugin module) |
| kimi | `.agents/skills`, `~/.kimi-code/skills` | `~/.kimi-code/config.toml` (toml) | `AGENTS.md` | UNSUPPORTED |
| codex | `.agents/skills`, `~/.codex/skills` | `~/.codex/config.toml` (toml) | `AGENTS.md` | UNSUPPORTED |
| qwen | `.agents/skills` | `~/.qwen/settings.json` (json) | `AGENTS.md` | UNVERIFIED (documented `BeforeTool`, never exercised here → not wired) |
| gemini | — (skills axis UNPROBED, binary absent) | `~/.gemini/settings.json` (json) | `GEMINI.md` | UNVERIFIED (same) |
`.agents/skills` is the cross-agent Agent Skills location: pi's own
`docs/skills.md` names it, and `qwen skills list` was run on this host and
resolved all 954 skills from it.
The MCP entry never launches `codegraph serve --mcp` raw — always
`scripts/codegraph/codegraph_mcp_serve.sh`, which passes `--no-watch` (a watcher
would WRITE the index and collide with `codegraph_safe.sh`) and `--no-telemetry`.
### Applying it
```bash
# project scope: skills + MCP + instruction block inside the project
bash scripts/agent_extensions/install_agent_extensions.sh --project-root "$PWD" --non-interactive
# user scope: the same for the operator's HOME (needed for the MCP-capable
# platforms whose config lives only in $HOME: kimi, codex, qwen, kilo)
bash scripts/agent_extensions/install_agent_extensions.sh --project-root "$PWD" --scope user --non-interactive
# what is actually wired right now, plus CodeGraph/Lumen/SpecKit readiness
bash scripts/agent_extensions/install_agent_extensions.sh --status
# select axes / plan only
bash scripts/agent_extensions/install_agent_extensions.sh --only mcp --dry-run
bash scripts/agent_extensions/install_agent_extensions.sh --no-mcp --no-instructions
```
`--status` reports PRESENCE only (binary on PATH, index/scope/tree present, axes
read back from the filesystem). The real verifiers it names:
`scripts/lumen/lumen_verify.sh` (live golden-query recall) and
`scripts/extensions/probe_bridge_layers.sh` (SpecKit + bridge layers).
### Why a platform can be "unsupported" and still useful
`gemini` is detected but its skills axis is `unsupported` (no binary to probe),
while its MCP and instruction axes are wired. A row saying
`no project-scope MCP config for codex; the user-scope config exists — re-run
with --scope user` is an honest, actionable gap, not a failure: the config
genuinely lives in `$HOME`.
## The host surface the installer does NOT own (and the gate that says so)
The installer can only manage what it can symlink. `~/.pi/agent/extensions/` also
contains files owned by other tools — on this host `rtk.ts` (written by the
`rtk` CLI) and `pi-model-customize.json` (config data for a registered package).
Those are NOT the installer's to touch: symlinking or replacing them breaks their
owner's update path.
So the surface is declared instead of assumed:
| Declaration | What it classifies |
| --- | --- |
| `scripts/agent_extensions/host_pi_extensions.tsv` | every entry of the extension directory: `managed-symlink` (ours) / `external-file` / `external-config-data`, each external row naming its owner and a reason |
| `scripts/agent_extensions/host_pi_packages.tsv` | every `packages` entry of `~/.pi/agent/settings.json`, with an evidenced capability (or `-`) and an implementation role |
| `scripts/agent_extensions/capabilities.tsv` | the capability x platform reachability matrix, with a re-runnable mechanism per `REACHABLE` cell |
The gate `scripts/gates/cm_agent_extension_surface_complete.sh` enforces three
things at once: an UNEXPLAINED entry in the extension directory is a FAIL, a
managed entry that is not a verified symlink to its canonical source is a FAIL,
and two LIVE implementations of one capability are a FAIL (or PENDING, exit 5,
when the duplicate is a recorded decision with a removal ticket — never a pass).
A capability cell that cannot be reached is printed as a `GAP` line, not hidden.
Run it after wiring:
bash scripts/agent_extensions/install_agent_extensions.sh --scope user --non-interactive
bash scripts/gates/cm_agent_extension_surface_complete.sh      # 0 PASS / 1 FAIL / 5 PENDING / 4 BLIND
Full contract: `docs/scripts/cm_agent_extension_surface_complete.md`. Operator
manual: `docs/manuals/agent_extensions_manual.md`. FAQ: `docs/faq/agent_extensions_faq.md`.
## Counter semantics in the SUMMARY line (SC-08)
`record()` keeps five DISJOINT counters, and each moves only in its own arm:
| Counter | Counts | Was |
| --- | --- | --- |
| `installed` | links this run CREATED (or would create, under `--dry-run`) | also counted relinks (SC-08 defect) |
| `relinked` | links this run REWROTE because they pointed elsewhere (or would) | never incremented — always `relinked=0` |
| `already` | links that were already correct | unchanged |
| `unsupported` / `failed` | as named | unchanged |
A run that rewrites a stale link now reports `relinked=1 installed=0`; a no-op run
reports `relinked=0 installed=0`. Proven by
`tests/extensions/test_relinked_counter.sh` and its paired mutation (restores the
pre-fix mapping; killed by the counter's own case).

## Related

- `scripts/agent_extensions/README.md` — engine notes, mechanism table, honest gaps
- `docs/extensions/EXTENSIONS_CATALOG.md` — catalogue + per-platform matrix
- `scripts/install_cli_agent_plugins.sh` — the Claude Code plugin/skill seam (delegated, not duplicated)
- `scripts/label-sync/adapters/install_adapters.sh` — the per-agent CONFIG-file seam (hooks), a different class
- Mandates: §11.4.228, §11.4.280, §11.4.272, §11.4.201, §11.4.289
