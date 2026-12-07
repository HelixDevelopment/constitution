# label-sync-model-switch — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T08:48:00Z |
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

Source: `constitution/scripts/label-sync/hooks/label-sync-model-switch.sh` (43 lines).
Tests: `scripts/hooks/test_label_sync_hooks.sh`.

## Overview

An **optional** Claude Code `PostModelSwitch` hook. When the session model changes — `/model`, the
model picker, or an autonomous tier switch under §11.4.231 — the session entity's model is updated at
once, so every label shows the real current model **without waiting for the next prompt**.

The installer wires it only with `--with-model-switch`, because not every platform version emits the
event. An optional hook that is silently absent is fine; an optional hook that is *believed* present
is the defect — hence the explicit flag.

## Prerequisites

- `bash`, `jq`, the label-sync state dir.
- A Claude Code version that emits `PostModelSwitch`. Absent that, the model field is refreshed on
  the next prompt-driven snapshot instead, and reads `?` in between — honest, not a block cause.

## Usage

Installed under `settings.json` `hooks.PostModelSwitch` with `--with-model-switch`. stdin = the hook
JSON `{session_id, …}`.

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | always — a bookkeeping hook must not break a model switch |

## Edge cases

- **A `?` model is valid.** If the payload carries no model, the field stays `?`; the hook does not
  infer the model from the previous value. An inferred value would be indistinguishable from a
  measured one in every label downstream.
- The switch updates the **session** entity; subagents that carry their own model in the dispatch
  label keep their own value. Overwriting a subagent's stated model from the session here would
  destroy the only record of which model it actually ran on.
- The update is a state write, so it must be atomic for the same reason as the alias switch.

## Internal behaviour

Read `session_id` and the new model from the payload → update the session entity's model in the label
state → exit 0.

## Related scripts

- [`label-sync-alias-switch`](label-sync-alias-switch.md) — the alias-side signal.
- [`label-sync-agent-register`](label-sync-agent-register.md) — where a subagent's own model field
  comes from.
- [`render/shell-integration.bash`](shell-integration.bash.md) — a renderer that shows the model.
- §11.4.231 — the effort/model tier discipline this event reflects.

## Last verified date

2026-12-05 — header purpose and the optional-wiring condition read at this revision. Not executed.
