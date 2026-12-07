# run_scope_tests — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:49:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Why behaviour and mutation are one entry point](#why-behaviour-and-mutation-are-one-entry-point)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/run_scope_tests.sh` (64 lines).
Runs: [`t_scope_cases`](t_scope_cases.md) (behaviour) and [`t_scope_mutations`](t_scope_mutations.md)
(paired §1.1 mutations).

## Overview

One entry point for the CodeGraph scope-tooling suite, optionally repeated. It exists so the two halves
— behaviour and falsifiability — are run as one command with one verdict.

## Prerequisites

- `bash`, `python3`, `git`, `node` (the scope guard enumerates through the runner's own discovery).
- A built runner (`lib/dist`) for the guard's contract probe; the suite is fixture-driven otherwise.

## Usage

```sh
bash scripts/codegraph/tests/run_scope_tests.sh [--repeat N]
```

`--repeat N` re-runs the whole suite N times. That is the §11.4.50 determinism check applied to the
suite itself: a scope verdict that differs between two runs over the same fixture is not a verdict.

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every case and every mutation behaved as required |
| non-zero | a case failed, or a mutant survived |

## Why behaviour and mutation are one entry point

Running them separately is how a suite ends up 3 000 lines of green cases whose checks are all
falsifiable-by-nobody. A mutant that survives means a case cannot fail, and the combined entry point
makes that a failing build rather than a separate job someone has to remember.

## Edge cases

- The suite builds a **real git fixture** with real submodules (local bare remotes, cloned and
  initialised recursively) via [`t_scope_fixture`](t_scope_fixture.md). That is deliberate: a
  hand-made directory tree cannot reproduce `.gitmodules`-derived third-party classification, which is
  exactly what the scope guard tests.
- The fixture lives under `$TMPDIR` and is removed on exit; a leftover fixture would be indexed by a
  later scope run and change its count.
- `--repeat` multiplies runtime; use it at the gate, not in a tight loop.
- A missing `node` makes the guard's enumeration impossible — the guard's own contract check must FAIL
  (blindness is a failure), not skip.

## Internal behaviour

Resolve the repo root → build/refresh the fixture → run the behaviour cases → run the mutation
harness → optionally repeat the pair → aggregate and exit.

## Related scripts

- [`t_scope_cases`](t_scope_cases.md), [`t_scope_mutations`](t_scope_mutations.md),
  [`t_scope_fixture`](t_scope_fixture.md) — the three parts.
- [`codegraph_scope_guard`](../codegraph_scope_guard.md) — the tool under test.
- [`lib_test`](lib_test.md) — the shared output discipline.

## Last verified date

2026-12-05 — the whole file (64 lines) header and the repeat contract read at this revision. Not
executed.
