# fake_openai — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:31:00Z |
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

Source: `constitution/scripts/label-sync/adapters/tests/fake_openai.py` (38 lines).
Used by: [`test_real_agents`](test_real_agents.md).

## Overview

A tiny **local** OpenAI-compatible chat-completions server, used *only* by the real-agent test so a
real agent binary (crush, aider) can run a real turn with **no network and no credentials**.

Behaviour: the first request that offers tools answers with **one `ls` tool call** (so the agent's
`PreToolUse` hook fires); every other request answers `done`.

That one line is the whole test design: the tool call is what makes a `PreToolUse`-only adapter
(Crush) emit an event at all. A fake server that only returned text would test the adapter's
non-event path and prove nothing.

## Prerequisites

- `python3` (standard library only).
- A free loopback port, chosen by the caller.

## Usage

Started by `test_real_agents.sh`; not intended for interactive use.

## Exit codes / failure contract

It is a server: it runs until killed. The contract that matters is what it **refuses** to be:

- It is **not** evidence that an agent works against a real provider. It proves the adapter wiring —
  that the agent launches, fires its hook, and the hook reaches the label bus.
- It never makes a network call and never reads a credential. A test that needs a real model belongs
  in a different, explicitly-labelled test.

## Edge cases

- **First-request-only tool call.** An agent that retries would get `done` on the second request; that
  is intentional, so a stuck retry loop terminates instead of hammering the fake.
- The `ls` tool call is chosen because it is harmless and universally available. A generated file or
  a shell execution would make the test's blast radius depend on the agent's sandboxing.
- Streaming: the server answers whole responses. An agent that requires streaming would fail here;
  the level in `docs/label-sync/ADAPTERS.md` records which agents were proven and which are
  schema-only.

## Internal behaviour

Bind loopback → serve `POST /v1/chat/completions` → on the first tool-offering request return a
single `ls` tool call → otherwise return `done` → log nothing sensitive.

## Related scripts

- [`test_real_agents`](test_real_agents.md) — the only caller; sandboxes HOME, XDG dirs and the label
  state dir, and points the agent's endpoint at this server.
- `docs/label-sync/ADAPTERS.md` — the TESTED / SCHEMA-ONLY levels this enables.

## Last verified date

2026-12-05 — the whole file (38 lines) docstring read at this revision. Not executed.
