# crush-hook — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:21:00Z |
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

Source: `constitution/scripts/label-sync/adapters/crush/crush-hook.sh` (39 lines).
Tests: [`test_real_agents`](test_real_agents.md) (Crush is one of the real binaries it runs).

## Overview

The Crush `PreToolUse` hook → label bus adapter.

Crush (v0.91) supports **only** the `PreToolUse` event. It fires before every tool call and passes
`CRUSH_SESSION_ID`, `CRUSH_CWD` and `CRUSH_PROJECT_DIR` in the environment plus a JSON envelope on
stdin. **Every tool call therefore re-asserts** the entity — which is what makes the label fresh
without any heartbeat timer.

## Prerequisites

- `crush` with hooks enabled, `bash`, `jq`, a label state dir / bus.
- The adapter's config wired by `install_adapters.sh` (through [`_edit_config`](_edit_config.md)).

## Usage

Invoked by Crush before each tool call. stdin = the JSON envelope; the session id and cwd come from
the environment.

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | always |

A `PreToolUse` hook that exits non-zero can block the agent's tool call. Bookkeeping must never have
that power: a broken label bus would otherwise stop the operator's agent from running commands.

## Edge cases

- **No `Stop` event exists.** An entity left `running` after Crush exits is cleaned up by the stale
  timeout (`[stale]` in the view) rather than by an event. That is a stated limit of the platform,
  not an adapter bug.
- The **environment variables are the identity**, not the JSON: a v0.91 payload that omits fields
  still yields a usable session id. Reading only the JSON would produce unlabelled sessions on some
  versions.
- Because it fires per tool call, cost matters more than for a session hook: the adapter must do one
  bounded state write, no network, no git.
- The adapter never blocks a tool call, so it cannot be used to enforce policy; that remains the
  Claude-Code `scripts/hooks/` guards' job on their own platform.

## Internal behaviour

Read `CRUSH_SESSION_ID` / `CRUSH_CWD` / `CRUSH_PROJECT_DIR` from the environment → parse the stdin
envelope for tool details → upsert the entity with a fresh timestamp → exit 0.

## Related scripts

- [`kimi-hook`](kimi-hook.md), [`gemini-hook`](gemini-hook.md), [`codex-notify`](codex-notify.md) —
  the other platform adapters, each shaped by its own event set.
- [`_edit_config`](_edit_config.md) — how the hook gets wired.
- [`test_real_agents`](test_real_agents.md) — drives a real Crush turn against this adapter.

## Last verified date

2026-12-05 — the whole file (39 lines) header, the v0.91 event limit and the env-var identity read at
this revision. Not executed.
