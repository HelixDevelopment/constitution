# test_multitrack_conductor_autoarm.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [How to run](#how-to-run)
- [What it asserts](#what-it-asserts)
- [Exit codes](#exit-codes)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.187 / §11.4.6 / §11.4.98
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/test_multitrack_conductor_autoarm.sh`

## Overview

Hermetic test of
[`multitrack_conductor_monitor_autoarm.sh`](multitrack_conductor_monitor_autoarm.md):
does the conductor-session helper resolve alias/track/transcript, arm exactly ONE
monitor, stay idempotent, and degrade gracefully when there is no transcript yet?

There is **no RED_MODE switch** here — this is a straight behavioural test, not a
polarity pair.

## Prerequisites

- POSIX `sh`, `pgrep`, `mkdir`, `date`, `tr`.
- A **stub** fallback-monitor: a long-lived sleeper named exactly
  `multitrack_fallback_monitor.sh` so the helper's `pgrep` idempotency guard
  matches it. No real daemon, no live registry, no network.
- An isolated fake `CLAUDE_CONFIG_DIR` with a `projects` transcript dir, and a
  unique per-run alias nonce so the `pgrep`/`pkill` patterns cannot collide with
  another run (§12.12 self-kill safety).

## How to run

```text
sh test_multitrack_conductor_autoarm.sh
```

## What it asserts

- **(A) resolve+start** — with a transcript present, the helper emits `STARTED`
  naming the derived alias/track/transcript and launches the stub monitor exactly
  once, with `--daemon --alias <a> --track <t> --transcript <p>`.
- **(B) idempotent** — a second call while the monitor is live emits `ALREADY`
  and does not launch a second monitor (stub invocation count stays 1).
- **(C) graceful-absent** — with no `*.jsonl` transcript the helper emits a
  `NOTE` (never a silent no-op) and launches nothing.
- **(D) track derivation** — a project dir under `/mnt/track<N>` derives
  `track-<N>`; any other path derives `track-1`.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | all assertions pass |
| `1` | a FAIL |
| `2` | harness setup error |

## Edge cases and failure modes

- The unit under test **always exits 0** by design, so this suite can only assert
  on the emitted evidence line. If you add a case, assert the line — asserting
  the exit code proves nothing.
- The stub monitor must keep the literal name `multitrack_fallback_monitor.sh` or
  the idempotency guard will not match and case (B) silently becomes vacuous.
- Captured stdout and the stub invocation log land under
  `qa-results/multitrack_native_first_resume/<UTC>/autoarm/`.

## Related scripts

- [`multitrack_conductor_monitor_autoarm.sh`](multitrack_conductor_monitor_autoarm.md)
  — unit under test.
- [`multitrack_fallback_monitor.sh`](multitrack_fallback_monitor.md) — the real
  daemon (stubbed here).
- [`test_multitrack_cwd_hook_owner_guard.sh`](test_multitrack_cwd_hook_owner_guard.md)
  — the same "must never break a session" discipline for the other hook.

## Last verified

2026-12-04 — the four asserted cases and the exit-code table re-read from the
working tree.
