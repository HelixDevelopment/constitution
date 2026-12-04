# install_agent_extensions.sh — wire this repository's extensions into every agent on the host

**Revision:** 1
**Last modified:** 2026-12-05T01:00:00Z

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
