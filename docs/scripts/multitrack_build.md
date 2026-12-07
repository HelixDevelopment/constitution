# multitrack_build.sh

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
- [The dry-run default is the point](#the-dry-run-default-is-the-point)
- [Exit codes](#exit-codes)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.167(F) / §11.4.119 / §11.4.116 / §11.4.77 / §11.4.133 / §12.7 / §12.8 / §12.9
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/multitrack_build.sh`

## Overview

A **single-builder FIFO build queue**. Tracks enqueue a rebuild request; one
`run-next` worker pops the FIFO head under an `flock`, so at most ONE heavy build
runs at a time (the §12.7/§12.8 "never two concurrent heavy builds" invariant,
made mechanical).

The only sanctioned build path is invoked: `bash scripts/build_maxres.sh` when
present (§12.11 dynamic resources, containerized §12.9), else
`bash scripts/build.sh` — always with `--skip-pull --skip-tests --skip-ota`.

## Prerequisites

- `bash`, `awk`, `flock`, `df`, `date`, `mkdir`, `mv`, `tail`.
- A repo with `scripts/build.sh` (or `build_maxres.sh`). Absence is exit 1.
- For a real launch: **both** `--execute` and `MT_BUILD_EXECUTE=1`.

## Usage

```text
multitrack_build.sh enqueue <track>       # append a request (idempotent)
multitrack_build.sh status                # queue + builder-lock state
multitrack_build.sh run-next [--execute]  # dry-run by default
multitrack_build.sh dequeue               # pop the head WITHOUT building
multitrack_build.sh help
```

## The dry-run default is the point

`run-next` **launches nothing by default**. It acquires and releases the lock,
runs a read-only free-space pre-check, and prints the exact build command it
*would* run. This makes the queue testable on a laptop without starting a
multi-hour AOSP build.

The real launch needs `--execute` **AND** `MT_BUILD_EXECUTE=1`. `--execute`
without the environment authorization is refused with exit 5 **before** any lock
is taken or any queue item popped — so a refused execution leaves the queue
untouched.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | ok |
| `2` | usage error |
| `3` | queue empty (informational: nothing to build / dequeue) |
| `4` | free-space blocked (execute path only) |
| `5` | `--execute` not authorized (`MT_BUILD_EXECUTE` != 1) |
| `1` | internal error |

`3` on `run-next` is normal steady state, not a defect.

## Edge cases and failure modes

- **Free-space is reported, never reclaimed.** The pre-check logs which
  regenerable directories it *would* prune (`out/`, `$OUT_DIR_COMMON_BASE`) and
  deletes nothing. `MT_BUILD_MIN_FREE_GB` defaults to 158 (138 for one `out/`
  plus 20 headroom); raise it deliberately, it is a real gate.
- **`dequeue` advances the queue without building** — used after a build and by
  the anti-bluff test. Using it to "clear" a stuck queue silently drops the
  request; the JSONL event log is where you check what happened.
- State files: `.ws_state/build_queue.tsv` (FIFO, one `<epoch>\t<track>\t<iso>`
  per line), `.ws_state/build.lock`, `.ws_state/build_events.jsonl`
  (append-only `ENQUEUE` / `DEQUEUE` / `RUN-NEXT` / `FREESPACE` / `EXECUTE`).

## Related scripts

- [`multitrack_claim.sh`](multitrack_claim.md) — work-item claims.
- [`multitrack_registry.sh`](multitrack_registry.md) — stream registry.
- [`multitrack.sh`](multitrack.md) — entry point.
- `scripts/build_maxres.sh` / `scripts/build.sh` — the only sanctioned builds.

## Last verified

2026-12-04 — dispatch, the double-authorization gate and the free-space default
re-read from the working tree.
