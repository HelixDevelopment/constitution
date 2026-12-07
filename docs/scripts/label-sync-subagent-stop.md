# label-sync-subagent-stop — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T08:54:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [The rule that matters](#the-rule-that-matters)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/label-sync/hooks/label-sync-subagent-stop.sh` (34 lines).
Tests: `scripts/hooks/test_label_sync_hooks.sh`.

## Overview

A Claude Code `SubagentStop` hook. It marks the subagent entity correlated to `payload.agent_id` as
`done` (unregister ⇒ `state=done`, kept for the retention window then reaped by `label-busd`) and
drops the correlation file.

## Prerequisites

- `bash`, `jq`, the label-sync state dir.
- A correlation written by [`label-sync-subagent-start`](label-sync-subagent-start.md).

## Usage

Harness-invoked. stdin = the hook JSON `{session_id, agent_id, …}`.

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | always |

## The rule that matters

> An `agent_id` with **no** correlation is **NOT guessed** (§11.4.6) — such entities are cleaned at
> `Stop`/`SessionEnd`.

Closing an arbitrary entity when the id does not match is the tempting shortcut: it makes the stop
event always "succeed" and it silently marks the wrong subagent finished. A subagent that stays
`running` a little too long is a visible, recoverable state; a subagent wrongly marked `done` is an
invisible one.

## Edge cases

- The correlation file is dropped after the update so a reused `agent_id` (a resumed run) cannot
  inherit the previous entity.
- `done` rows remain visible for the retention window; the reap is the daemon's, not this hook's.
- A subagent whose stop event never arrives is left non-`done` until
  [`label-sync-session-end`](label-sync-session-end.md) cascades the session close — that cascade is
  the reason a crash is eventually visible.

## Internal behaviour

Read `agent_id` → look up `agentmap/<agent_id>` → if found, mark that entity `done` and remove the
correlation → exit 0 (whether or not it was found).

## Related scripts

- [`label-sync-subagent-start`](label-sync-subagent-start.md) — writes the correlation.
- [`label-sync-session-end`](label-sync-session-end.md) — the cascade cleanup.
- [`render/watch-labels`](watch-labels.md) — where `done` rows are visible.

## Last verified date

2026-12-05 — the whole file (34 lines) header and the no-guess rule read at this revision. Not
executed.
