# meta_test_verification — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:17:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [The property that makes it safe: the checked tree is never modified](#the-property-that-makes-it-safe-the-checked-tree-is-never-modified)
- [Edge cases — the two mutations must be *real*](#edge-cases-the-two-mutations-must-be-real)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/validation/meta_test_verification.sh` (142 lines).
Tests: `test_meta_test_verification_r1_regression.sh`.
Gate under proof: [`run_verification`](run_verification.md).

## Overview

The paired mutation proving the verification gate actually catches regressions (§1.1). It mutates the
gate and requires the gate to FAIL; a gate that stays green under a real defect is decoration.

## Prerequisites

- `bash`, `mktemp`, the constitution tree.

## Usage

```sh
bash scripts/validation/meta_test_verification.sh
```

The last line is the summary line.

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | both mutations behaved as required (the gate FAILED when weakened) |
| `1` | a mutation was not caught — the gate is a bluff |

## The property that makes it safe: the checked tree is never modified

CON-158 changed the method, and the reason is worth carrying: each mutation runs on a **scratch root
under `$TMPDIR`** (`mktemp -d`) containing a **copy** of `run_verification.sh` plus one symlink per real
submodule. The header states the consequence — "a stop at any moment (TERM, KILL) cannot leave a
renamed submodule or an edited tracked gate behind; the scratch root is removed on exit."

An earlier version renamed a real submodule and edited a tracked gate in place. A `TERM` mid-run then
left the constitution tree with a renamed submodule and a weakened gate — a mutation harness that can
corrupt the tree it is testing, and the corruption looks exactly like a real change to any later
reviewer.

## Edge cases — the two mutations must be *real*

- A mutation must produce a **weakened gate that still parses**. A syntax error also makes the run
  fail, and scoring that as a kill proves the shell caught a typo, not that the gate caught a defect.
- A gate that always fails would also "catch" every mutation. The suite therefore also requires the
  unmutated gate to PASS, so "always red" cannot be mistaken for a working detector.
- Symlinking the real submodules (rather than copying them) keeps the scratch run honest about the
  real inputs while leaving the originals untouched; the symlink list is per-checkout, so a new
  submodule must be added there or it will be invisible to the meta-test.
- The summary line must be **last** (CON-156 class, review R2-F5-A): a consumer that reads the final
  line to decide PASS would otherwise read a trailing diagnostic.

## Internal behaviour

Create the scratch root → copy the gate + symlink the submodules → apply mutation 1 → run the gate,
require FAIL → apply mutation 2 → run, require FAIL → run the unmutated gate, require PASS →
`trap`-remove the scratch root → print the summary.

## Related scripts

- [`run_verification`](run_verification.md) — the gate under test.
- [`test_meta_test_verification_r1_regression`](test_meta_test_verification_r1_regression.md) — the
  regression suite that pins this meta-test's own decision points.
- [`test_decision_mutant_census_wording_r1_regression`](test_decision_mutant_census_wording_r1_regression.md)
  — the wording guard on the mutant census.

## Last verified date

2026-12-05 — header method, the scratch-root discipline and the mutation realism rules read at this
revision. Not executed.
