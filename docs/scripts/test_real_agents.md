# test_real_agents — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:33:00Z |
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

Source: `constitution/scripts/label-sync/adapters/tests/test_real_agents.sh` (199 lines).
Tests under test: the CLI-agent adapters; produces the evidence behind
`docs/label-sync/ADAPTERS.md`.

## Overview

Runs the **REAL installed CLI agents** against the adapters. This is the evidence behind the
`TESTED` and `SCHEMA-ONLY` levels in `docs/label-sync/ADAPTERS.md` — the distinction exists because a
schema-conformant adapter is not a working adapter.

Each agent is sandboxed: `HOME` and every XDG dir point at a temp dir, the state dir is a temp
`LABEL_SYNC_DIR`, and the LLM endpoint is a **local** fake
([`fake_openai`](fake_openai.md)) so a real turn runs with no network and no credentials.

## Prerequisites

- `bash`, `jq`, `python3`.
- `crush` and/or `aider` actually installed — the suite records `SKIP`, not `PASS`, for an agent that
  is absent.

## Usage

```sh
bash scripts/label-sync/adapters/tests/test_real_agents.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every *present* agent passed |
| `1` | at least one present agent failed |

An absent agent is a **SKIP with a reason**, never a pass. A suite that reported absence as success
would let the adapter levels in the docs stay permanently "TESTED" while nothing was ever run — the
§11.4.1 absence-of-error bluff in its most ordinary form.

## Edge cases

- **The sandbox is per agent.** HOME, XDG dirs, the label state dir and the LLM endpoint all point at
  temp paths. Without that, the test writes into the operator's real agent config and real label
  bus — an unacceptable side effect for a documentation test.
- **The fake server answers the first tool-offering request with one `ls` call.** That call is what
  makes a `PreToolUse`-only adapter (Crush) emit an event at all, so a fake that only returned text
  would prove nothing.
- A green run proves the **wiring** (the agent launches, fires its hook, the hook reaches the bus).
  It does not prove the agent works against a real provider, and the docs record that distinction.
- Real agents are slow and interactive; the suite bounds each run rather than waiting for a prompt.

## Internal behaviour

Per agent: create a temp sandbox → install the adapter config into it → start the fake endpoint →
run the agent with a trivial task → wait for the hook to have written a bus entity → assert the
entity's fields → tear down.

## Related scripts

- [`fake_openai`](fake_openai.md) — the local endpoint.
- [`crush-hook`](crush-hook.md), [`aider-labelled`](aider-labelled.md),
  [`label-agent-run`](label-agent-run.md) — the adapters exercised.
- `docs/label-sync/ADAPTERS.md` — the levels this run substantiates.

## Last verified date

2026-12-05 — header purpose, the sandbox list and the SKIP-not-PASS rule read at this revision. Not
executed.
