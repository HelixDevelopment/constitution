# label-sync-agent-register — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T08:45:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [The correlation gap it deliberately leaves open](#the-correlation-gap-it-deliberately-leaves-open)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/label-sync/hooks/label-sync-agent-register.sh` (80 lines).
Tests: `scripts/hooks/test_label_sync_hooks.sh` (the hooks + wiring suite).

## Overview

A Claude Code `PreToolUse` hook for the `Agent|Task` matcher. It registers the **about-to-run
subagent** as a bus entity whose label fields are parsed from the dispatch description's §11.4.182
label prefix:

```text
(T<N>/<branch> - <alias>[ - <model>[ - <effort>]]) …
```

It **composes with — and never replaces —** [`guard-track-branch-label`](../guard-track-branch-label.md).
The division of labour is stated in the header: the guard **blocks** an unlabelled or stale-alias
dispatch; this hook **records** the dispatch so a label exists to render. One refuses, the other
publishes.

## Prerequisites

- `bash`, `jq`, a running `label-busd` (or a state dir the bus will read).
- Installed under `hooks.PreToolUse` with the `Agent|Task` matcher.

## Usage

Harness-invoked. stdin = the PreToolUse JSON payload.

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | always — the registration is a side effect, not a gate |

A bookkeeping hook must never refuse a dispatch. Refusal is the guard's job, and duplicating it here
would produce two hooks refusing one defect with two different messages.

## The correlation gap it deliberately leaves open

At `PreToolUse` the hook knows only the **`tool_use_id`** — the runtime `agent_id` does not exist
yet. So it writes a *pending registration* keyed by the tool-use id.
[`label-sync-subagent-start`](label-sync-subagent-start.md) later pairs that pending registration with
the real `agent_id`. Two hooks, one entity, no guessing in between.

## Edge cases

- A description with **no** label prefix is not this hook's problem: the guard blocks it. If the
  guard is unregistered (a real configuration state), this hook simply records nothing and the
  dispatch proceeds unlabelled — visible as a missing row, not as a silent lie.
- A label with an honest `?` model or effort is valid and is recorded as `?`. Substituting the
  current model would attribute a value the dispatcher did not state.
- More than one pending registration for the same session is possible; the pairing hook matches the
  ONE whose `subagent_type` equals the payload's `agent_type`, and refuses to guess when that is
  ambiguous.

## Internal behaviour

Parse the payload → extract the description → match the label prefix → parse track, branch, alias,
model, effort → write a pending registration under the state dir → optionally publish to the bus →
exit 0.

## Related scripts

- [`label-sync-subagent-start`](label-sync-subagent-start.md) — pairs the pending registration.
- [`label-sync-subagent-stop`](label-sync-subagent-stop.md) — marks the paired entity done.
- [`guard-track-branch-label`](../guard-track-branch-label.md) — the blocking counterpart.
- [`cma_label_hook`](cma_label_hook.md) — publishes the alias-switch signal.

## Last verified date

2026-12-05 — header purpose and the guard/register division read at this revision. Not executed.
