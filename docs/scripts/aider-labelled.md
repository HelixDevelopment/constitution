# aider-labelled — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:16:00Z |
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

Source: `constitution/scripts/label-sync/adapters/aider/aider-labelled.sh` (37 lines).
Tests: [`test_real_agents`](test_real_agents.md) (Aider is one of the real binaries it runs).

## Overview

Launches Aider so its session is registered, kept fresh and finished on the label bus.

Aider has **no start/end hook**, so the adapter splits the lifecycle:

| Half | Provided by |
| --- | --- |
| START / END | the generic supervising wrapper [`label-agent-run`](label-agent-run.md) |
| "idle after each response" | Aider's own `--notifications-command` → [`aider-notify`](aider-notify.md) |

## Prerequisites

- `aider` on `PATH`, `bash`, a label state dir / bus.
- `aider-notify.sh` as a sibling.

## Usage

```sh
aider-labelled.sh [aider args…]
```

The wrapper forwards the operator's arguments to Aider unchanged.

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| Aider's own exit status | the wrapper is transparent |

A wrapper that returns its own status instead of the agent's makes a failed Aider run look successful
to any script around it.

## Edge cases

- **Aider's only lifecycle signal is the bell moment.** `--notifications-command` fires when Aider
  finishes a response and is waiting for the user. That is a *heartbeat*, not a completion, so the
  adapter maps it to `idle` — marking the entity `done` there would show a finished session while the
  operator is still typing at the prompt.
- If the operator passes their own `--notifications-command`, the heartbeat half disappears. The
  label then stays at whatever the last event said, which is a stale row rather than a wrong one.
- The wrapper must not swallow Aider's interactive terminal handling: it runs the child with
  inherited stdio, so Aider's own prompt behaves normally.

## Internal behaviour

Compose the Aider command line (injecting the notifications command unless the operator supplied one)
→ hand it to [`label-agent-run`](label-agent-run.md) with the label flags → the wrapper registers,
supervises and unregisters.

## Related scripts

- [`aider-notify`](aider-notify.md) — the notifications-command target.
- [`label-agent-run`](label-agent-run.md) — the supervising wrapper.
- [`test_real_agents`](test_real_agents.md) — the real-run evidence.

## Last verified date

2026-12-05 — the whole file (37 lines) header and the split-lifecycle rationale read at this
revision. Not executed.
