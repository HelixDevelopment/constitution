# cm_multitrack_ruler_supervisor.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T21:31:49Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [What it checks](#what-it-checks)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Honest boundary](#honest-boundary)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-MULTITRACK-RULER-SUPERVISOR` for **§11.4.187(3)** / **§11.4.147** / **§11.4.180**.

The ruler's own state (per-track alias / session_id / worktree / last-verdict) must be persisted
DURABLY — write-temp-then-rename, NEVER tmpfs — so an external watchdog can detect a dead ruler PID and
re-hydrate every track from the durable state plus the event stream, losing no work.

## Prerequisites
bash, POSIX `grep`. The gate runs the supervisor's READ-ONLY `status` subcommand once, with
`MT_RULER_STATE_DIR` and `XDG_RUNTIME_DIR` cleared, so the DEFAULT resolution is what is measured.

## Usage
```
scripts/gates/cm_multitrack_ruler_supervisor.sh [--engine-dir <dir>] [--quiet]
```

## What it checks
1. LIVENESS — `kill -0` present (a liveness signal PROVEN before any reaping, §11.4.180).
2. REHYDRATION — a `rehydrate` path exists (state nobody re-reads recovers nothing).
3. NO-TMPFS-DEFAULT — the engine's `>>MRS_NO_TMPFS_DEFAULT` region body mentions no
   `XDG_RUNTIME_DIR`, `/tmp`, `/run`, `/dev/shm` or `/var/tmp`; if the region markers are gone the
   assertable unit is gone and the gate FAILs rather than passing vacuously.
4. RESOLVED-DURABLE — the path `status` actually computes must be absolute and outside the volatile
   filesystems (an executed value, not a grep: §11.4.201(12)).

## Edge cases
- No absolute path extractable from `status` → **BLIND (exit 2)**, never PASS.
- A state dir that is volatile → FAIL; the same mutation makes leg 3 fail too (double-covering the
  engine's own documented mutation).
- A benign comment still PASSes.

## Internal behaviour
Three static checks + one executed check + needle; prints per-check lines and `VERDICT:`.

## Honest boundary
It does not kill a ruler and watch a re-hydration (destructive); the engine's own
`scripts/multitrack/test_multitrack_supervisor.sh` does that in a sandbox in ~2 s and this gate does not
replace it. `status` is read-only and creates no state.

## Related scripts
- `scripts/gates/cm_multitrack_ruler_supervisor_mutation_test.sh` — §1.1 pair (8 cases).
- `scripts/multitrack/multitrack_supervisor.sh` — the supervisor under test.

## Last verified
2026-12-06T21:31:49Z — gate PASS, mutation test 8/8 PASS.
