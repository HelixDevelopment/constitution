# multitrack_alias_orchestrator.sh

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
- [Exit codes](#exit-codes)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.187 / §11.4.196 / §11.4.167 / §11.4.119 / §11.4.116 / §11.4.147 / §11.4.10
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/multitrack_alias_orchestrator.sh`

## Overview

The **alias ↔ track orchestration layer**. It binds each track to exactly one
Claude Toolkit alias (each alias is a distinct account/subscription), records the
binding durably, and falls a track over to another alias when its own hits a
limit — without losing its device leases.

Two asymmetric invariants matter and are easy to get wrong:

- A **track has exactly ONE alias** (track single-owner, §11.4.119 — this is what
  prevents two agents writing one worktree).
- An **alias MAY drive MULTIPLE tracks** (operator mandate). So "busy" means
  "this track already has another owner", not "this alias is in use".

Because leases are keyed by the stable **track** id, a fallback changes the alias
and leaves the track's device leases intact — the hand-off is race-free.

## Prerequisites

- `bash`, `awk`, `flock`, `date`, `mkdir`, `mv`.
- `multitrack_config.sh` (for `tracks:` / `aliases:` / `device_pool:`) and
  `multitrack_device_lock.sh` (the device arbiter it delegates to) in the same
  directory or on `MT_SCRIPTS_DIR`.
- An alias roster, resolved in this order: `MT_ALIAS_ROSTER` env
  (`name:kind,...`), then an `aliases:` YAML block in the per-host config, then
  the built-in default roster. **Names only — never keys.** Provider keys stay
  in the host's `~/api_keys.sh`, outside the repo (§11.4.10).

## Usage

```text
multitrack_alias_orchestrator.sh aliases
multitrack_alias_orchestrator.sh tracks
multitrack_alias_orchestrator.sh status
multitrack_alias_orchestrator.sh bind    --alias A --track T [--worktree P] [--ttl S]
multitrack_alias_orchestrator.sh unbind  (--alias A | --track T)
multitrack_alias_orchestrator.sh heartbeat --alias A [--ttl S]
multitrack_alias_orchestrator.sh fallback --track T [--reason R] \
        [--class session|weekly|subscription] [--until EPOCH] [--ttl S]
multitrack_alias_orchestrator.sh mark-limited --alias A [--class ...] [--until EPOCH] [--reason R]
multitrack_alias_orchestrator.sh mark-operational --alias A
multitrack_alias_orchestrator.sh promote [--ttl S]
multitrack_alias_orchestrator.sh auto-assign [--ttl S]
multitrack_alias_orchestrator.sh acquire-devices --track T [ARBITER ARGS...]
multitrack_alias_orchestrator.sh release-devices --track T [--device D]
multitrack_alias_orchestrator.sh handoff --from-track T1 --to-track T2 \
        (--devices d,d | --caps c [--count N])
multitrack_alias_orchestrator.sh reap
multitrack_alias_orchestrator.sh reconcile
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | ok |
| `2` | usage error |
| `3` | EBUSY — the track is already driven by ANOTHER alias |
| `4` | unknown alias/track, or the alias is in cooldown |
| `5` | no available (non-cooled) alias — every alias cooled; a bounded park, not a hang |
| `1` | internal error |

Device sub-commands propagate the arbiter's own codes (`3` EBUSY, `4`
ENODEV/ENOCAP).

## Edge cases and failure modes

- **A cooled alias is never selected.** `mark-limited` writes a cooldown with a
  reason class; `session`, `weekly` and `subscription` have materially different
  windows, and a subscription limit is indefinite until a *real* renewal signal
  (never a guessed date).
- **`reconcile` is the recovery operation.** It deterministically replays
  `events.jsonl` into `bindings.snapshot`. Replay is keyed by TRACK, last event
  wins. Use it after a crash; do not hand-edit the snapshot.
- **Native-first is structural, not roster order.** Selection partitions by
  class (`native` then `provider`) before ranking, so a reordered roster cannot
  let a provider win while a native is healthy.
- `promote` is the upward rebind: when a higher-priority native recovers, tracks
  move back to it. Run it from a timer or the fallback monitor, not ad hoc.
- Runtime state lives in `MT_ALIAS_DIR` (tmpfs by default):
  `bindings.snapshot`, `cooldowns.snapshot`, `events.jsonl`, `registry.lock`.

## Related scripts

- [`multitrack_device_lock.sh`](multitrack_device_lock.md) — the arbiter it
  delegates to.
- [`multitrack_fallback_monitor.sh`](multitrack_fallback_monitor.md) — tails a
  transcript and calls `fallback`.
- [`multitrack_resolve_worktree.sh`](multitrack_resolve_worktree.md) — reads
  `bindings.snapshot` to pick an alias's worktree.
- [`multitrack_sessions.sh`](multitrack_sessions.md) — the headless spawner that
  receives the chosen route.

## Last verified

2026-12-04 — subcommand list, exit codes and roster resolution order re-read from
the working tree.
