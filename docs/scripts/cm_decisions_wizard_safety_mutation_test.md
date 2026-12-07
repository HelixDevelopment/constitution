# cm_decisions_wizard_safety_mutation_test.sh — the §1.1 proof that the decisions wizard cannot be made unsafe

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:38:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_decisions_wizard_safety.sh` (`CM-DECISIONS-WIZARD-SAFETY`). The gate
asserts the wizard (`scripts/decisions/constitution_decisions.sh`) keeps the safety properties of
the §11.4.279–§11.4.285 decision layer: it must not enable enforcement before calibration, must not
write a threshold outside the declared floor, and must not treat an absent decision model as
usable.

The test's shape is deliberately minimal and reads as a template worth copying: **baseline first,
then one unsafe behaviour per mutant.**

1. The **real wizard** must PASS — a mutation test on a red baseline proves nothing.
2. Each mutant copies the real wizard into a `mktemp` dir and **adds** one unsafe behaviour (it does
   not delete a string the gate greps for).
3. The gate, re-pointed at the mutant via `DECISIONS_CLI`, must **not** PASS it.

## Prerequisites

`bash`, `mktemp`, the real wizard, and the gate. The real wizard is never modified — only copies,
and the gate is pointed at them by environment variable.

## Usage examples

```bash
bash scripts/gates/cm_decisions_wizard_safety_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | baseline PASSed and every mutant was killed |
| `1` | a mutant SURVIVED, or the baseline did not PASS |
| `-` | **no environment/BLIND code** |

**Finding — no `2`.** A missing wizard or an unwritable temp dir is reported as `1`, i.e. as "the
gate is unsafe", which is the most alarming possible reading of a harness problem. Reported to the
conductor. Each case prints `killed  <case> (rc=<n>: <first 140 bytes of gate output>)` or
`SURVIVED <case>`.

## What a FAIL means, and the top three causes

1. **A mutant SURVIVED** — the unsafe behaviour is not one the gate actually inspects. Given the
   wizard mediates §11.4.285 calibration, a survivor here means someone can reach enforce mode
   without the measured agreement the anchor requires.
2. **The baseline did not PASS** — the shipped wizard already violates a rule the gate enforces.
   Fix the wizard; do not relax the gate to make this test green.
3. **A mutant "passed" because `DECISIONS_CLI` was ignored** — the gate fell back to the real
   wizard and judged that instead. A mutant that never ran proves nothing.

## Related scripts

- `scripts/gates/cm_decisions_wizard_safety.sh` — the gate.
- `scripts/gates/cm_decisions_override_valid_mutation_test.sh` — the sibling pair for the override file the wizard writes.
- `scripts/decisions/constitution_decisions.sh` — the wizard.
- `Constitution.md` §1.1, §11.4.283, §11.4.284, §11.4.285.

## Last verified

2026-12-05T03:38:00Z — read directly from
`scripts/gates/cm_decisions_wizard_safety_mutation_test.sh` (lines 1–12 and the `killed` helper). Not executed here.
