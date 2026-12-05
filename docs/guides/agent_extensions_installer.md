# Agent-extension installer — operator guide

| Field | Value |
|---|---|
| Revision | 3 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05 |
| Status | active |
| Authority | §11.4.228 (A)-(D), §11.4.280, §11.4.272, §11.4.201, §11.4.18, §11.4.289 |
| Last verified | 2026-12-04 — installer exercised against `mktemp -d` fixture homes (12 assertions + 3 paired mutants), and `--list`/`--dry-run` against the real host home (read-only) |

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
```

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
|---|---|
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
|---|---|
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

## Related

- `scripts/agent_extensions/README.md` — engine notes, mechanism table, honest gaps
- `docs/extensions/EXTENSIONS_CATALOG.md` — catalogue + per-platform matrix
- `scripts/install_cli_agent_plugins.sh` — the Claude Code plugin/skill seam (delegated, not duplicated)
- `scripts/label-sync/adapters/install_adapters.sh` — the per-agent CONFIG-file seam (hooks), a different class
- Mandates: §11.4.228, §11.4.280, §11.4.272, §11.4.201, §11.4.289
