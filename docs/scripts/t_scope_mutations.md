# t_scope_mutations — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:55:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Why the scope tooling specifically needs this](#why-the-scope-tooling-specifically-needs-this)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/t_scope_mutations.py` (226 lines).
Proves: [`t_scope_cases`](t_scope_cases.md) is load-bearing, for
`scope_render.py` and [`codegraph_scope_guard`](../codegraph_scope_guard.md).

## Overview

Paired §1.1 mutations for the CodeGraph scope tooling: "prove every load-bearing check of
`scope_render.py` / `codegraph_scope_guard.py` is **FALSIFIABLE**: each mutation disables [one check]"
(header).

A check that no mutation can disable is a check that cannot fail — decoration. This file is where that
claim is made mechanical for the scope tooling, which is the tooling that decides what gets indexed.

## Prerequisites

- `python3`, `git`, `node`, a built runner.
- The fixture from [`t_scope_fixture`](t_scope_fixture.md).

## Usage

Driven by [`run_scope_tests`](run_scope_tests.md).

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every mutation caused its named case(s) to FAIL (mutant killed) |
| non-zero | a mutant survived — a case is blind to the hole it re-opens |

## Why the scope tooling specifically needs this

The scope guard's job is to make the indexed file set equal the mandated scope. Its failure modes are
silent: a guard whose `own_org_empty` check never fires reports a clean scope while an own-org
submodule is entirely absent from the index — the index still builds, queries still answer, and the
only symptom is a missing answer months later. A mutation is the only way to show the check fires.

## Edge cases

- **Mutations are applied to a COPY** of the tooling, never the tracked tree. A leftover mutant in
  `scripts/codegraph/` would change what the project actually indexes.
- Each mutation must be a **single, exactly-once edit**. An edit that matches twice either applies
  ambiguously or silently applies to the wrong place; the harness must refuse both (the sibling
  mutation harnesses exit 2 on "anchor not exactly once").
- A mutation that makes the tool crash (a syntax or import error) is not a kill: the case fails for
  the wrong reason. Mutations must leave a *running but wrong* tool.
- A mutation whose target check has since been renamed must fail loudly as stale, not pass silently.

## Internal behaviour

For each mutation: copy the tooling, apply the edit (exactly once), run the named cases, require FAIL,
record the kill → summarise with the ids that survived.

## Related scripts

- [`t_scope_cases`](t_scope_cases.md) — the oracle.
- [`run_scope_tests`](run_scope_tests.md) — the combined entry point.
- [`codegraph_scope_guard`](../codegraph_scope_guard.md) — the guard whose checks are mutated.

## Last verified date

2026-12-05 — the whole file's header and purpose read at this revision. Not executed.
