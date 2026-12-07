# issue_sync_pre_commit — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:30:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/hooks/issue_sync_pre_commit.sh` (22 lines).
Tests: `constitution/scripts/hooks/test_issue_sync_hooks.sh`.

## Overview

The git `pre-commit` half of the workable-items Issues mirror (§11.4.300(E), §11.4.296). It refuses
a commit when the workable-items DB holds changes the mirror map does not yet reflect — the state
that produces a silently stale issue mirror. The check is **offline and read-only**: no network, no
write.

## Prerequisites

- `bash`, `python3`, `PyYAML`.
- The constitution scripts dir reachable via `ISSUE_SYNC_HOME`, defaulting to
  `./submodules/constitution/scripts` and falling back to `./scripts`.
- Installed into the `.git/hooks/pre-commit` chain (or called from it) at the repository root.

## Usage

Installed, not invoked by hand. Optional acknowledgement: `ISSUE_SYNC_ACK=1` in the environment.

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | allow — nothing pending, not configured, or acknowledged |
| `1` | refuse — the DB holds changes the mirror map does not reflect |

**Default OFF, and every "off" path exits 0** (header line 4): no `.workable-items-sync.yaml`, an
`enabled: false` declaration, or no DB ⇒ `exit 0`. That is a deliberate inversion of the guard
convention in this directory, and it is correct: this hook guards a *mirror*, and a project that
never opted into mirroring must not be blocked by the mirror's bookkeeping.

`ISSUE_SYNC_ACK=1` is the audited acknowledgement. It is an environment variable rather than a
marker in the message because the refusal happens before any message is composed.

## Edge cases

- `git rev-parse --show-toplevel` failing (not a repository) exits 0 before anything else.
- A missing `issue_sync` package under either candidate scripts dir exits 0: the hook cannot run the
  engine, and refusing work because the engine is absent is the false-positive refusal §11.4.201(1)
  forbids.
- The config is read by the engine's own validator elsewhere; this hook only requires that both the
  config and the DB exist.

## Internal behaviour

Resolve the root → require config + DB → resolve the scripts home → `export PYTHONPATH` → ask the
mirror engine whether the map is current → exit 0 or refuse.

## Related scripts

- [`issue_sync_post_merge`](issue_sync_post_merge.md) — the post-merge half.
- [`test_issue_sync_hooks`](test_issue_sync_hooks.md) — the hermetic suite covering
  no-config / disabled / pending / acknowledged / dry-run.
- `scripts/issue_sync.sh` — the engine.

## Last verified date

2026-12-05 — the whole file (22 lines) and its header contract read at this revision. Not executed.
