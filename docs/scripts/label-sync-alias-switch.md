# label-sync-alias-switch — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T08:46:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Why a single signal is enough](#why-a-single-signal-is-enough)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/label-sync/hooks/label-sync-alias-switch.sh` (47 lines).
Tests: `scripts/hooks/test_label_sync_hooks.sh`.

## Overview

The **alias-switch signal**. It publishes "the operator's active Claude alias is now `<alias>`" to the
label-sync state so **every follower entity** — sessions, subagents, streams, shells, statuslines —
re-renders its label on the very next snapshot. There is no separate propagation step: the state
change *is* the propagation.

Called by the claude-toolkit wrapper [`cma_label_hook`](cma_label_hook.md) on every launch/resume, and
usable by anything else that can observe a switch.

## Prerequisites

- `bash`, `jq`, the label-sync state dir (`LABEL_SYNC_DIR`).

## Usage

```sh
label-sync-alias-switch.sh <alias>
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | published (or nothing to publish) |
| non-zero | a state write failed |

This is a **signal**, not a gate: an unusable alias string must not block the operator's launch.
The wrapper that calls it treats a failure as a warning.

## Why a single signal is enough

The design depends on every renderer being a **pure reader of shared state** rather than a
subscriber with its own copy. A renderer that cached the alias would need its own invalidation path,
and the two paths would drift — the label would be fresh in the statusline and stale in a subagent,
which is exactly the ambiguity §11.4.182 exists to remove.

## Edge cases

- The switch must be recorded **even when the alias equals the previous one**: a resume with the same
  alias still moves the session's start point, and a renderer keyed on "changed" would keep a stale
  start time.
- The alias is an opaque string here; validating the alias name against a roster is the wrapper's
  job, not the signal's.
- Publishing must be atomic (write-temp-then-rename). A half-written state file makes every renderer
  read `?` at once.

## Internal behaviour

Normalise the argument → write `alias` into the shared state (atomic) → exit.

## Related scripts

- [`cma_label_hook`](cma_label_hook.md) — the toolkit wrapper that calls this on every launch.
- [`label-sync-model-switch`](label-sync-model-switch.md) — the model-side sibling signal.
- [`render/watch-labels`](watch-labels.md) — the operator view that re-renders on the change.
- [`render/tmux-status`](tmux-status.md) — a per-interval reader of the same state.

## Last verified date

2026-12-05 — header purpose and the follower-entity list read at this revision. Not executed.
