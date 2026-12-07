# cm_state_fields_anchor_wired_mutation_test.sh — the §1.1 proof for §11.4.294's wiring, including all nine transition rows and both six-value vocabularies

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:05:00Z |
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

The paired mutation for `cm_state_fields_anchor_wired.sh` (`CM_STATE-FIELDS-ANCHOR-WIRED`, §11.4.294) —
the reproduction-state and investigation-state item fields.

| Class | Requirement |
| --- | --- |
| GREEN control | the unmodified copy MUST pass (`0`) |
| golden-FALSE | a mid-body citation of `§11.4.294` elsewhere; an unrelated project section after a mirror block; a **prefix-colliding decoy heading `§11.4.2940`**; a whitespace-only edit inside the block — all MUST still pass (§11.4.201(1)) |
| RED mutations | every required marker phrase, every escape-hatch flag, every cross-reference, **every transition row `T1`..`T9`**, **every value of the two closed vocabularies (six each) in the canon**, every back-pointer in the **five composed anchors**, every mirror, the item template, **both skills**, the index entry, the group file, the progressive rule file and catalog, the data-pack row, the generated wrappers, the seam binding, the **three deferral rows**, the hook binding, a duplicated canon block, a stray second block-start form and a demoted heading — one at a time; the gate MUST exit `1` naming that exact check |
| BLIND | a broken block extractor, a missing `Constitution.md` and a lost real-file control needle MUST exit `2` |

Two families are specific to this anchor:

- **the nine transition rows `T1`..`T9`.** §11.4.294(D) is a total, deterministic table; dropping or
  reordering a row changes which lifecycle move is legal, and no marker-presence check would see it.
- **both six-value vocabularies.** `reproduction_state` (six values) and `investigation_state` (six
  values). Mutating one value must fail — including the `blocked-no-device-with-recorded-blocker`
  long form, whose short alias is accepted on input but must never be **stored**.

The `item template` and `both skills` cases follow from §11.4.294(A)/(H): a template without the two state
lines produces items that never carry them, and a skill that omits the vocabularies teaches the wrong
values.

## Prerequisites

`bash`, `python3`, `awk`, `grep`, `cp`, `mktemp -d`. Reads the real files from the constitution directory
holding the script; writes only inside a trap-cleaned temp dir.

## Usage examples

```bash
bash scripts/gates/cm_state_fields_anchor_wired_mutation_test.sh
bash scripts/gates/cm_state_fields_anchor_wired_mutation_test.sh --quiet
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every control and every mutation behaved as required |
| `1` | `FAIL: at least one mutation survived or a golden-FALSE case tripped the gate` |
| `2` | setup failure — the gate was not GREEN on the genuine tree, an input is missing, or a mutation was a no-op |

## What a FAIL means, and the top three causes

1. **A transition row mutation survived** — the lifecycle table is enforced in the canon only; an illegal
   move can be recorded.
2. **A vocabulary value survived** — one of the twelve closed values is not pinned everywhere it appears,
   so a stored state can drift outside the set.
3. **The item template mutation survived** — new items no longer carry their state lines, which is how
   §11.4.294 silently stops applying to everything created after the change.

## Related scripts

- `scripts/gates/cm_state_fields_anchor_wired.sh` — the gate.
- `scripts/gates/cm_repro_first_anchor_wired_mutation_test.sh` — the sibling whose reproduction vocabulary this anchor formalises as fields.
- `scripts/gates/cm_provisional_done_anchor_wired_mutation_test.sh`, `cm_release_gate_anchor_wired_mutation_test.sh`, `cm_scope_and_image_noworse_anchor_wired_mutation_test.sh` — the anchor-wiring family.
- `Constitution.md` §1.1, §11.4.294, §11.4.292, §11.4.201(1).

## Last verified

2026-12-05T05:05:00Z — read directly from `scripts/gates/cm_state_fields_anchor_wired_mutation_test.sh`
(lines 1–34 and the header continuation). Not executed here.
