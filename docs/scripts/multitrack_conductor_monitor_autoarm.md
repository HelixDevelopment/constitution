# multitrack_conductor_monitor_autoarm.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Behaviour you must not misread](#behaviour-you-must-not-misread)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.187 / §11.4.177 / §11.4.128 / §11.4.6
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/multitrack_conductor_monitor_autoarm.sh`

## Overview

`multitrack-up` auto-arms a rate-limit fallback monitor for every **track
worker** it launches. The **conductor** session is never launched by
`multitrack-up` (the operator starts it directly in the main checkout), so it
used to get no monitor at all — the fallback simply did not fire for the
conductor's own alias. This helper closes that gap.

Run as a `SessionStart` hook, it arms — idempotently, read-only, fully non-fatal —
exactly ONE fallback monitor for the conductor session, tailing the conductor's
own newest transcript for the rate-limit signature.

## Usage

```text
multitrack_conductor_monitor_autoarm.sh            # arm (SessionStart hook)
multitrack_conductor_monitor_autoarm.sh -h|--help
```

There are no other flags. Everything else is environment:

- `CLAUDE_CONFIG_DIR` — source of the live alias (basename `.claude-<alias>`) and
  the transcript root.
- `CLAUDE_PROJECT_DIR` (else `$PWD`) — used to derive the track and the transcript
  encoding.
- `MT_CONDUCTOR_TRACK` / `MT_CONDUCTOR_DIR` / `MT_CONDUCTOR_MONITOR` — overrides
  (the first two are the documented testability hooks).
- `MT_CONDUCTOR_POLL_TRIES` (3) / `MT_CONDUCTOR_POLL_SLEEP` (1 s) — transcript wait.
- `MT_CONDUCTOR_LOG` — evidence log path.
- `MULTITRACK_DISABLE=1` — honest NOTE + clean skip.

## Behaviour you must not misread

- **Exit status is ALWAYS 0.** It runs as a `SessionStart` hook and must never
  fail a session. The *observable outcome* is the emitted evidence line:
  `STARTED`, `ALREADY` (idempotent skip — a monitor is already live) or `NOTE`.
- **Every skip path emits a NOTE naming its reason.** There is no silent no-op
  anywhere; if you see nothing, the hook did not run.
- **Track derivation**: a project dir under `/mnt/track<N>/…` ⇒ `track-<N>`;
  anything else ⇒ `track-1` (the conductor default). `MT_CONDUCTOR_TRACK`
  overrides.
- **Alias derivation**: an unset or non-`.claude-*` `CLAUDE_CONFIG_DIR` yields
  alias UNKNOWN ⇒ NOTE + skip. It never guesses an alias.
- Idempotency is a `pgrep` guard on the monitor's own argv, so there is never a
  second monitor per (alias, track).
- The only writes are this helper's own evidence log and the detached monitor's
  log, both under `qa-results/multitrack/` with a tmp fallback.

## Related scripts

- [`multitrack_fallback_monitor.sh`](multitrack_fallback_monitor.md) — the daemon
  it arms.
- [`multitrack_cwd_hook.sh`](multitrack_cwd_hook.sh) — the track-worker analogue.
- [`multitrack_alias_orchestrator.sh`](multitrack_alias_orchestrator.sh) — what
  the monitor calls on a limit.
- `test_multitrack_conductor_autoarm.sh` — asserts STARTED / ALREADY / NOTE /
  track derivation.

## Last verified

2026-12-04 — the no-flag argument surface, the four outcome words and the
always-zero exit status re-read from the working tree.
