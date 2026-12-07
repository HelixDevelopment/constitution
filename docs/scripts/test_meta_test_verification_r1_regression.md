# test_meta_test_verification_r1_regression — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:36:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Why "stopped at any moment" is a test, not a nicety](#why-stopped-at-any-moment-is-a-test-not-a-nicety)
- [Why "a weakened gate that parses" is a test](#why-a-weakened-gate-that-parses-is-a-test)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/validation/test_meta_test_verification_r1_regression.sh` (574 lines).
Tests under test: [`meta_test_verification`](meta_test_verification.md) — the paired-mutation meta-test
of [`run_verification`](run_verification.md).

## Overview

A CON-158 regression guard for the meta-test itself. It pins the properties that make a mutation
harness trustworthy, each of which was a review finding:

| Property | Pinned by |
| --- | --- |
| the meta-test **never changes the tree it checks** — no renamed submodule, no edited tracked gate — even when stopped with `TERM` or `KILL` at any moment | the scratch-root discipline |
| it **writes only under `$TMPDIR`** | path assertions |
| its mutations are **real** — a weakened gate that still parses, not a syntax error | mutation shape |
| it **fails** when the gate is blind to a missing required submodule, or always fails | the two blindness mutants |
| on its PASS path the **summary line is printed last** (CON-156 class, review R2-F5-A) | output-order assertion |

## Prerequisites

- `bash`, `mktemp`, the meta-test and the gate it mutates.

## Usage

```sh
bash scripts/validation/test_meta_test_verification_r1_regression.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every property held |
| `1` | at least one regressed |

## Why "stopped at any moment" is a test, not a nicety

An earlier version renamed a real submodule and edited a tracked gate in place. A `TERM` mid-run left
the constitution tree with a renamed submodule and a weakened gate — corruption that any later reviewer
would read as a real change. The regression feeds `TERM` and `KILL` at the worst moments and then
asserts the tree is byte-identical.

## Why "a weakened gate that parses" is a test

A syntactically broken gate also fails, so scoring that as a kill proves the shell caught a typo. The
mutations must leave a gate that runs and is *wrong* — which is the only shape that tests whether the
meta-test can detect a wrong gate.

## Edge cases

- Round 5 (CON-158 review round 4, finding F1: reviewer mutants Ma and Mb survived) required **every
  decision point of the meta-test** to have its own guard. The file's purpose list is that inventory;
  adding a decision point without an entry re-opens F1.
- The summary-last assertion protects consumers that read the final line to decide PASS.
- The regression runs the meta-test, so it is slow relative to a static check; that cost is the price
  of testing a harness that can corrupt the tree.

## Internal behaviour

Copy the meta-test and the gate to a temp area → run the meta-test under induced `TERM`/`KILL` →
assert the tree is unchanged and nothing was written outside `$TMPDIR` → run the blindness mutants →
assert FAIL → assert the PASS path's last line is the summary.

## Related scripts

- [`meta_test_verification`](meta_test_verification.md) — the harness under guard.
- [`run_verification`](run_verification.md) — the gate it proves.
- [`enumerate_decision_mutants`](enumerate_decision_mutants.md) — the related census.

## Last verified date

2026-12-05 — header purpose list, the F1 note and the property table read at this revision. Not
executed.
