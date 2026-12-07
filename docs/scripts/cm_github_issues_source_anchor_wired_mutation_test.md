# cm_github_issues_source_anchor_wired_mutation_test.sh — the §1.1 proof for §11.4.296's anchor wiring

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:55:00Z |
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

The paired mutation for `cm_github_issues_source_anchor_wired.sh`
(`CM-GITHUB-ISSUES-SOURCE-ANCHOR-WIRED`, §11.4.296). It is the same `*_anchor_wired` shape as
`cm_geo_substitute_anchor_wired_mutation_test.sh` applied to the GitHub-Issues-as-workable-items
anchor, and it is worth knowing that the shape is a deliberate family, not a repeated file.

Copies the files the gate reads into a scratch tree and runs the gate:

| Class | Requirement |
| --- | --- |
| GREEN control | the unmodified copy MUST pass (exit `0`) |
| golden-FALSE | a mid-body citation of `§11.4.296` elsewhere; an unrelated project section after a mirror block; a prefix-colliding decoy heading `§11.4.2960`; a whitespace-only edit inside the block — all MUST still pass (§11.4.201(1)) |
| RED mutations | every required marker phrase, every clause heading `(A)`..`(K)`, every escape-hatch flag, every cross-reference, every back-pointer in the **three** composed anchors, every mirror, the index entry, the group file, the progressive rule file and catalog, the data-pack row, the generated wrappers, the seam binding, the deferral row, the hook binding, a duplicated canon block, a stray second block-start form and a demoted heading — each one at a time, gate MUST exit `1` **naming that exact failed check** |
| BLIND | a broken block extractor, a missing `Constitution.md`, and a lost real-file control needle MUST exit `2` |

Note the clause range is `(A)`..`(K)` — eleven clauses, unlike the seven of §11.4.295 — so this
file is not a copy with a different number: the heading set is different, and a mutation that
carried the other anchor's clause list would leave four clauses unpinned.

## Prerequisites

`bash`, `python3`, `awk`, `grep`, `cp`, `mktemp`. Reads the real files from the constitution
directory holding the script; writes only inside a trap-cleaned temp dir. Each mutation operator
asserts it really changed the file; a no-op mutation is exit `2`, never a green.

## Usage examples

```bash
bash scripts/gates/cm_github_issues_source_anchor_wired_mutation_test.sh
bash scripts/gates/cm_github_issues_source_anchor_wired_mutation_test.sh --quiet
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every control and every mutation behaved as required |
| `1` | at least one mutation survived, or a golden-FALSE case tripped the gate |
| `2` | setup failure (gate not GREEN on the genuine tree, missing input, no-op mutation) |

## What a FAIL means, and the top three causes

1. **A clause-heading mutation survived** — one of `(A)`..`(K)` is not asserted, so the anchor can
   lose a clause while the wiring gate stays green.
2. **The BLIND case passed** — the block extractor broke and still produced a verdict. The control
   needle exists precisely to make that visible; see §11.4.201(7)(b).
3. **A no-op mutation (exit `2`)** — the mutator's pattern drifted from the file. Repair the
   operator rather than deleting the case.

## Related scripts

- `scripts/gates/cm_github_issues_source_anchor_wired.sh` — the gate.
- `scripts/gates/cm_geo_substitute_anchor_wired_mutation_test.sh` — the same family, §11.4.295, clauses `(A)`..`(G)`.
- `scripts/gates/cm_issue_sync_verifier_proof_mutation_test.sh`, `cm_issues_sync_pipeline_proof_mutation_test.sh`, `cm_issue_sync_template_default_off_mutation_test.sh` — the rest of the §11.4.296/§11.4.300 mirror surface.
- `Constitution.md` §1.1, §11.4.296, §11.4.227(B), §11.4.201(1).

## Last verified

2026-12-05T03:55:00Z — read directly from
`scripts/gates/cm_github_issues_source_anchor_wired_mutation_test.sh` (lines 1–38). Not executed here.
