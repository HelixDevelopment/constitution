# codex-notify — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:25:00Z |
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

Source: `constitution/scripts/label-sync/adapters/codex/codex-notify.sh` (37 lines).
Tests: [`test_real_agents`](test_real_agents.md).

## Overview

The OpenAI Codex CLI `notify` program → label bus adapter.

Codex invokes the configured program **after each completed agent turn** and passes **one argument**: a
JSON document. The documented event is `agent-turn-complete` with `thread-id`, `turn-id`, `cwd`, … .
This adapter maps that to a **heartbeat** on the label bus.

## Prerequisites

- `bash`, `jq`, a label state dir / bus.
- `notify` configured in Codex's config (written by `install_adapters.sh`).

## Usage

Invoked by Codex after each turn with the JSON document as `$1`.

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | always |

## Edge cases

- **The payload arrives as an ARGUMENT, not on stdin.** Every other adapter in this tree reads stdin;
  a copy that reads stdin here gets nothing, produces no id, and leaves the session unlabelled while
  exiting 0 — a silent failure of exactly the kind the label exists to prevent.
- **`agent-turn-complete` is a heartbeat, not a completion.** The Codex session is still open and
  waiting for the operator. Mapping it to `done` shows a finished session between every turn.
- **`thread-id` is the session identity** (`turn-id` changes per turn). Keying on `turn-id` creates a
  new entity per turn, all of them never closed.
- Codex does not document a session-end event, so the terminal state comes from staleness; that limit
  is the platform's, and it is visible as `[stale]` rather than as a wrong state.

## Internal behaviour

Read `$1` as JSON → take `thread-id` and `cwd` → upsert the entity with `state=running`/fresh
timestamp → exit 0.

## Related scripts

- [`crush-hook`](crush-hook.md), [`kimi-hook`](kimi-hook.md), [`gemini-hook`](gemini-hook.md) — the
  sibling adapters (each with its own payload shape).
- [`label-agent-run`](label-agent-run.md) — the guaranteed fallback when a notify program cannot be
  wired.
- [`test_real_agents`](test_real_agents.md) — real-run evidence.

## Last verified date

2026-12-05 — the whole file (37 lines) header and the argument-vs-stdin contract read at this
revision. Not executed.
