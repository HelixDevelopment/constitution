# action_prefix_expand — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:14:00Z |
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

Source: `constitution/scripts/hooks/action_prefix_expand.sh` (170 lines).
Tests: covered by the label/prefix hook suites in `scripts/hooks/` and
`scripts/constitution_ext/`; no dedicated `test_action_prefix_expand.sh` exists on disk.

## Overview

Layer 2 of the universal `ACTION_NAME ::` prompt-prefix system (§11.4.140), implemented as a
Claude Code `UserPromptSubmit` hook. The header frames it as the §11.4.109 anti-forgetting pattern
applied to prompt prefixes: "the expansion holds even if the model's recall lapses, because this
hook rewrites/augments the prompt deterministically BEFORE the model sees it" (lines 6-9).

Three outcomes, from the behaviour block (lines 26-36):

| Input | Action |
| --- | --- |
| a **registered** action prefix | inject `additionalContext` = the expansion + rules + the residual task framing |
| no match, or an escape | empty stdout — the prompt passes through unchanged |
| an **unknown grammar-shaped** token | inject a clarify note (§11.4.66 / §11.4.105): "this looks like an action prefix but is not registered; ask which was meant; do not invent an expansion (§11.4.6)" |
| any internal error | **fail-open** to pass-through plus a one-line stderr note |

## Prerequisites

- `bash`, `jq`.
- `$HELIX_ACTION_REGISTRY` (optional) to override the registry path (§11.4.28 decoupling).
- Registered as a `UserPromptSubmit` hook. Until then it never runs.

## Usage

The harness invokes it. The user's prompt arrives at `.prompt` in the event JSON on stdin.

## Exit codes / failure contract

| Status | Body | Effect |
| --- | --- | --- |
| `0` + JSON | `{"hookSpecificOutput":{"hookEventName":"UserPromptSubmit","additionalContext":"…"}}` | context is **added** discreetly |
| `0` + empty stdout | — | no-op; prompt unchanged |
| `2` | — | would **block the prompt — never used** |

The contract is deliberate on two points. First, the JSON form is used instead of plain stdout
because plain stdout is also added as context but *more visibly* (lines 19-24). Second, this hook
must never reject a user's prompt: `exit 2` is documented as unreachable, and every error path
degrades to pass-through. That is an intentional **fail-open** — the opposite of the guard-hook
convention in this directory — and it is correct here because the failure mode of a prompt-prefix
expander must not be "the operator's prompt disappears".

## Edge cases

- An unregistered token that *looks* like a prefix still produces output: a clarify note, not an
  invented expansion. Inventing one would be a §11.4.6 guess encoded into context.
- A malformed event (no `.prompt`, truncated JSON) is an internal error → pass-through, not a
  refusal.
- The hook is read-only: "Side-effects: None beyond reading the registry" (lines 44-46).

## Internal behaviour

Parse `.prompt` → look the leading token up in the registry → either emit `additionalContext`, emit
the clarify note, or emit nothing. The residual task framing is appended so the model still
receives the rest of the operator's sentence as the thing to act on.

## Related scripts

- [`guard-track-branch-label`](guard-track-branch-label.md) — the §11.4.182 label guard, the
  block-on-violation counterpart in the same hook family.
- [`guard-forbidden-commands`](guard-forbidden-commands.md) — same hook mechanics, opposite
  failure posture (fail-closed on a forbidden command).
- Action-prefix registry and dispatcher under `scripts/constitution_ext/`.

## Last verified date

2026-12-05 — header, contract block and behaviour list read at this revision. Not executed while
writing this guide.
