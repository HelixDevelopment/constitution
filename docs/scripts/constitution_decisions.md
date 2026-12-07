# constitution_decisions.sh — decisions wizard for the Jev decision layer and other decision models

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:22:00Z |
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

The shell entry point of the decisions wizard. It records decision-model choices as **local project
overrides that inherit from the constitution**, in `<project>/.constitution/decisions.yml` plus a
marker-delimited block in the project's `CLAUDE.md` / `AGENTS.md` / `GEMINI.md` / `QWEN.md` — only the
files that exist. A locked constitution rule can only be **kept or tightened**; a weakening override is
refused.

## Prerequisites

`bash`, `python3`, **`PyYAML`** (checked up front — see the exit-code note below), and a git repository
root that holds or names an inherited constitution. An interactive terminal for the wizard; the
non-interactive flags exist for automation.

## Usage examples

```bash
bash scripts/decisions/constitution_decisions.sh --show
bash scripts/decisions/constitution_decisions.sh --show --json
bash scripts/decisions/constitution_decisions.sh --check
bash scripts/decisions/constitution_decisions.sh --set mode=shadow --set consent.agents=claude
bash scripts/decisions/constitution_decisions.sh --plan --probe
bash scripts/decisions/constitution_decisions.sh --export - --force-export
bash scripts/decisions/constitution_decisions.sh --project-root . --non-interactive
```

With no action flag on a TTY it asks every decision, reading answers from `/dev/tty`.

## Edge cases

**A project root must hold or name an inherited constitution.** `--inherits PATH` records or accepts an
inherited constitution explicitly, and that is also the only way a project without
`submodules/constitution` (or `./constitution`), or the HOME directory, may be written to.

**`--accept-env` is opt-in.** Consents and layer mode are taken from `JEV_BOOTSTRAP_*` only when the flag
is given; without it those variables are ignored with a note, so a stray environment cannot silently
decide a project's policy.

**`--force-export` takes a backup first**, and `--export` never writes into `.git/`, `.constitution/`, or
outside the project.

**Backup retention is configurable.** `CONSTITUTION_DECISIONS_BACKUP_KEEP` sets how many wizard backups
are kept per location (default 20).

**Environment variable names are listed, values are never printed.** The header names the variables the
wizard reads and states plainly that their values are never echoed.

**Missing `python3` or `PyYAML` exits `3`.** That is the one place this script departs from the
prevailing `2`-for-environment convention: an absent interpreter or library is an environment absence,
and a wrapper that treats `3` as "skip" will silently skip the wizard. Documented here rather than
changed, because the engine's own contract already uses `3` for preconditions.

## Internal behaviour

The `-h`/`--help` path prints the header block itself (from line 2 to the `set -u` line), so help cannot
drift from the documentation. Otherwise the script verifies `python3` and `PyYAML`, then delegates every
argument verbatim to `decisions_engine.py`, which owns state reading, validation, locking, backup and
atomic write.

## Related scripts

`decisions_engine.py` (the implementation, and the authority on exit codes `0/1/2/3/4/5`) ·
`scripts/jev/jev-status.sh` (read-only Jev state the wizard consults) · `docs/design/decisions_wizard_plan.md`.

## Last verified

2026-11-24.
