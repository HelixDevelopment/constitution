# label-sync-session-end — guide

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-24T19:00:00Z |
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

Source: `constitution/scripts/label-sync/hooks/label-sync-session-end.sh` (47 lines).
Tests: `scripts/hooks/test_label_sync_hooks.sh`.

## Overview

A Claude Code `SessionEnd` hook. It marks the session entity **and every entity of that
`session_id`** — subagents, streams, shells — as `done`, and removes the hook-private correlation
state for the session (including the delta-context record `hooks/lastctx/<sid>`). Entities stay visible as `done` for the retention window and are then reaped
by `label-busd` (CONTRACT §6).

## Prerequisites

- `bash`, `jq`, the label-sync state dir, a `label-busd` that performs the reap.
- Installed as `hooks.SessionEnd`.

## Usage

Harness-invoked. stdin = the hook JSON `{session_id, reason}`.

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | always — a teardown hook must not fail a session exit |

## Edge cases

- **`done` is not `deleted`.** The entity lingers for the retention window so an operator looking at
  the bus right after a session ends still sees what ran. Reaping is the daemon's job on its own
  schedule; a hook that removed rows immediately would blank the view at the moment it is most
  wanted.
- **All entities of the session are closed, not just the session row.** A subagent whose own stop
  event never arrived (a crashed agent) is left non-`done` forever if this hook closed only the
  parent. The cascade is what makes a crashed subagent visible as finished-with-its-session rather
  than eternally running.
- The correlation state removal is deliberate: a later session reusing the same id (a resumed
  session) must start clean rather than inherit half a pairing table.
- `reason` is recorded, not interpreted. A `SessionEnd` for `clear`, `logout` or a crash all mark
  `done`; inventing different terminal states from the reason would make the state vocabulary grow
  without a consumer.

## Internal behaviour

Read `session_id` → find every entity keyed by it → mark each `done` → remove the session's
correlation files → exit 0.

## Related scripts

- [`label-sync-subagent-stop`](label-sync-subagent-stop.md) — the per-subagent close.
- [`label-sync-agent-register`](label-sync-agent-register.md) — creation side of the correlation
  table this removes.
- [`render/watch-labels`](watch-labels.md) — the view that shows `done` rows during retention.

## Last verified date

2026-12-05 — header purpose, retention and reap ownership read at this revision. Not executed.
