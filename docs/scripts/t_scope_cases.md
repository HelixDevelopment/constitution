# t_scope_cases — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:51:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [The two directions, and why both are required](#the-two-directions-and-why-both-are-required)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/t_scope_cases.py` (341 lines).
Tests under test: `scope_render.py` and [`codegraph_scope_guard`](../codegraph_scope_guard.md).

## Overview

Behavioural tests for the scope tooling: test-first (§11.4.224) **golden-true / golden-false** cases
(§11.4.201) on a **REAL git fixture** ([`t_scope_fixture`](t_scope_fixture.md)), driving the tools
through their real invocation paths.

## Prerequisites

- `python3`, `git`, `node`, a built runner for the contract probe.

## Usage

```sh
python3 t_scope_cases.py                      # run all cases
```

Driven normally by [`run_scope_tests`](run_scope_tests.md).

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every case matched its expected verdict |
| non-zero | at least one case disagreed, named in the output |

## The two directions, and why both are required

- **golden-true** — a scope that violates a rule (a third-party file inside the index, a secret-class
  path, an own-org submodule contributing zero files, a count outside tolerance) must FAIL.
- **golden-false** — a compliant scope must PASS. Without these, a guard that refuses everything
  would score perfectly and make the index unusable.

The scope guard's failure mode in practice is not "misses a violation" but "refuses a legitimate
tree", because a hand-enumerated scope disagrees with the runner's own discovery. The golden-false
cases are what keep that disagreement visible.

## Edge cases

- **The fixture is a real super-repo.** Third-party classification walks `.gitmodules` and matches the
  remote URL organisation; a fake directory tree cannot produce that input, so a case built on one
  would test the guard's parsing of a shape production never sees.
- The **count tolerance** cases pin both ends: a count below tolerance (files silently dropped by the
  runner's built-in skips) and above (a class the project meant to exclude).
- Every "zero" assertion is control-needled (§11.4.273): the suite asserts the instrument *can* see a
  known-present file before asserting a zero, so a blind enumeration fails instead of passing.
- The suite never writes into a real project: the fixture is under `$TMPDIR`.

## Internal behaviour

Build the fixture once → for each case, render a scope, run the guard, and compare the verdict plus the
reported violation ids against the expectation → report per-case and exit.

## Related scripts

- [`t_scope_fixture`](t_scope_fixture.md) — the fixture builder.
- [`t_scope_mutations`](t_scope_mutations.md) — the falsifiability half.
- [`codegraph_scope_guard`](../codegraph_scope_guard.md) — the guard.

## Last verified date

2026-12-05 — the whole file's header and case class list read at this revision. Not executed.
