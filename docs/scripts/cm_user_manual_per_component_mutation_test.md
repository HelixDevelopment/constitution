# cm_user_manual_per_component_mutation_test.sh — the §1.1 proof that a tracked-incomplete manual still fails

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:19:00Z |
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

The paired mutation for `cm_user_manual_per_component.sh` (`CM-USER-MANUAL-PER-COMPONENT`, §11.4.257(a)).
The gate asserts every declared component has a real operator-usable user manual.

Six sub-cases on disposable scratch trees (§11.4.84 — never the real checkout):

| Case | Fixture | Required |
| --- | --- | --- |
| `T1` | golden-GOOD: two components, both manuals present and non-empty | PASS |
| `T2` | one manual's file deleted | FAIL |
| `T3` | restore | PASS again — the gate is not permanently bricked |
| `T4` | a manual truncated to zero bytes | FAIL |
| `T5` | only the `<!-- STATUS: INCOMPLETE -->` marker written | **FAIL** |
| `T6` | an **empty manifest** (zero declared components) | PASS |

This is the §11.4.257(a) member of the manual/guide/FAQ trio, and it shares the trio's sharpest rule with
`cm_guide_per_user_workflow_mutation_test.sh`: `T5` — **an honestly-tracked gap still fails**. §11.4.257's
standard is that a capability shipping *without its trio* is a violation, so marking the gap does not
discharge it. A gate that accepted the marker would let every component be "tracked" forever, which is the
§11.4.197 behaviour (started work parked indefinitely) the constitution forbids.

`T4` is the anti-bluff floor: a zero-byte file is the cheapest possible manual.

`T6` is the false-positive guard — a manifest declaring nothing must pass vacuously (§11.4.201(1)).

## Prerequisites

`bash`, `mktemp`, `truncate`/`:` and the gate, plus a manifest declaring the components. Everything runs in
a scratch tree.

## Usage examples

```bash
bash scripts/gates/cm_user_manual_per_component_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | all six sub-cases behaved as required |
| `1` | `MUTATION-TEST: <n> sub-case(s) FAILED` on stderr |
| `-` | **no environment/BLIND code** |

## What a FAIL means, and the top three causes

1. **`T5` passed** — the INCOMPLETE marker discharges the requirement, so no manual ever has to be
   written. This is the case the whole rule turns on.
2. **`T4` passed** — a zero-byte manual counts as a manual.
3. **`T6` failed** — a manifest declaring nothing is treated as a violation, refusing a legitimate project
   state (§11.4.201(1)).

## Related scripts

- `scripts/gates/cm_user_manual_per_component.sh` — the gate.
- `scripts/gates/cm_guide_per_user_workflow_mutation_test.sh`, `cm_faq_from_real_questions_mutation_test.sh` — the other two members of the §11.4.257 trio.
- `Constitution.md` §1.1, §11.4.257(a), §11.4.197, §11.4.201(1).

## Last verified

2026-12-05T05:19:00Z — read directly from `scripts/gates/cm_user_manual_per_component_mutation_test.sh`
(lines 1–36 and the tail). Not executed here.
