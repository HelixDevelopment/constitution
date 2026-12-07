# test_decision_mutant_census_wording_r1_regression — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:34:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Method — greps over the REAL files, with control needles](#method-greps-over-the-real-files-with-control-needles)
- [What it pins](#what-it-pins)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/validation/test_decision_mutant_census_wording_r1_regression.sh` (74 lines).
Tests under test: the **documentation** of [`enumerate_decision_mutants`](enumerate_decision_mutants.md).

## Overview

A CON-159 regression guard for the **WORDING** of the decision-mutant census (review fsfix6 m1).

This is a documentation test, and it exists because the wording was a bluff. Because the census uses a
**closed** list of single-edit operators, it enumerates the decision points those operators **match**,
not every decision point of its targets — reviewer mutants Y1, Y2, Y8, Y9 and Y10 are real
decision-point mutants that no operator generates. Yet the tool docstring, the meta-test header and the
CON-158 tracker text said "every decision point" / "closes the class".

## Prerequisites

- `bash`, `grep`.
- The real files: the tool, the meta-test, and the CON-158 section of `docs/Issues.md`.

## Usage

```sh
bash test_decision_mutant_census_wording_r1_regression.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every check passed |
| `1` | at least one failed; the last line is the summary |

## Method — greps over the REAL files, with control needles

The header states the method precisely: it greps the real files, and each file is read with **control
needles** — a known heading or phrase that must be found — so a zero-hit result cannot be a blind grep
on a renamed file (§11.4.273).

That detail is the whole test. A wording guard without a positive control is a test that passes when
its target file is renamed, which is exactly when the overstated claim would go unnoticed.

## What it pins

- The overstating phrases ("every decision point", "closes the class") must **not** appear as claims
  about the census's coverage.
- The honest scope statement must be present, in the tool and in the documents that cite it.

## Edge cases

- Three files are in scope because the claim was made in three places. Fixing one leaves the other two
  asserting a coverage the tool does not have — and the drift between them is what a reader would
  believe.
- The guard asserts on **strings**, so a legitimate rewording requires editing the guard. That is
  intended: the wording is a claim, and changing a claim should be a visible change with a reviewer.
- It cannot detect a *new* overstatement phrased differently. That residual gap is a review
  responsibility, stated here rather than papered over.

## Internal behaviour

For each (file, forbidden phrase, required phrase, control needle) tuple: read the file, assert the
control needle is present (else FAIL as blind), then assert the forbidden phrase is absent and the
required wording is present → summary.

## Related scripts

- [`enumerate_decision_mutants`](enumerate_decision_mutants.md) — the tool whose scope this describes.
- [`test_enumerate_decision_mutants`](test_enumerate_decision_mutants.md) — the behavioural guard.
- §11.4.273 — the control-needle discipline the method follows.

## Last verified date

2026-12-05 — the whole file (74 lines) header, the review finding and the method read at this
revision. Not executed.
