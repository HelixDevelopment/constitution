# multitrack_checkout_owner_lock.sh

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
- [Outputs and exit codes](#outputs-and-exit-codes)
- [Two load-bearing design decisions](#two-load-bearing-design-decisions)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.119 / §11.4.111 / §11.4.180 / §11.4.201 / §9.2
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/multitrack_checkout_owner_lock.sh`

## Overview

The §11.4.119 single-resource-owner lock for the **track checkout** — the third
resource class, alongside work items and devices. It guarantees that at most ONE
writing agent owns a given checkout at a time, *across every launch path*: the
headless supervisor, the interactive cwd-hook session, an operator shell, or any
future launcher.

The forensic reason it exists (captured 2026-07-22): the supervisor's private
`flock` guarded only its own launch path, so a second agent arriving via the
cwd-hook shared the same git index with it — two live writers, one checkout,
zero shared lock. `fuser` on the supervisor's lock file listed neither.

## Prerequisites

- `bash`, `flock` (util-linux), `readlink`, `sha256sum`.
- A writable lock directory: `MT_CHECKOUT_LOCK_DIR` (default
  `${XDG_RUNTIME_DIR:-/tmp}/multitrack_checkout_locks`). Repointing it is for
  testability only.

## Usage

```text
multitrack_checkout_owner_lock.sh lockfile <checkout>
multitrack_checkout_owner_lock.sh check    <checkout>
multitrack_checkout_owner_lock.sh run      <checkout> <owner-label> -- <cmd...>
multitrack_checkout_owner_lock.sh reap     <checkout>
multitrack_checkout_owner_lock.sh selfcheck
multitrack_checkout_owner_lock.sh -h|--help
```

## Outputs and exit codes

| Subcommand | stdout | exit |
| --- | --- | --- |
| `lockfile` | absolute lock path | `0` |
| `check` | `FREE <realpath>` | `0` |
| `check` | `BUSY <realpath> pid=<p> label=<l> since=<t>` | `3` |
| `run` | — | the command's own exit, or `3` when another live owner holds it |
| `reap` | `REAPED <realpath> dead_pid=<p>` or `KEPT ...` | `0` |
| `selfcheck` | golden-good / golden-bad / negative-control oracle | `0` or `1` |
| usage error | — | `2` |

## Two load-bearing design decisions

- **The lock is keyed on the canonical REAL path** (`readlink -f`), not on the
  caller's string and not on a track ordinal. On hosts where
  `/mnt/track3/<project>` is a symlink to `/mnt/track3/<project>-t3`, a key built
  from the raw string mints two locks for one checkout and refuses nothing.
- **Staleness is proven, never assumed.** The kernel releases the `flock` on
  holder death, so the lock itself cannot go stale; the `.holder` metadata can,
  so `check` treats a recorded holder whose PID fails `kill -0` as STALE and
  reports the checkout FREE. A LIVE holder is never stolen, never force-removed.

## Edge cases and failure modes

- **`check` has a probe window.** It transiently acquires the exclusive flock for
  the fork+exec window of `true`. A `run` that lands inside that window is why
  `run` acquires with `flock -w 2` rather than `-n` — single-shot `-n` was
  observed to PERMANENTLY refuse a real owner inside a probe window (2/30 stress
  iterations). Do not "optimise" the bound back to `-n`.
- **`run` returns the wrapped command's exit code**, so a caller cannot
  distinguish "refused (3)" from "command exited 3". Check the stdout text when
  that distinction matters.
- **`reap` never removes a live owner's lock.** `KEPT` with the reason is the
  normal outcome on a healthy host.
- `selfcheck` is the self-validated oracle (§11.4.107(10)): golden-good,
  golden-bad and a negative control. Run it after any change to this file.

## Related scripts

- [`multitrack_cwd_hook.sh`](multitrack_cwd_hook.md) — the interactive-path
  consumer (advisory check, fails open).
- [`multitrack_claim.sh`](multitrack_claim.md) — work-item claims.
- [`multitrack_device_lock.sh`](multitrack_device_lock.md) — device leases.
- `test_multitrack_owner_lock_probe_race.sh` — the probe-race regression guard.

## Last verified

2026-12-04 — dispatch, exit-code table and the `flock -w 2` rationale re-read
from the working tree.
