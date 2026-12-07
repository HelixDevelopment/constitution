# cm_faq_from_real_questions_mutation_test.sh — the §1.1 proof that a FAQ cannot cite questions nobody asked

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:46:00Z |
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

The paired mutation for `cm_faq_from_real_questions.sh` (`CM-FAQ-FROM-REAL-QUESTIONS`,
§11.4.257(c)). The gate asserts that a component's FAQ cites a **real question corpus** — every
`Source:` id resolves into the recorded corpus — so an FAQ cannot be invented from the author's
imagination and labelled "real questions".

Seven sub-cases on a disposable scratch tree (§11.4.84 quiescence — never the real working tree),
restoring between mutations:

| Case | Mutation | Expected reason |
| --- | --- | --- |
| `T1` | golden-GOOD: FAQ + corpus present, every `Source:` id resolves | PASS |
| `T2` | one `Source:` id changed to an id absent from the corpus | FAIL, `UNRESOLVED_SOURCE`, naming the bad id |
| `T3` | restore | PASS |
| `T4` | every `Source:` line stripped from the FAQ | FAIL, `NO_SOURCE_CITATIONS` |
| `T5` | the corpus file deleted | FAIL, `CORPUS_MISSING` |
| `T6` | the FAQ file emptied | FAIL, `EMPTY` |
| `T7` | header-only manifest, zero components declared | PASS (false-positive guard) |

`T2` carries an extra requirement beyond the exit code: the gate must **name the bad id**, so a gate
that fails for an unrelated reason cannot satisfy this test. `T7` is §11.4.257's honest boundary — a
project owes nothing for an undeclared capability.

## Prerequisites

`bash`, `mktemp`, `sed`, `grep`, and the gate in the same directory. Invoked as
`--root <scratch>`; no writes outside the temp tree. Parses clean under `bash -n`.

## Usage examples

```bash
bash scripts/gates/cm_faq_from_real_questions_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | all seven sub-cases behaved as required |
| `1` (non-zero) | a sub-case behaved incorrectly |
| `-` | **no environment/BLIND code** |

Machine-parsed summary: `MUTATION-TEST-SUMMARY: pass=7 fail=0`.

## What a FAIL means, and the top three causes

1. **`T4` passed** — a FAQ with no citations is accepted, so "from real questions" is a label rather
   than a property. This is the §11.4.6 fabrication the rule exists to forbid.
2. **`T2` failed without naming the bad id** — the gate reddened for the wrong reason; the mutation
   was not demonstrated.
3. **`T7` failed** — a manifest declaring nothing is treated as a violation, which refuses a
   legitimate project state (§11.4.201(1)).

## Related scripts

- `scripts/gates/cm_faq_from_real_questions.sh` — the gate.
- `scripts/gates/cm_diagram_embedded_not_orphan_mutation_test.sh`, `cm_guide_per_user_workflow_mutation_test.sh`, `cm_user_manual_per_component_mutation_test.sh` — the rest of the §11.4.257 trio, same six/seven-case shape.
- `Constitution.md` §1.1, §11.4.257, §11.4.84, §11.4.201(1).

## Last verified

2026-12-05T03:46:00Z — read directly from
`scripts/gates/cm_faq_from_real_questions_mutation_test.sh` (lines 1–50 and the tail). Not executed here.
