# label-agent-run — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:14:00Z |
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

Source: `constitution/scripts/label-sync/adapters/generic/label-agent-run.sh` (209 lines).
Tests: `scripts/label-sync/adapters/tests/test_adapters.sh` and
[`test_real_agents`](test_real_agents.md).

## Overview

The **guaranteed-fallback** adapter for any CLI agent — installed or not, hook-capable or not. It
runs the agent as a supervised child of a wrapper that owns its label-bus entity, so the label is
published for exactly as long as the agent runs, "regardless of what the agent does" (header).

That sentence is the design rationale: every hook-based adapter depends on the agent firing the right
events. An agent that crashes, that has no hooks, or whose config the editor refused still gets an
accurate label here, because the wrapper observes the process, not the agent's cooperation.

## Prerequisites

- `bash`, `jq`, a label state dir / bus.
- Any agent binary.

## Usage

```sh
label-agent-run.sh [--label …] [--kind …] -- <agent> [agent args…]
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| the agent's own exit status | the wrapper is transparent |

Propagating the child's status is the contract: a supervising wrapper that returns 0 for a crashed
agent defeats every caller that checks it. The wrapper's own bookkeeping failures (a bus write) are
warnings; they never replace the agent's status.

## Edge cases

- **The entity's lifetime equals the child's lifetime**, including a killed child: the wrapper
  registers, then unregisters in a trap on `EXIT`/`INT`/`TERM`. A wrapper that only unregisters on
  clean exit leaves a `running` row for a dead process.
- **Signal forwarding.** A `Ctrl-C` in the terminal must reach the agent, not stop at the wrapper;
  otherwise the wrapper exits `done` while the agent keeps running as an orphan — the worst possible
  outcome for a label bus, which would then report the opposite of the truth.
- A `?` in any label field is passed through honestly; the wrapper does not fill in the model it
  guesses the agent is using.
- Because it supervises a real process, this adapter is the fallback of last resort: prefer a
  hook-based adapter when one exists (cheaper, no extra process layer), and use this when the agent
  cannot be wired.

## Internal behaviour

Parse the wrapper flags (up to `--`) → register the entity → run the child with inherited stdio →
forward signals → on exit, unregister with the child's status → propagate the status.

## Related scripts

- [`aider-labelled`](aider-labelled.md) — an agent with no start/end hook, built on this wrapper.
- [`_edit_config`](_edit_config.md) — the hook-wiring alternative.
- [`test_real_agents`](test_real_agents.md) — proves the adapters against real binaries.
- [`shell-hook`](shell-hook.md) — what the entity registration calls.

## Last verified date

2026-12-05 — header purpose, the guaranteed-fallback claim and the supervision model read at this
revision. Not executed.
