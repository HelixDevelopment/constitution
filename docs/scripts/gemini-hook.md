# gemini-hook — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:27:00Z |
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

Source: `constitution/scripts/label-sync/adapters/gemini/gemini-hook.sh` (46 lines).
Tests: [`test_real_agents`](test_real_agents.md).

## Overview

The Gemini CLI hook → label bus adapter. It also serves **Qwen Code**, which is a Gemini-CLI fork:
[`qwen-hook`](qwen-hook.md) delegates here and sets `LABEL_SYNC_HOOK_AGENT=qwen`.

It reads the hook JSON on stdin (`session_id`, `cwd`, `hook_event_name`) and maps lifecycle events to
register / heartbeat / done.

## Prerequisites

- `bash`, `jq`, a label state dir / bus.
- Hooks declared in `~/.gemini/settings.json` (written by `install_adapters.sh`).

## Usage

Invoked by Gemini (or by `qwen-hook.sh` with `LABEL_SYNC_HOOK_AGENT=qwen`). stdin = the hook JSON.

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | always |

## Edge cases

- **`LABEL_SYNC_HOOK_AGENT` is the agent identity.** Defaulting it to `gemini` and letting the Qwen
  shim override it is what keeps one adapter serving two agents without a fork. Hard-coding
  `gemini` here would label every Qwen session as Gemini — a wrong label on a live row, which is
  worse than a missing one.
- **`hook_event_name` drives the state machine.** An unknown event name is ignored (no state write)
  rather than treated as a heartbeat: inventing a heartbeat for an unrecognised event hides platform
  changes that should be noticed.
- Gemini fires hook events for both the main session and subagents; the adapter keys the entity on
  `session_id` plus the agent name so a subagent does not overwrite its parent's row.
- The Qwen delegation is a **20-line shim**, not a copy: two divergent adapters for one event set is
  how "the same agent behaves differently depending on which wrapper started it" becomes permanent.

## Internal behaviour

Read the JSON → resolve the agent name from `LABEL_SYNC_HOOK_AGENT` (default `gemini`) → map
`hook_event_name` to register / heartbeat / done → write state → exit 0.

## Related scripts

- [`qwen-hook`](qwen-hook.md) — the delegating shim.
- [`crush-hook`](crush-hook.md), [`kimi-hook`](kimi-hook.md), [`codex-notify`](codex-notify.md) —
  the sibling adapters.
- [`test_real_agents`](test_real_agents.md) — real-run evidence.

## Last verified date

2026-12-05 — the whole file (46 lines) header, the shared-fork rationale and the event mapping read
at this revision. Not executed.
