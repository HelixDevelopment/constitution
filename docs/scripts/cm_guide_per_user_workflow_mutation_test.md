# cm_guide_per_user_workflow_mutation_test.sh — the §1.1 proof that a tracked-incomplete guide still fails

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:14:00Z |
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

The paired mutation for `cm_guide_per_user_workflow.sh` (`CM-GUIDE-PER-USER-WORKFLOW`, §11.4.257(b)).
The gate asserts every declared user-facing workflow has a real task-oriented guide.

Six sub-cases on disposable scratch trees (§11.4.84 — never the real checkout):

| Case | Fixture | Required |
| --- | --- | --- |
| `T1` | golden-GOOD: two workflows, both guides present and non-empty | PASS |
| `T2` | one guide file deleted | FAIL |
| `T3` | restore | PASS again — proves the gate is not permanently bricked by one failure |
| `T4` | a guide truncated to zero bytes | FAIL |
| `T5` | only the `<!-- STATUS: INCOMPLETE -->` marker written | **FAIL** |
| `T6` | an **empty manifest** (zero declared workflows) | PASS |

`T5` is the case that separates this gate from a documentation checklist. §11.4.257's standard is
that a capability which ships **without its trio** is a violation — and *honestly tracking the gap
does not discharge it*. A gate that accepted the INCOMPLETE marker would let every workflow be
"tracked" forever, which is precisely the §11.4.197 behaviour (started work parked indefinitely) the
constitution forbids.

`T6` is the false-positive guard: firing on a project that declares no workflows would refuse a
legitimate state (§11.4.201(1)).

## Prerequisites

`bash`, `mktemp`, the gate, and a manifest declaring the workflows. Everything runs in a scratch tree;
`T4` needs only a `: >` truncation.

## Usage examples

```bash
bash scripts/gates/cm_guide_per_user_workflow_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | all six sub-cases behaved as required |
| `1` | at least one sub-case did not (`MUTATION-TEST: <n> sub-case(s) FAILED` on stderr) |
| `-` | **no environment/BLIND code** |

## What a FAIL means, and the top three causes

1. **`T5` passed** — the INCOMPLETE marker discharges the requirement, so no guide ever has to be
   written. This is the whole point of the case.
2. **`T4` passed** — an empty guide file counts as a guide. A zero-byte file is the cheapest possible
   bluff and the gate must not accept it (this is the same floor `CM-SCRIPT-DOCS-RATCHET` uses).
3. **`T6` failed** — a manifest declaring nothing is treated as a violation, refusing a legitimate
   project state.

## Related scripts

- `scripts/gates/cm_guide_per_user_workflow.sh` — the gate.
- `scripts/gates/cm_user_manual_per_component_mutation_test.sh`, `cm_faq_from_real_questions_mutation_test.sh` — the other two members of the §11.4.257 trio.
- `Constitution.md` §1.1, §11.4.257(b), §11.4.197, §11.4.201(1), §11.4.84.

## Last verified

2026-12-05T04:14:00Z — read directly from `scripts/gates/cm_guide_per_user_workflow_mutation_test.sh`
(lines 1–40 and the tail). Not executed here.
