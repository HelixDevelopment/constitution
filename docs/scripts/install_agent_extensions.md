# install_agent_extensions.sh — wire this repository's extensions into every agent on the host

**Revision:** 2
**Last modified:** 2026-12-05T01:08:36Z

## Overview

The ONE idempotent seam that makes this repository's extensions REACHABLE to every CLI coding agent installed on
the host (§11.4.228(D), §11.4.272, §11.4.164). It closes the "source-present, runtime-absent" gap: extensions that
exist in the tree but were never wired into any platform.

## Prerequisites

`bash`. `python3` is optional — the TSV report always works, and the JSON form is emitted only when `python3` is
present (it never fabricates JSON without it).

## Usage examples

```bash
# plan only: write nothing, report what would happen (the default posture)
bash scripts/agent_extensions/install_agent_extensions.sh --dry-run

# wire the project scope, consent already given
bash scripts/agent_extensions/install_agent_extensions.sh --scope project --yes

# wire the user scope (installs into each platform's own config/home dir)
bash scripts/agent_extensions/install_agent_extensions.sh --scope user --yes

# do nothing at all (exit 0) — for CI contexts that must not touch configs
bash scripts/agent_extensions/install_agent_extensions.sh --off
```

## Edge cases

- **It refuses to clobber a real file.** If a target path exists and is a regular file rather than a symlink, the
  row is reported `failed` with a `CONFLICT:` reason. This is deliberate: a real file may be a hand-maintained
  variant, and silently replacing it would destroy work. Convert it to a symlink yourself, then re-run.
- **Idempotent.** A second run reports `already-present` and changes nothing; only genuine drift is `relinked`.
- **A platform with no verified mechanism is `unsupported` with a reason**, never silently skipped and never
  reported as success.
- **Non-TTY without `--yes` is an error, not a prompt** — it will not hang a CI job.

## Internal behaviour

Detection comes from each platform's own config directories (`platforms.tsv` is DATA, not a hardcoded list); the
per-extension compatibility comes from `extensions.tsv` (§11.4.228(A) closed vocabulary). Links are created to a
SINGLE canonical source in this repository — symlink by reference, never a divergent copy (§11.4.28, §11.4.177).

## Related scripts

- `scripts/agent_extensions/extensions.tsv` — the per-extension compatibility declarations.
- `scripts/agent_extensions/platforms.tsv` — the platform detection table.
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
