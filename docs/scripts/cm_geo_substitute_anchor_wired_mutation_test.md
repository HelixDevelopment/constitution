# cm_geo_substitute_anchor_wired_mutation_test.sh — the §1.1 proof for §11.4.295's anchor wiring, over every planted marker

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:54:00Z |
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

The paired mutation for `cm_geo_substitute_anchor_wired.sh` (`CM-GEO-SUBSTITUTE-ANCHOR-WIRED`,
§11.4.295). The `*_anchor_wired` family answers a question the propagation gates do not: the anchor
may be *present* in the corpus while its **wiring** — the clause headings, the escape-hatch flags,
the cross-references, the back-pointers in the anchors it composes, the mirrors, the index and group
files, the data-pack row, the generated wrappers, the seam binding, the deferral row and the hook
binding — is missing. Presence is not wiring.

It copies the files the gate reads into a scratch tree and runs the gate against them:

| Class | Requirement |
| --- | --- |
| GREEN control | the unmodified copy MUST pass (exit `0`) |
| golden-FALSE | a mid-body citation of `§11.4.295` elsewhere, an unrelated project section after a mirror block, a prefix-colliding decoy heading `§11.4.2950`, a whitespace-only edit inside the block — all MUST still pass (§11.4.201(1)) |
| RED mutations | every required marker phrase, every clause heading `(A)`..`(G)`, every escape-hatch flag, every cross-reference, every back-pointer in the five composed anchors, every mirror, the index entry, the group file, the progressive rule file and catalog, the data-pack row, the generated wrappers, the seam binding, the deferral row, the hook binding, a duplicated canon block, a stray second block-start form and a demoted heading — each removed or broken **one at a time**, and the gate MUST exit `1` **naming that exact failed check** |
| BLIND | a broken block extractor, a missing `Constitution.md`, and a lost real-file control needle MUST exit `2`, never a silent PASS |

The decoy heading `§11.4.2950` is the same prefix-collision class `cm_covenant_12_9_propagation_mutation_test.sh`
documents: a prefix-sharing number must never satisfy a shorter anchor.

## Prerequisites

`bash`, `python3`, `awk`, `grep`, `cp`, `mktemp`. Reads the real files from the constitution
directory that holds the script; writes only inside a trap-cleaned temp dir. Each mutation operator
**asserts it really changed the file** — a no-op mutation is a test bug (exit `2`), never a green.

## Usage examples

```bash
bash scripts/gates/cm_geo_substitute_anchor_wired_mutation_test.sh
bash scripts/gates/cm_geo_substitute_anchor_wired_mutation_test.sh --quiet
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every control and every mutation behaved as required |
| `1` | at least one mutation survived, or a golden-FALSE case tripped the gate |
| `2` | setup failure — the gate was not GREEN on the genuine tree, an input is missing, or a mutation was a no-op |

`2` is setup failure here, not BLIND, though the **gate** uses `2` for BLIND. A `MUTATION SURVIVED
[<label>]: gate exit <rc>, expected 1` line names the check that failed to bite.

## What a FAIL means, and the top three causes

1. **A marker mutation survived** — a required clause heading or escape-hatch flag is not actually
   asserted. The anchor then reads as wired while the clause it names does not exist.
2. **The BLIND case passed** — a broken block extractor still produced a verdict. This is the
   control-needle failure: a blind scan reporting clean is the trap this repository has hit
   repeatedly.
3. **A no-op mutation (exit `2`)** — the mutator's pattern no longer matches the file. Fix the
   operator; do not delete the case, because a case that cannot mutate is a case that cannot prove.

## Related scripts

- `scripts/gates/cm_geo_substitute_anchor_wired.sh` — the gate.
- `scripts/gates/cm_github_issues_source_anchor_wired_mutation_test.sh`, `cm_pr_delivery_anchor_wired_mutation_test.sh`, `cm_release_gate_anchor_wired_mutation_test.sh`, `cm_repro_first_anchor_wired_mutation_test.sh`, `cm_scope_and_image_noworse_anchor_wired_mutation_test.sh`, `cm_state_fields_anchor_wired_mutation_test.sh`, `cm_provisional_done_anchor_wired_mutation_test.sh` — the rest of the family, same shape.
- `Constitution.md` §1.1, §11.4.295, §11.4.227(B), §11.4.201(1).

## Last verified

2026-12-05T03:54:00Z — read directly from
`scripts/gates/cm_geo_substitute_anchor_wired_mutation_test.sh` (lines 1–38 and the `run_gate` calls). Not executed here.
