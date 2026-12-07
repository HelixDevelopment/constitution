# test_enumerate_decision_mutants_r2_regression — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:31:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [n1 — leaked processes poisoned the next mutant](#n1-leaked-processes-poisoned-the-next-mutant)
- [n2 — a stale "equivalent" became a false exemption](#n2-a-stale-equivalent-became-a-false-exemption)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/validation/test_enumerate_decision_mutants_r2_regression.sh` (165 lines).
Tests under test: [`enumerate_decision_mutants`](enumerate_decision_mutants.md).

## Overview

A CON-162 regression guard for the decision-mutant census, covering two review findings (fsfix6 nits
n1 and n2). Both are the kind of defect that makes a census report trustworthy-looking and wrong.

## Prerequisites

- `bash`, `python3`, the census tool.

## Usage

```sh
bash scripts/validation/test_enumerate_decision_mutants_r2_regression.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | both regressions are held |
| `1` | at least one regressed; the last line is the summary |

## n1 — leaked processes poisoned the next mutant

The finding, verbatim from the header: `run_bounded` killed only its own process **group** on a
timeout, but GNU `timeout` starts a **new** process group, so its children kept running for up to
**125 s** into the next mutant.

Consequence: mutant N's test process is still alive while mutant N+1 runs. The census then reports a
KILL that may have been produced by the wrong process — a false kill, which is worse than a survivor
because it hides a hole.

The fix: every process of the run's **session** is killed, with the session id kept across `setpgid`.
The guard asserts that no survivor process remains after a timeout.

## n2 — a stale "equivalent" became a false exemption

The finding: a ledger entry went STALE only when its key was no longer generated. An entry whose
mutant is later **KILLED** — making its equivalence proof false — was accepted **silently** within the
same run.

Consequence: a mutant that the tests now catch is still listed as equivalent-and-exempt, so the census
can never report the improvement, and a regression that un-kills it is invisible.

The fix: `is_stale_killed()` flags such entries.

## Edge cases

- Both findings are about **state carried between mutants** (processes, ledger rows). A guard for that
  cannot be a static check: it has to run the tool and inspect what remained.
- The 125-second horizon is why this regression test is bounded rather than instant; keeping it fast
  requires a short timeout in the fixture, not a shorter kill window.
- A ledger entry that is both stale-killed and stale-generated is one finding, not two; the assertion
  is on the classification, not the count.

## Internal behaviour

Fixtures that provoke a timeout and a killed-equivalent mutant → run the census's bounded runner →
assert no surviving processes and that the stale-killed entry is flagged → summary.

## Related scripts

- [`enumerate_decision_mutants`](enumerate_decision_mutants.md) — the tool.
- [`test_enumerate_decision_mutants`](test_enumerate_decision_mutants.md) — the fast structural guard.
- §11.4.201 — the guard-honesty discipline both findings belong to.

## Last verified date

2026-12-05 — the whole file's header findings n1 and n2 read at this revision. Not executed.
