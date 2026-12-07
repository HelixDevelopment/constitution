# `scripts/post_update_hook.sh`

| Field | Value |
| --- | --- |
| Revision | 11 |
| Created | 2026-07-15 |
| Last modified | 2026-12-04T23:12:56Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Two defects fixed on 2026-07-15 (both silently disabled this seam)](#two-defects-fixed-on-2026-07-15-both-silently-disabled-this-seam)
- [Related](#related)

**Authority:** §11.4.164 (post-update auto-propagation) · §11.4.140 (action directives) · §11.4.28 / §11.4.80 (inherit by reference)

## Overview

The §11.4.164 auto-propagation seam. After a `git pull` / `git submodule update`
brings new constitution content into a consuming project, this script detects
what changed and installs it — skills, MCP configs, git hooks, and (new) the
CLI-agent **action directives**: the Claude Code `helix` plugin, the per-agent
slash commands, and the Agent Skills.

It is what makes "a new directive is live out of the box" true rather than
aspirational.

## Prerequisites

- The constitution submodule is checked out inside the project.
- `git` (to diff the update), `bash` 4.4+.
- Optional: `jq` (MCP config merge), `claude` CLI (plugin install — its absence
  is reported honestly, never faked).

## Usage

```bash
# From the consuming project root — the normal invocation:
bash constitution/scripts/post_update_hook.sh

# Explicit paths (CI, or a non-standard layout):
CONST_DIR=/path/to/constitution PROJECT_ROOT=/path/to/project \
  bash constitution/scripts/post_update_hook.sh
```

It is also invoked automatically by `scripts/hooks/post-merge`.

## Internal behaviour

1. **Detect** — diffs `ORIG_HEAD..HEAD` (falls back to `HEAD~1`) inside the
   constitution and classifies each changed path into: `skills/*`, `mcp/*.json`,
   `scripts/hooks/*`, `actions/*` · `plugins/*` · `.claude-plugin/*`, `scripts/*.sh`.
2. **Install skills** — symlinks each changed skill into the project.
3. **Merge MCP configs** — `jq`-merges into `<project>/.mcp.json`.
4. **Install git hooks** — copies into `<project>/.git/hooks/`.
5. **STEP 4b — wire action directives** — when anything under `actions/`,
   `plugins/`, `.claude-plugin/`, or `skills/` changed, runs
   `scripts/install_cli_agent_plugins.sh`, which regenerates every agent's slash
   commands from the registry, links the skills into `.claude/skills/`, wires the
   `UserPromptSubmit` prefix hook, and installs the `helix` plugin.
6. **Validate** — `chmod +x` + `bash -n` every touched script.
7. **Report** — a summary, plus a non-zero exit if any error was collected.

Three steps run on **every** pull, changed files or not, so a consumer that never had the feature learns about it on
its next pull:

- **STEP 4g** — cross-agent extension wiring (`scripts/agent_extensions/install_agent_extensions.sh`, §11.4.228(D)):
  symlinks the constitution's skills and the Pi extension from their single canonical source into every agent platform
  detected on the host (project scope only), verifies every link after the write, and reports
  `installed`/`already-present`/`unsupported`/`detection-unsupported`/`failed`. Idempotent, so a no-change pull costs a
  stat per (extension × platform). Gated by `AGENT_EXTENSIONS` (`apply` default, `dry-run`, `off`); a failure and the
  BLIND case (no platform detected, exit 4) become WARNINGS in the summary, never a silent pass.

- **STEP 5b** — the hub-structure gates and the §11.4.31 manifest gate (`cm_*` under `scripts/gates/`).
- **STEP 5c** — `scripts/sync/sync_all_upstreams.sh --check`, read-only; gated by `CONSTITUTION_SYNC_CHECK`
  (`offline` default, `fetch`, `off`).
- **STEP 5d — DeepWiki badge sync** (`sync_deepwiki_badge`) — runs `scripts/deepwiki/deepwiki.sh sync --root
  <project>`, which writes **one** README badge line and only after a **verified** positive. Gated by
  `DEEPWIKI_BADGE_SYNC`:

  | Value | Network | README write | Notes |
  | --- | --- | --- | --- |
  | `offline` (**default**) | no | no | passes `--offline`; the engine answers `SKIP reason=feature_disabled_by_config` |
  | `dry-run` | yes | no | passes `--dry-run`; the engine answers `DRY-RUN` |
  | `apply` | yes | after a verified positive | the only mode that changes a document |
  | `off` | no | no | the engine is not started at all |

  An unknown value is treated as `offline` (never `apply`) with a WARNING. The step **never fails the hook**: the
  engine's `sync` exits `0` on every verdict, an unexpected non-zero exit is a WARNING, and
  `CANNOT-DETERMINE`/`SKIP`/`DEFERRED` are INFO lines — so a third-party outage can never break a consumer's pull
  (§11.4.201(1)). A missing `scripts/deepwiki/` (an older constitution revision) is an honest SKIP. Details and the
  periodic-timer registration: `docs/guides/deepwiki_badge.md`.

  Tested by `tests/deepwiki/test_deepwiki_hook_wiring.sh` (8 cases, loopback fakes, no real network) and its paired
  §1.1 mutation `tests/deepwiki/mutation_test_deepwiki_hook_wiring.sh` (3 mutants, all killed).

Idempotent: safe to re-run.

## Edge cases

- **Not the constitution root** → the script **aborts loudly** (it checks for
  `Constitution.md` + `scripts/`). It will never silently propagate nothing.
- **`ORIG_HEAD` unset** → falls back to `HEAD~1` and warns; deeper changes may be
  missed.
- **A real directory already sits where a skill symlink would go** → left
  **untouched** with a warning. The script never deletes a directory it did not
  create (§9.2 / §11.4.122).
- **`claude` CLI absent** → the plugin is not installed; the exact one-time
  commands are printed. Every other agent is still wired.
- **`jq` absent** → MCP configs are not merged; a warning names the file to merge
  by hand.
- **DeepWiki unreachable, or the project root is not a git worktree** → STEP 5d reports
  `CANNOT-DETERMINE` (or `SKIP`) and the hook still exits 0; no badge is written and an
  existing one is never removed.
- **`scripts/deepwiki/` absent** (an older constitution revision) → STEP 5d SKIPs
  honestly instead of failing.

## Two defects fixed on 2026-07-15 (both silently disabled this seam)

1. **Pipeline subshell.** `detect_changes()` fed its classification loop with
   `echo "$x" | while read ...`, so every `ARR+=(...)` ran in a **subshell** and
   was discarded. The caller always saw empty arrays → *"No relevant changes
   detected"* → **nothing was ever installed**. Fixed with process substitution
   (`done < <(printf '%s\n' "$changed_files")`).
2. **`CONST_DIR` off-by-one.** The default was `$SCRIPT_DIR/../..`, which resolves
   to the **parent project root**, not the constitution. `git diff` therefore ran
   against the parent repo, whose paths look like `constitution/skills/…` and match
   **none** of the classifiers → again, silent no-op. Because
   `scripts/hooks/post-merge` never exports `CONST_DIR`, **every real pull hit
   this.** Fixed to `$SCRIPT_DIR/..`, plus a fail-closed assertion.

Both are permanently guarded by `tests/test_cli_agent_plugins.sh` (cases `C5b`,
`C5c`, `C5e`, `C5f`).

## Related

- `docs/guides/deepwiki_badge.md` — the DeepWiki badge this hook's STEP 5d maintains.
- `scripts/install_cli_agent_plugins.sh` — the installer this seam calls
  ([guide](install_cli_agent_plugins.md))
- `scripts/generate_agent_prefix_commands.sh` — the command generator
  ([guide](generate_agent_prefix_commands.md))
- `scripts/hooks/post-merge` — the git hook that invokes this script
- `docs/actions/ADMIN_MANUAL.md` — the operator-facing wiring manual

**Last verified:** 2026-07-15 (16/16 hermetic cases green; gate
`CM-CLI-AGENT-PLUGINS-WIRED` 9/9).

**STEP 5d last verified:** 2026-12-04 — `tests/deepwiki/test_deepwiki_hook_wiring.sh` `PASS 8/8` (indexed writes ·
not-indexed withholds · CANNOT-DETERMINE does not fail the hook · offline makes 0 connections while the dry-run
control needle reaches the same listener · second run byte-identical · `off` runs nothing · engine-absent SKIP ·
non-git root CANNOT-DETERMINE) and `tests/deepwiki/mutation_test_deepwiki_hook_wiring.sh` `PASS` (3/3 mutants
killed, control green). `bash -n scripts/post_update_hook.sh` clean; shellcheck output unchanged from before the step
was added.
