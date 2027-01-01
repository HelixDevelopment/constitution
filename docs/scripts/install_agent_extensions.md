# install_agent_extensions.sh — wire this repository's extensions into every agent on the host

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-05 |
| Last modified | 2026-12-23T11:00:00Z (revision 4: leaf-file containment refusal documented); 2026-12-05T19:09:55Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [The DECLARED Pi package set (§11.4.304)](#the-declared-pi-package-set-114304)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)
- [The SUMMARY counters (SC-08)](#the-summary-counters-sc-08)
- [What the installer does NOT manage](#what-the-installer-does-not-manage)

## Overview

The ONE idempotent seam that makes this repository's extensions REACHABLE to every CLI coding agent installed on
the host (§11.4.228(D), §11.4.272, §11.4.164). It closes the "source-present, runtime-absent" gap: extensions that
exist in the tree but were never wired into any platform.

**This script is the ONE link authority (CON-655, audit findings SC-01/SC-10).** Exactly one script in this
repository writers agent-extension symlinks: this one. Every entry point ends up here — `scripts/setup.sh`,
`scripts/update.sh` and `scripts/post_update_hook.sh` all call it — and the other CLI-agent installer,
`scripts/install_cli_agent_plugins.sh`, DELEGATES its `.claude/skills` wiring to this script instead of writing the
same destinations itself. Gate `CM-TRACKED-SYMLINK-NOT-ABSOLUTE` fails if a second writer appears, if this one
stops going through the shared link mechanism, or if a re-run of either installer changes any stored link target.

Why the rule exists: two installers used to write the SAME links with different target spellings — one relative,
one absolute — so each run flipped the other's work. Every constitution pull produced a spurious diff and the
absolute (host-baked) form ended up committed to this repository in 24 tracked links.

## Prerequisites

`bash`. `python3` is optional — the TSV report always works, and the JSON form is emitted only when `python3` is
present (it never fabricates JSON without it). `scripts/portable_symlink_lib.sh` is REQUIRED: if it is missing the
script exits 2 rather than falling back to `ln -s` (an absolute fallback is the defect this script exists to
prevent).

## Usage examples

```bash
# plan only: write nothing, report what would happen (the default posture)
bash scripts/agent_extensions/install_agent_extensions.sh --dry-run

# wire the project scope, consent already given
bash scripts/agent_extensions/install_agent_extensions.sh --scope project --yes

# wire the user scope (installs into each platform's own config/home dir)
bash scripts/agent_extensions/install_agent_extensions.sh --scope user --yes

# wire ONE declared extension only (used by install_cli_agent_plugins.sh --skill)
bash scripts/agent_extensions/install_agent_extensions.sh --platforms claude --only-ext constitution --yes

# do nothing at all (exit 0) — for CI contexts that must not touch configs
bash scripts/agent_extensions/install_agent_extensions.sh --off
```

## Edge cases

- **It refuses to clobber a real file.** If a target path exists and is a regular file rather than a symlink, the
  row is reported `failed` with a `CONFLICT:` reason. This is deliberate: a real file may be a hand-maintained
  variant, and silently replacing it would destroy work. Convert it to a symlink yourself, then re-run.
- **Idempotent, by BYTE comparison.** The stored text is always exactly what `hc_want_relative` reports, so a
  second run re-derives the same bytes and reports `already-present`; only genuine drift is `relinked`. A link
  whose stored text is an absolute host path (the historical defect) is repaired to the portable text in ONE run
  and is stable after that.
- **A host-baked absolute link is never written for a repo-internal target.** Relative targets are computed by
  `scripts/portable_symlink_lib.sh`. Its ABSOLUTE fallback exists only for two paths that share no filesystem root
  (for example user scope writing into `$HOME` from a repository on another volume) — such a link lives outside
  any repository and is therefore never tracked.
- **Project scope refuses to write outside the project.** If an agent directory (`.claude`, `.pi`, `.opencode`) is
  itself a symlink escaping the project root, the row is `failed` with a `REFUSED:` reason and nothing is written
  (checked before `mkdir`, so nothing can be created through the link).
  The same refusal covers the files the MCP, instructions and hooks axes write (`.mcp.json`, `AGENTS.md`,
  `CLAUDE.md`, `.claude/settings.json` and the like): a target whose directory resolves outside the project, or
  that is itself a symlink (live or dangling) resolving outside it, is `failed` with a `REFUSED:` reason and the
  outside file is not touched. A project whose `CLAUDE.md` links outside its root therefore gets a failed row and a
  non-zero exit; a link that stays inside the project (`CLAUDE.md -> AGENTS.md`) is written through as before.
  `--dry-run` does not run this check and may still report `would-install` for such a target; it writes nothing.
- **An explicit `--platforms a,b` is the caller's declared intent** and is wired even when detection of that
  platform is inconclusive — the delegating installer knows which agent it is wiring. Detection remains the gate
  for the default `auto` sweep, where an unpopulated `--home` must read BLIND rather than clean.
- **A platform with no verified mechanism is `unsupported` with a reason**, never silently skipped and never
  reported as success.
- **Non-TTY without `--yes` is an error, not a prompt** — it will not hang a CI job.
- **`--only-ext` naming nothing is a usage error (exit 2)**, never a silent empty success.

## Internal behaviour

Detection comes from each platform's own config directories (`platforms.tsv` is DATA, not a hardcoded list); the
per-extension compatibility comes from `extensions.tsv` (§11.4.228(A) closed vocabulary). Links are created to a
SINGLE canonical source in this repository — symlink by reference, never a divergent copy (§11.4.28, §11.4.177).

Every write goes through `hc_ln_relative` (`scripts/portable_symlink_lib.sh`) and is verified after the write by
`verify_link`, which compares the STORED text with `hc_want_relative` — so "correct" is one definition, shared
with the gate and with the delegating installer.

## The DECLARED Pi package set (§11.4.304)

Beyond the symlink axes, this installer delegates ONE further step: the Pi
`packages` array in `<home>/.pi/agent/settings.json` is a config seam owned by the
pi CLI, so the installer does not edit it (the "no config files" invariant below
stays true) — it calls
`scripts/agent_extensions/install_pi_required_packages.sh`, which detects what the
declared set is missing, installs it through `pi install`, and re-verifies BOTH
surfaces (`settings.json` **and** `pi list`).

Why it runs on every pass: a missing package degrades **silently**. The named
instance is the working spinner — pi redraws the whole transcript 12×/s while the
agent works (~40% of a CPU core fullscreen, ~18% regular, versus 4–6% without it),
so a long session looks STUCK instead of busy.

`PI-PKG` lines carry the sub-installer's report; a `RESULT … installed` line means
drift was found and repaired, and a `VERDICT:SKIP` line means a declared group is
still unsatisfied and prints the one command that fixes it. Neither is fatal: a
failed fetch is a recorded SKIP (§11.4.3), never a failure of this installer. With
`--dry-run` the sub-installer runs in `--check` mode and writes nothing, and with no
`pi` CLI on the host it reports `unsupported` per row (the requirement is latent
there, §11.4.96).

## Related scripts

- `scripts/agent_extensions/extensions.tsv` — the per-extension compatibility declarations.
- `scripts/agent_extensions/platforms.tsv` — the platform detection table.
- `scripts/portable_symlink_lib.sh` — the ONE relative-link mechanism (`hc_relpath`, `hc_want_relative`,
  `hc_ln_relative`).
- `scripts/install_cli_agent_plugins.sh` — delegates `.claude/skills` here; creates no link itself.
- `scripts/gates/cm_tracked_symlink_not_absolute.sh` — the gate that keeps this the ONLY writer.
- `docs/extensions/EXTENSIONS_CATALOG.md` — the catalogue with provenance and the compatibility matrix.

## Last verified

2026-12-05 — project scope: `installed=35 already=0 failed=0`; user scope: `installed=2 already=33 failed=0`
after converting two real files to symlinks. Both `pi-constitution.ts` and `pi-jev-gate.ts` confirmed as symlinks
into `plugins/`.

## The SUMMARY counters (SC-08)
Five DISJOINT counters; each moves only in its own arm of `record()`:
| Counter | Counts |
| --- | --- |
| `installed` | links this run CREATED (or would create, under `--dry-run`) |
| `relinked` | links this run REWROTE because they pointed elsewhere (or would) |
| `already` | links that were already correct |
| `unsupported` / `failed` | as named |
Before 2026-12-05 a `relinked` result was folded into `installed` and `N_RELINKED`
was never incremented, so `relinked=` was structurally pinned at 0 (audit SC-08) —
a metric that cannot move is not evidence. `tests/extensions/test_relinked_counter.sh`
proves the counter moves on a forced relink (`relinked=1 installed=0`) and returns to
0 on a no-op; its paired mutation restores the pre-fix mapping and is killed.
## What the installer does NOT manage
`~/.pi/agent/extensions/` also holds files owned by other tools (on the build host
`rtk.ts`, written by the `rtk` CLI, and `pi-model-customize.json`, config data for a
registered package). Those are declared `external-file` / `external-config-data` in
`scripts/agent_extensions/host_pi_extensions.tsv` and are never symlinked or
overwritten here. The gate that enforces that every entry is either managed or
declared is `docs/scripts/cm_agent_extension_surface_complete.md`; the operator
reference is `docs/manuals/agent_extensions_manual.md`.
2026-12-05 — project scope on a fresh checkout: `relinked=24 installed=12 already=0 failed=0`, then
`already=36 relinked=0` on the second run (the ping-pong is gone).
`tests/extensions/test_link_authority.sh` 8/8 PASS, `tests/extensions/test_install_agent_extensions.sh` 12/12 PASS,
`scripts/gates/cm_tracked_symlink_not_absolute.sh` 9/9 PASS, and its paired mutation test kills 8/8 mutants.
