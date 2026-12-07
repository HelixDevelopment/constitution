# kimi-hook — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:23:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases — the three platform quirks that shape this file](#edge-cases-the-three-platform-quirks-that-shape-this-file)
- [Configuration is TOML, not JSON](#configuration-is-toml-not-json)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/label-sync/adapters/kimi/kimi-hook.sh` (54 lines).
Tests: [`test_real_agents`](test_real_agents.md).

## Overview

The Kimi Code CLI hook → label bus adapter.

Kimi Code runs the commands listed under `[[hooks]]` in **`config.toml`** and writes **one JSON
document** on their stdin, with **snake_case** keys: `hook_event_name`, `session_id`, `cwd`, `model`,
`agent_name`, … . This script maps those events onto register / heartbeat / done.

## Prerequisites

- `bash`, `jq`, a label state dir / bus.
- The `[[hooks]]` entries in `~/.kimi/config.toml` (written by `install_adapters.sh`).

## Usage

Invoked by Kimi per event. stdin = the snake_case JSON document.

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | always |

A hook that fails is visible to the operator as a broken Kimi run; the label is not worth that.

## Edge cases — the three platform quirks that shape this file

1. **snake_case keys.** Every other adapter in this tree reads camelCase or shell-style names. A
   copy-paste from `gemini-hook.sh` that reads `sessionId` silently yields an empty id, and an empty
   id writes an entity nobody can ever close — a leak that looks like a live session forever.
2. **`agent_name` distinguishes subagents from the main session.** Using `session_id` alone collapses
   a subagent and its parent into one row, so the parent appears to be running when only the child is.
3. **One JSON document on stdin, not an envelope per line.** Kimi writes a single document; a
   line-oriented reader that expects multiple events drops all but the first.

## Configuration is TOML, not JSON

`config.toml` means the [`_edit_config`](_edit_config.md) editor cannot be reused for this agent: the
wiring is `[[hooks]]` array-of-table syntax, and a JSON-shaped edit would be rejected by the after-
parse check. The installer writes these entries deliberately.

## Internal behaviour

Parse stdin as one JSON document → read `hook_event_name` → map: start-ish events → register;
mid-life events → heartbeat; end-ish events → done → write state → exit 0.

## Related scripts

- [`gemini-hook`](gemini-hook.md), [`crush-hook`](crush-hook.md), [`codex-notify`](codex-notify.md) —
  the sibling platform adapters.
- [`_edit_config`](_edit_config.md) — the JSON-only editor (not used for Kimi).
- [`test_real_agents`](test_real_agents.md) — real-run evidence.

## Last verified date

2026-12-05 — header, the snake_case contract and the `config.toml` wiring note read at this
revision. Not executed.
