# _edit_config — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:12:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Sharp edges](#sharp-edges)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/label-sync/adapters/_edit_config.py` (449 lines).
Tests: `scripts/label-sync/adapters/tests/test_adapters.sh`.

## Overview

The config editor behind `install_adapters.sh`, called once per agent. It idempotently adds or
removes the label-sync adapter wiring in **one** agent config file.

Its design rule, from the docstring: it validates **BEFORE and AFTER** — "it refuses to touch a file
it cannot parse and refuses to write a result it cannot parse". That single decision is what makes it
safe to run against an operator's hand-written agent config.

## Prerequisites

- `python3` (standard library).
- The agent's config file (and, for some agents, its parent directory) existing.

## Usage

Invoked by `install_adapters.sh`; not usually called by hand.

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | wiring applied (or already correct — idempotent) |
| non-zero | refused: the file could not be parsed, or the result would not parse |

**A refusal leaves the file byte-identical.** The failure mode of a config editor is a half-written
config that the agent then refuses to start with; validating the would-be result in memory before
writing is the only way to make that impossible.

## Edge cases

- **A file that does not parse is left alone**, not "repaired". An agent config with comments in a
  format the parser does not accept (or a newer schema) is the operator's, and guessing a rewrite
  would destroy it.
- **Idempotency is a behaviour, not a promise**: running twice must produce a byte-identical file,
  and the second run reports "unchanged" rather than rewriting. A no-op write still updates mtimes
  and can confuse a file watcher.
- **Removal is symmetric.** The same editor supports removing the wiring, so an uninstall cannot
  leave a dangling key that makes the agent fail to start.
- JSON with a trailing comma, a JSONC comment, or a diff-shaped key is not "almost valid": the after-
  parse check rejects it rather than writing something that only some agents accept.

## Internal behaviour

Detect the config format → parse to a structure → apply the additive/removal edit → serialise in
memory → re-parse the serialised text (the after-check) → write atomically (temp + rename) → report.

## Sharp edges

- Never write a config through a symlink check that resolves the link: the adapter must edit the file
  the agent reads, and a chained symlink already has enough ways to go wrong.
- The editor does not merge with a concurrent writer. Two installers racing on the same config need
  the caller's lock; the editor is deliberately single-shot.

## Related scripts

- [`prove_adapter_mutations`](prove_adapter_mutations.md) — the mutation proof over the adapters and
  `install_adapters.sh`.
- [`label-agent-run`](label-agent-run.md) — the generic fallback adapter for agents with no hooks.
- [`test_real_agents`](test_real_agents.md) — the real-agent evidence behind the adapter levels.

## Last verified date

2026-12-05 — docstring purpose, the before/after validation rule and the refusal semantics read at
this revision. Not executed.
