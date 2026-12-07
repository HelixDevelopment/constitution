# guard-branch-consistency — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:24:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [What it blocks](#what-it-blocks)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases and the honest coverage boundary](#edge-cases-and-the-honest-coverage-boundary)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/hooks/guard-branch-consistency.sh` (352 lines).
Tests: `constitution/scripts/hooks/test_guard_branch_consistency.sh`.

## Overview

The **preventive** layer of §11.4.181: an ad-hoc, unregistered `feature/*` branch is made
impossible to *create*. The pre-build gate `CM-BRANCH-NAME-CONSISTENCY` is the **detective** layer —
it catches a divergent branch after it exists. The header frames the pair as the operator's "this
can NEVER happen" ask plus the §11.4.109 anti-forgetting argument: a rule the orchestrator forgets
to paste is not enforcement (lines 8-12).

## What it blocks

A manual git feature-branch create whose name is **not** a registered `logic_groups.destination` in
the workable-items DB, in each of the spaced (`-b NAME`), glued (`-bNAME`) and =-joined
(`--branch=NAME`) shapes (lines 18-27):

- `git checkout -b|-B|--branch|--orphan feature/<name>`
- `git switch -c|-C|--create|--orphan feature/<name>`
- `git branch [-f|--force] feature/<name>`
- `git worktree add … -b|-B feature/<name>`
- `git fetch|push … <src>:[refs/heads/]feature/<name>` (refspec create)

A **delete** (`git branch -d/-D`, a bare-src `push …:refs/heads/feature/<name>`), a plain **list**,
or any non-feature branch is untouched. That carve-out is deliberate: reconciliation (§11.4.181(4))
merges and deletes, never force-creates, so those paths stay open.

## Prerequisites

- `bash`, `jq`, and a readable workable-items DB.
- Registered as a `PreToolUse` hook.

## Usage

The harness invokes it. PreToolUse JSON on stdin; the command is at `.tool_input.command`.

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | allow — permitted create, or a path this hook does not cover |
| `2` | BLOCK — the create is unregistered; the refusal names the registered alternatives |
| other | non-blocking error (never used) |

## Edge cases and the honest coverage boundary

The header states the coverage limit as a first-class fact (lines 29-44), because a hook that
overstates its reach is worse than one that states it:

**Caught:** literal `feature/<name>` creates; a create whose name is a `$(…)`/backtick
command-substitution, or a same-segment variable **when the segment itself contains `feature/`**; a
create embedded in a will-execute `$(…)`/backtick substitution (both fail-closed BLOCK).

**Not caught:** a cross-segment variable whose value is not literally in the git segment
(`b=feature/x; git checkout -b $b`), `eval`, base64/`printf`-encoded indirection, or any other name
a static scan cannot resolve.

The header then names the real enforcement boundary: the L1/L2 detective gate
`CM-BRANCH-NAME-CONSISTENCY` inspects real `refs/heads/feature/*` state regardless of **how** a
branch was created. This hook is defence-in-depth.

## Internal behaviour

Extract the command → decide whether it is a create form (spaced / glued / =-joined) → extract the
candidate branch name → resolve it against the registry's registered destinations → allow, or block
with the registered names. Unresolvable names inside a covered shape fail closed.

## Related scripts

- [`guard-work-track-binding`](guard-work-track-binding.md) — the file-placement guard that closes
  the "commit onto an existing branch" gap this one cannot see.
- [`guard-track-branch-label`](guard-track-branch-label.md) — dispatch-label guard.
- [`test_guard_branch_consistency`](test_guard_branch_consistency.md) — the suite.

## Last verified date

2026-12-05 — blocked forms, carve-outs and the honest-coverage paragraph read at this revision. Not
executed.
