# label-sync-subagent-start — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T08:52:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Why the two-hook split exists](#why-the-two-hook-split-exists)
- [Edge cases — where the hook refuses to guess](#edge-cases-where-the-hook-refuses-to-guess)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/label-sync/hooks/label-sync-subagent-start.sh` (63 lines).
Tests: `scripts/hooks/test_label_sync_hooks.sh`.

## Overview

A Claude Code `SubagentStart` hook. It correlates the runtime **`agent_id`** with the entity that
[`label-sync-agent-register`](label-sync-agent-register.md) created at `PreToolUse` — which only knew
the `tool_use_id`.

The pairing rule is narrow on purpose: it pairs the `agent_id` with the **ONE** pending registration
of this session whose `subagent_type` equals the payload's `agent_type`, and records
`agentmap/<agent_id>`.

## Prerequisites

- `bash`, `jq`, the label-sync state dir.
- The register hook installed, otherwise there is nothing to pair.

## Usage

Harness-invoked. stdin = the hook JSON `{session_id, agent_id, agent_type, …}`.

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | always |

## Why the two-hook split exists

`PreToolUse` fires **before** the subagent exists, so it cannot know the runtime id. `SubagentStart`
fires after, and carries the id but not the dispatch description. Neither event alone has both
halves of the label, so the label is captured at the first and joined at the second. Writing the
`agentmap/<agent_id>` file is the join.

## Edge cases — where the hook refuses to guess

- **More than one pending registration with the same `agent_type` in the session is ambiguous.** The
  hook does not pick one. Guessing would attach subagent A's track and branch to subagent B, which is
  a false label — worse than a missing one, because a false label is trusted.
- **No pending registration** (a dispatch that arrived through a path the register hook did not see)
  leaves the subagent unlabelled. The entity is still cleaned up at `Stop`/`SessionEnd`, so the
  absence is a gap in the view, not a leak.
- **An honest `?` is passed through**, never replaced by an inferred value.

## Internal behaviour

Read `session_id`, `agent_id`, `agent_type` → list pending registrations for the session → select
the unique `agent_type` match → write `agentmap/<agent_id>` pointing at the entity → exit 0.

## Related scripts

- [`label-sync-agent-register`](label-sync-agent-register.md) — writes the pending registration.
- [`label-sync-subagent-stop`](label-sync-subagent-stop.md) — consumes the `agentmap` entry.
- [`label-sync-session-end`](label-sync-session-end.md) — the cleanup path for an unpaired agent.

## Last verified date

2026-12-05 — header pairing rule and the no-guess behaviour read at this revision. Not executed.
