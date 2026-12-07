# cm_unchecked_throwing_call_ratchet_mutation_test — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T20:10:48Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes](#exit-codes)
- [The 11 cases](#the-11-cases)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Source: `constitution/scripts/gates/cm_unchecked_throwing_call_ratchet_mutation_test.sh`.
Gate under test: [`cm_unchecked_throwing_call_ratchet`](cm_unchecked_throwing_call_ratchet.md).

## Overview

The §1.1 paired mutation test for `CM-UNCHECKED-THROWING-CALL-RATCHET`. It proves
the ratchet is genuinely **load-bearing** in both directions, and that a census
which cannot run reports BLIND rather than a serene zero (§11.4.201(6)).

Every case runs in a disposable `mktemp -d` scratch project (§11.4.84); the real
tree is never touched, and the gate is exercised through its **real CLI** against
the **real `python3`** interpreter (no mocking, §11.4.289).

## Prerequisites

- `python3` on `PATH`.
- The gate present at `<root>/scripts/gates/cm_unchecked_throwing_call_ratchet.sh`.

## Usage

```sh
bash scripts/gates/cm_unchecked_throwing_call_ratchet_mutation_test.sh
bash scripts/gates/cm_unchecked_throwing_call_ratchet_mutation_test.sh --root /path/to/constitution
```

## Exit codes

| Status | Meaning |
| --- | --- |
| `0` | every mutation was caught; every control behaved as declared |
| `1` | at least one mutation survived (the gate is decoration) or a control misfired |
| `2` | the harness itself could not run (`python3` missing, no gate to copy) |

## The 11 cases

| Case | Asserts |
| --- | --- |
| M1 | a planted unguarded `open()` in a new file raises the count → **FAIL** `RATCHET_EXCEEDED` |
| M1b | removing that file → **PASS** (a ratchet that cannot be satisfied punishes the behaviour it wants) |
| M2 | a new **clean** file does not trip the ratchet (§11.4.201(1) false-positive guard) |
| M3 | a call **guarded** by `try/except` is not counted — the guard detection is real, not decoration |
| M4 | 60× `str.replace()` is **not** counted — regression guard for the measured 341-phantom-site carrier match |
| M5 | a **missing** baseline → FAIL with `RATCHET_BASELINE_MISSING`, never a silent pass |
| M6 | an **unparseable** baseline value → BLIND (exit 2) |
| M7 | `dir:` rows disagreeing with `TOTAL` → FAIL `BASELINE_DIR_SUM_MISMATCH` |
| M8 | an **empty population** → BLIND, not a clean zero |
| M9 | the **L1 fence** excludes `docs/qa` captured evidence |
| M10 | a **hollowed classifier** → BLIND, never a serene zero |

## Edge cases

M10 matters most. It rewrites the gate copy so the classifier matches nothing and
requires the result to be BLIND. Its first version **survived**: the planted
control probe used a *separate* hardcoded check instead of exercising the real
classifier, so hollowing the classifier left the probe green. That is precisely
§11.4.201(7)(b) — a needle must share the certified query's load-bearing
features or it certifies nothing. The probe now runs through the real
`Census`/`classify` path and M10 is caught.

M1b also caught a genuine gate defect: a legitimately clean tree produced an
empty `dirs.tsv` and the gate went BLIND — a false-positive refusal against the
cleanest possible tree.

## Internal behaviour

Each case seeds a baseline from a clean scratch tree via `--print-baseline`,
applies one mutation, runs the gate's real CLI, and asserts the **exit code** and
the specific reason token. A surviving mutation is reported `SURVIVED`, a
misfiring control `MISFIRED`; the final line is `MUTATION: PASS — N cases, 0
survived` or `MUTATION: FAIL`.

## Related scripts

- [`cm_unchecked_throwing_call_ratchet`](cm_unchecked_throwing_call_ratchet.md) — the gate.
- [`cm_python_lint_ratchet_mutation_test`](cm_python_lint_ratchet_mutation_test.md) — the sibling harness whose shape this copies.

## Last verified

2026-12-05 — `MUTATION: PASS — 11 cases, 0 survived`.
