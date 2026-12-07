# test_enumerate_decision_mutants — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:29:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [The control needle is the point of check 2](#the-control-needle-is-the-point-of-check-2)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/validation/test_enumerate_decision_mutants.sh` (50 lines).
Tests under test: [`enumerate_decision_mutants`](enumerate_decision_mutants.md).

## Overview

A **fast** guard for the decision-mutant census (CON-158 / CON-147 round 6, §11.4.274). The census
itself runs every mutant against its regression test and **takes hours**, so it is not run here.

This test checks the parts that need no mutant run:

1. the **operator self-test** passes;
2. `--list` **enumerates mutants for every target**, with a **control needle** — a known decision point
   of each target must be listed;
3. every key in the **equivalence ledger is still generated** (a ledger entry for a decision point that
   no longer exists is STALE);
4. every ledger entry **carries a proof**.

## Prerequisites

- `bash`, `python3`, the census tool and its targets.

## Usage

```sh
bash scripts/validation/test_enumerate_decision_mutants.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every check passed |
| `1` | at least one failed; the last line is the summary |

## The control needle is the point of check 2

"The operator self-test passes" and "`--list` produced output" are both satisfiable by a tool that
enumerates **nothing**. Check 2 requires a *known* decision point of each target to appear in the
output, so an empty or narrowed enumeration fails instead of passing quietly (§11.4.273).

## Edge cases

- **A stale ledger entry is a failure, not noise.** The ledger records mutants proven equivalent; if
  the decision point has been edited away, the proof refers to code that no longer exists, and the
  entry silently grows the set of "not our problem" mutants.
- **An entry without a proof is a failure.** "Equivalent" is a claim; the ledger must carry the reason,
  otherwise a survivor has been relabelled rather than investigated.
- This guard deliberately does **not** run mutants: keeping it in seconds is what lets it run on every
  change. The census stays a scheduled, hours-long job.
- The tool is invoked with its own default operator list; passing a different list here would test a
  configuration production never uses.

## Internal behaviour

Run the operator self-test → run `--list` → for each target assert a known decision point appears →
parse the equivalence ledger → for each key assert it is still generated and carries a proof → print
per-check PASS/FAIL and a summary.

## Related scripts

- [`enumerate_decision_mutants`](enumerate_decision_mutants.md) — the tool.
- [`test_enumerate_decision_mutants_r2_regression`](test_enumerate_decision_mutants_r2_regression.md)
  — the n1/n2 regression guard for the tool's process cleanup and staleness rule.
- [`test_decision_mutant_census_wording_r1_regression`](test_decision_mutant_census_wording_r1_regression.md)
  — the honest-scope wording guard.

## Last verified date

2026-12-05 — the whole file (50 lines) header requirement list read at this revision. Not executed.
