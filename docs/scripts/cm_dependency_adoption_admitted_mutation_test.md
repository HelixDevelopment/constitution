# cm_dependency_adoption_admitted_mutation_test.sh — the §1.1 proof that a missing wiring sweep is not "no findings"

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:39:00Z |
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

The paired mutation for `cm_dependency_adoption_admitted.sh` (`CM-DEPENDENCY-ADOPTION-ADMITTED`,
§11.4.270(D), T233). The gate decides whether a proposed dependency may be **adopted**: it must map
to a genuinely uncovered capability gap, and adoption may not precede the wiring-sweep result.

The mutation is behavioural and targets one function, `dr_adopt`: it **removes the FR-021 sweep
precondition**, so a missing or empty wiring-sweep result is silently treated as "no findings".
That is the false-null this feature exists to close, re-introduced on purpose — an unread
instrument and a clean tree return the *identical quiet zero*, which is the §11.4.201(6) trap this
repository has hit repeatedly.

## The named flip and the surgical guard

| Requirement | Assertion |
| --- | --- |
| MUST flip PASS → FAIL | `DAA-A5-SWEEP-PRECONDITION` |
| MUST stay PASS | `DAA-A2-UNVERIFIED-REFUSED` |
| MUST stay PASS | `DAA-A4-GAP-UNMAPPED-NAMES-RULE` |
| MUST stay PASS | `DAA-A6-MAPPED-ADMITTED` |

The three "stay PASS" assertions are what make the flip attributable: the mutation removes **one
precondition**, not adoption in general. `DAA-A6` is the false-refusal guard — an admissible
dependency must still be admitted, so a gate that simply refuses everything cannot pass this test
(§11.4.201(1)).

## Prerequisites

POSIX `sh` (shebang `#!/bin/sh`), the shared harness `scripts/gates/lib/gate_mutation_harness.sh`,
and the gate. `gm_report` verifies that the tracked target's `sha256` is unchanged across the run —
single-resource-owner discipline per §11.4.84 — and returns `0` only when no assertion failed.

## Usage examples

```bash
sh scripts/gates/cm_dependency_adoption_admitted_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `=== MUTATION PAIR VALID ===` — the named flip happened and the guards held |
| `1` | `=== PAIR NOT DEMONSTRATED (<n> failed) ===` |
| `-` | **no environment/BLIND code** |

The exit status comes straight from `gm_report`, so a tracked-file change also lands on `1` —
correctly, but indistinguishable from a non-demonstration. Reported to the conductor as part of the
`0`/`1`-only family.

## What a FAIL means, and the top three causes

1. **`DAA-A5` did not flip** — an absent sweep result is still read as clean, so a dependency can be
   adopted without the sweep that would reveal whether its claimed capability is reachable. This is
   the §11.4.270(D) violation in full.
2. **`DAA-A6` flipped** — adoption is now refused even when the dependency maps to a real gap. A
   gate that blocks all adoption is a FAIL-bluff and will be worked around.
3. **`gm_report` reported the tracked file changed** — the mutation wrote in place. That is a
   working-tree violation (§11.4.84), not a test result.

## Related scripts

- `scripts/gates/cm_dependency_adoption_admitted.sh` — the gate.
- `scripts/gates/cm_dependency_register_verdicts_mutation_test.sh` — the sibling pair for the existence-verdict register.
- `scripts/gates/lib/gate_mutation_harness.sh` — the shared `gm_*` harness.
- `Constitution.md` §1.1, §11.4.270, §11.4.201(1)(6), §11.4.84.

## Last verified

2026-12-05T03:39:00Z — read directly from
`scripts/gates/cm_dependency_adoption_admitted_mutation_test.sh` (lines 1–25 and the tail). Not executed here.
