# cm_dependency_register_verdicts_mutation_test.sh — the §1.1 proof that a name collision cannot resolve VERIFIED

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The named flip and the surgical guard](#the-named-flip-and-the-surgical-guard)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_dependency_register_verdicts.sh` (`CM-DEPENDENCY-REGISTER-VERDICTS`,
§11.4.270, T232). The gate asserts the existence-verdict register: every claimed dependency carries a
closed-set verdict (`VERIFIED` / `AMBIGUOUS` / `UNVERIFIED`) with citable evidence, and a name
collision resolves `AMBIGUOUS`, never `VERIFIED`.

The mutation is behavioural and lives in one function, `dr_resolve`: it **collapses the description
axis**, so a name match alone resolves `VERIFIED`. The header names the measured failure this
re-introduces — finding A-001: **2 of the 21 externally named tools carry a real project's name
while doing an unrelated job**, and a resolver that matches on the name alone admits exactly those.

## The named flip and the surgical guard

| Requirement | Assertion |
| --- | --- |
| MUST flip PASS → FAIL | `DRV-A4-NAME-COLLISION-AMBIGUOUS` |
| MUST stay PASS | `DRV-A2-VERDICT-CLOSED-SET` |
| MUST stay PASS | `DRV-A3-EVIDENCE-FIELD` |
| MUST stay PASS | `DRV-A5-EXACT-MATCH-VERIFIED` |

`DRV-A5` is the interesting one and the header says why: it stays green **under this mutation**,
which is precisely why `A4` has to exist as a separate assertion. An exact match is still a
legitimate `VERIFIED`; only the *collision* case must become `AMBIGUOUS`. A single assertion
covering both would have to be either too strict (refusing exact matches) or too loose (admitting
collisions).

## Prerequisites

POSIX `sh`, the shared harness `scripts/gates/lib/gate_mutation_harness.sh`, and the gate.
`gm_report` verifies the tracked target's `sha256` is unchanged across the run (§11.4.84) and
returns `0` only when no assertion failed.

## Usage examples

```bash
sh scripts/gates/cm_dependency_register_verdicts_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `=== MUTATION PAIR VALID ===` |
| `1` | `=== PAIR NOT DEMONSTRATED (<n> failed) ===` |
| `-` | **no environment/BLIND code** |

## What a FAIL means, and the top three causes

1. **`DRV-A4` did not flip** — a name match alone resolves `VERIFIED`, so a same-named but unrelated
   tool is admitted as the dependency the project thinks it adopted. That is the precise bluff
   §11.4.270(A)/(B) exists to stop.
2. **`DRV-A5` flipped** — exact matches are being refused as well. Over-refusal here means no
   dependency can ever clear the floor, and the register becomes noise (§11.4.201(1)).
3. **`DRV-A3` (evidence field) flipped** — the mutation reached further than intended, or the
   evidence field is derived from the same resolver path. In the second case the two assertions are
   not independent, which is a finding about the gate.

## Related scripts

- `scripts/gates/cm_dependency_register_verdicts.sh` — the gate.
- `scripts/gates/cm_dependency_adoption_admitted_mutation_test.sh` — the sibling pair for the adoption precondition.
- `scripts/gates/lib/dependency_register.sh` — the register implementation both gates read.
- `Constitution.md` §1.1, §11.4.270, §11.4.201(1).

## Last verified

2026-12-05T03:40:00Z — read directly from
`scripts/gates/cm_dependency_register_verdicts_mutation_test.sh` (lines 1–24 and the tail). Not executed here.
