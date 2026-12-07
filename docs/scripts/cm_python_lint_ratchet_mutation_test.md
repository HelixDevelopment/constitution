# cm_python_lint_ratchet_mutation_test — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:58:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Cases](#cases)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/gates/cm_python_lint_ratchet_mutation_test.sh`.
Gate under test: [`cm_python_lint_ratchet`](cm_python_lint_ratchet.md).

## Overview

The §1.1 paired mutation test for the Python-lint ratchet. It proves the ratchet is
load-bearing in BOTH directions: that new debt is caught, and that a clean tree, a
paid-down tree and a correctly fenced tree are NOT punished (a ratchet nobody can
satisfy gets disabled, which is worse than no ratchet).

## Prerequisites

- `ruff` and `python3` on `PATH`; the gate at `scripts/gates/cm_python_lint_ratchet.sh`.
- No network, no writes outside `mktemp -d`.

## Usage

```sh
bash scripts/gates/cm_python_lint_ratchet_mutation_test.sh
bash scripts/gates/cm_python_lint_ratchet_mutation_test.sh --root /some/checkout
```

## Cases

| Case | What it mutates | Expected |
| --- | --- | --- |
| M1 | a new file carrying genuine lint debt | **FAIL** (rc=1, `RATCHET_EXCEEDED`) |
| M1b | the same debt removed again | PASS (rc=0) — golden-FALSE |
| M2 | a new file that is clean | PASS (rc=0) — false-positive guard |
| M3 | the baseline file deleted | **FAIL** (`RATCHET_BASELINE_MISSING`) |
| M4 | a non-numeric baseline value | **BLIND** (rc=2) |
| M5 | `TOTAL` edited to disagree with the `dir:` sum | **FAIL** (`BASELINE_DIR_SUM_MISMATCH`) |
| M6 | the whole population removed | **BLIND** (rc=2) |
| M7 | debt planted under `docs/qa/` (fenced, class L1) | PASS (rc=0) |

## Exit codes

| Status | Meaning |
| --- | --- |
| `0` | every mutation was caught; every control behaved as declared |
| `1` | a mutation survived (the gate is decoration) or a control misfired |
| `2` | the harness itself could not run (no `ruff`/`python3`, no gate to copy) |

## Edge cases

- Each case builds a **disposable scratch project** with a copy of the real gate at
  `<scratch>/scripts/gates/`, so the gate's own "two levels up" root resolution is
  exercised the real way rather than through a special test-only path.
- M1's baseline is seeded from the scratch tree **before** the dirty file is added,
  which is what makes the growth a genuine delta rather than a fixed constant.
- The gate is driven through its real CLI against the real `ruff` binary; nothing is
  mocked (§11.4.289).

## Internal behaviour

`make_scratch` → seed baseline → mutate → run the gate → assert exit code **and** the
specific diagnostic string. Asserting only the exit code would let an unrelated
failure (say a config error) masquerade as the mutation being caught.

## Related scripts

- [`cm_python_lint_ratchet`](cm_python_lint_ratchet.md) — the gate.
- [`cm_script_docs_ratchet_mutation_test`](cm_script_docs_ratchet_mutation_test.md) —
  the sibling ratchet's paired test, whose shape this follows.

## Last verified date

2026-12-05 — run end-to-end: 8 cases, 0 survived.
