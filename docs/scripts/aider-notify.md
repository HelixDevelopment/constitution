# aider-notify — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:19:00Z |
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

Source: `constitution/scripts/label-sync/adapters/aider/aider-notify.sh` (30 lines).
Tests: [`test_real_agents`](test_real_agents.md).

## Overview

The Aider `--notifications-command` target: it maps Aider's "I finished a response and I'm waiting for
you" moment onto a label-bus **heartbeat** (`idle`).

Aider rings the terminal bell at exactly this moment, and that is the only lifecycle signal it
exposes. The adapter therefore maps it to `idle` — not to `done`, and not to a new phase.

## Prerequisites

- `bash`, `jq`, a label state dir / bus.
- Wired by [`aider-labelled`](aider-labelled.md) as `--notifications-command`.

## Usage

Aider invokes it with its own arguments after each completed response. It is not normally called by
hand.

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | always — Aider reports a non-zero notifications command to the operator as a warning |

A notification helper that fails turns every Aider response into a visible warning. The bell moment
is a convenience signal, so its bookkeeping must be silent on failure.

## Edge cases

- **`idle` is not `done`.** Marking the entity `done` here would show a finished session while the
  operator is still at the prompt — the bus would report the opposite of the truth for as long as the
  session lasts.
- The heartbeat refreshes the entity's timestamp, which is what keeps it out of the `[stale]` set
  during a long think-then-type cycle.
- Aider passes its own arguments to the command; ignoring them is correct here (unlike a wrapper that
  must forward argv to a child).

## Internal behaviour

Identify the shell/session entity for the current process context → write a heartbeat with
`state=idle` → exit 0.

## Related scripts

- [`aider-labelled`](aider-labelled.md) — installs this as the notifications command.
- [`label-agent-run`](label-agent-run.md) — owns the start/end half of the same entity.
- [`shell-hook`](shell-hook.md) — the heartbeat mechanics.

## Last verified date

2026-12-05 — the whole file (30 lines) header and mapping rationale read at this revision. Not
executed.
