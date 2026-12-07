# multitrack_supervisor.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [What each subcommand does](#what-each-subcommand-does)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.131 / §11.4.147 / §11.4.116 / §11.4.177
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/multitrack_supervisor.sh`

## Overview

The **ruler self-supervisor + durable handoff**. It closes a specific gap: the
spawn registry (`multitrack_sessions.sh`) is tmpfs by design, so if the conductor
dies at the same moment the tmpfs area is lost, every track's
alias/session_id/worktree binding is gone with no way to know which track was
talking to which alias, from where, with what session.

It therefore maintains a **separate durable side-channel**, `ruler_state.json`,
in a location that never defaults to `${XDG_RUNTIME_DIR}` or `/tmp`.

## Prerequisites

- `sh` (POSIX), `sed`, `grep`, `date`, `mkdir`, `mv`, `kill`, `cut`.
- No shared library and no sourcing of `multitrack_sessions.sh` — that file ends
  in an unconditional `main "$@"`, so sourcing it would re-run its dispatcher
  against *this* script's argv. The registry format is consumed **by contract**
  (same field names, same default-path formula), never by sourcing.

## Usage

```text
multitrack_supervisor.sh snapshot [--ruler-pid PID]
multitrack_supervisor.sh watch    [--once] [--interval SECONDS] [--ruler-pid PID]
multitrack_supervisor.sh status
```

## What each subcommand does

- **`snapshot`** reads the live registry, merges it into the durable state, and
  writes atomically (temp → rename), so a concurrent reader never sees a torn
  file.
- **`watch`** checks whether the recorded `ruler_pid` is alive (`kill -0`). If it
  is dead — or no state exists at all — it **rehydrates**: durable state as base,
  live registry as overlay when present, `events.jsonl` replay (last matching
  event per track wins) as fallback when the per-track snapshot file is itself
  missing. Then it claims a fresh `ruler_pid`.
- **`status`** prints the durable state, or an honest "no state" message naming
  the resolved path.

## Edge cases and failure modes

- **Default state dir is `<repo>/.ws_state/multitrack`**, falling back to
  `${HOME:-.}/.multitrack_ruler_state` only when no repo root is resolvable at
  all. Both are durable; neither is tmpfs.
- **The file is JSONL, not one JSON object**: line 1 is the header
  (`ruler_pid`, `updated`, optional `rehydrated_at`), every later line is one
  independent per-track record. A `jq -R 'fromjson?'` reader is the intended
  consumer. Do not "fix" this into a single array — POSIX sh has no JSON
  serializer, and hand-rolling one is exactly the fragile string surgery this
  design avoids.
- **`watch` without `--once` loops**, so it must be started as a daemon and
  reaped by whoever started it. Left as a foreground command it will appear to
  hang.
- Nothing here spawns a worker, touches a device or handles credentials.

## Related scripts

- [`multitrack_sessions.sh`](multitrack_sessions.md) — the live registry this
  reads.
- [`multitrack_bootstrap.sh`](multitrack_bootstrap.sh) — step 6 can start
  `watch` as a daemon when `MT_SUPERVISOR_WATCH_ENABLE=1`.
- `test_multitrack_supervisor.sh` and `test_multitrack_supervisor_wiring.sh` —
  the RED/GREEN guards; the latter proves something real actually calls this.

## Last verified

2026-12-04 — dispatch, state-dir default and the JSONL format re-read from the
working tree.
