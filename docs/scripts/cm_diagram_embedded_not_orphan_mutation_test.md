# cm_diagram_embedded_not_orphan_mutation_test.sh — the §1.1 proof that a reachability break one hop up still fails

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:41:00Z |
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

The paired mutation for `cm_diagram_embedded_not_orphan.sh` (`CM-DIAGRAM-EMBEDDED-NOT-ORPHAN`,
§11.4.258). The gate asserts every declared diagram is reachable through an **embedded link
chain** — README → guide → diagram — and is not a file sitting in a gallery nobody navigates to.

The test builds a disposable scratch project tree (never the real working tree, §11.4.84) with that
chain intact, then breaks it in every way the gate claims to detect, restoring between cases:

| Case | Mutation | Expected reason |
| --- | --- | --- |
| `T1` | golden-GOOD: README → guide → diagram all linked | PASS |
| `T2` | remove the **guide's** link to the diagram | FAIL, `ORPHAN_NOT_README_REACHABLE` |
| `T3` | restore | PASS (the gate re-evaluates live, never permanently bricked) |
| `T4` | delete the diagram file entirely | FAIL, `MISSING` |
| `T5` | break the **README's** link to the guide | FAIL, `ORPHAN_NOT_README_REACHABLE` |
| `T6` | header-only manifest, zero diagrams declared | PASS (false-positive guard) |

`T5` is the case that makes this test worth reading: the diagram is still linked from the guide, but
the guide is no longer README-reachable, so the diagram effectively is not either. A gate that
checked only the final hop would pass `T5` and every diagram in the tree could drift out of
reachability one level up, invisibly.

`T6` is the honest-boundary guard: a project that declares no diagrams owes nothing
(§11.4.201(1)).

## Prerequisites

`bash`, `mktemp`, `sed`, `grep`. The gate is invoked as `--root <scratch>` so nothing outside the
temp tree is read or written. Parses clean under `bash -n`.

## Usage examples

```bash
bash scripts/gates/cm_diagram_embedded_not_orphan_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | all six sub-cases behaved as required |
| `1` (non-zero) | a sub-case behaved incorrectly |

**Finding — no environment/BLIND code.** A missing gate or an unwritable temp root is reported as a
case failure. The final line is a machine-parsed summary,
`MUTATION-TEST-SUMMARY: pass=6 fail=0`, emitted for the full-suite runner (which reads the last
twelve lines; the case lines carry fail words such as `correctly FAILED`).

## What a FAIL means, and the top three causes

1. **`T5` passed** — only the last hop is checked. Reachability is a property of the whole chain,
   and a one-hop check is the reason "no diagram is an orphan" can be true and useless at once.
2. **`T2` passed with a reason other than `ORPHAN_NOT_README_REACHABLE`** — the gate failed for an
   unrelated cause, so the mutation was not actually demonstrated. The reason code is the
   discriminator; do not accept a bare non-zero exit.
3. **`T6` failed** — a manifest declaring nothing is treated as a violation. That refuses a
   legitimate state and will be worked around rather than fixed.

## Related scripts

- `scripts/gates/cm_diagram_embedded_not_orphan.sh` — the gate.
- `scripts/gates/cm_faq_from_real_questions_mutation_test.sh` — the same six-case shape applied to the FAQ mandate.
- `scripts/gates/cm_doc_reachability.sh` — the document-level reachability gate whose idea this borrows.
- `Constitution.md` §1.1, §11.4.258, §11.4.212, §11.4.201(1).

## Last verified

2026-12-05T03:41:00Z — read directly from
`scripts/gates/cm_diagram_embedded_not_orphan_mutation_test.sh` (lines 1–55 and the tail). Not executed here.
