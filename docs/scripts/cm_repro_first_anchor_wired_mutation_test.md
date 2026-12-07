# cm_repro_first_anchor_wired_mutation_test.sh — the §1.1 proof for §11.4.292's wiring, across four composed anchors and two skills

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:01:00Z |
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

The paired mutation for `cm_repro_first_anchor_wired.sh` (`CM-REPRO-FIRST-ANCHOR-WIRED`, §11.4.292) —
the reproduce-first mandate, "every issue being fixed MUST FIRST be REPRODUCED LIVE".

| Class | Requirement |
| --- | --- |
| GREEN control | the unmodified copy MUST pass (`0`) |
| golden-FALSE | a mid-body citation of `§11.4.292` elsewhere; an unrelated project section after a mirror block; a **prefix-colliding decoy heading `§11.4.2920`**; a whitespace-only edit inside the block — all MUST still pass (§11.4.201(1)) |
| RED mutations | every required marker phrase, every escape-hatch flag, every cross-reference, every **back-pointer in the four composed anchors**, **every closed-vocabulary value in every mirror and skill**, the template line, every mirror, **both skills**, the index entry, the group file, the progressive rule file and catalog, the data-pack row, the generated wrappers, the seam binding, the deferral row, the hook binding, a duplicated canon block, a stray second block-start form and a demoted heading — one at a time; the gate MUST exit `1` naming that exact check |
| BLIND | a broken block extractor, a missing `Constitution.md` and a lost real-file control needle MUST exit `2` |

Two families are unique to this anchor and worth knowing:

- **every closed-vocabulary value, in every mirror AND every skill.** §11.4.292(B) defines four
  reproduction results (`reproduced-live`, `reproduced-host-fixture`, `not-reproducible-with-evidence`,
  `blocked-no-device-with-recorded-blocker`). Dropping or renaming one anywhere it appears must fail, or
  the vocabulary is only closed in the canon.
- **the template line.** The shipped item template starts as
  `**Reproduction:** none — UNREPRODUCED`, and mutating it must fail: a template that omits the label
  produces items that never state their reproduction state.

## Prerequisites

`bash`, `python3`, `awk`, `grep`, `cp`, `mktemp -d`. Reads the real files from the constitution directory
holding the script; writes only inside a trap-cleaned temp dir. Each mutation operator asserts it really
changed the file — a no-op mutation is exit `2`, never a green.

## Usage examples

```bash
bash scripts/gates/cm_repro_first_anchor_wired_mutation_test.sh
bash scripts/gates/cm_repro_first_anchor_wired_mutation_test.sh --quiet
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every control and every mutation behaved as required |
| `1` | `FAIL: at least one mutation survived or a golden-FALSE case tripped the gate` |
| `2` | setup failure — the gate was not GREEN on the genuine tree, an input is missing, or a mutation was a no-op |

## What a FAIL means, and the top three causes

1. **A closed-vocabulary value survived its mutation** — a reproduction result disappeared from a mirror
   or a skill, so an item can be recorded in a state the canon does not define.
2. **The template line survived** — the shipped item template no longer forces the `UNREPRODUCED` label,
   which is how §11.4.292(D) silently stops being visible.
3. **A back-pointer mutation survived** — one of the four composed anchors no longer points here, so the
   composition the anchor claims is not enforced.

## Related scripts

- `scripts/gates/cm_repro_first_anchor_wired.sh` — the gate.
- `scripts/gates/cm_provisional_done_anchor_wired_mutation_test.sh`, `cm_state_fields_anchor_wired_mutation_test.sh` — the sibling anchors §11.4.292 composes with.
- `Constitution.md` §1.1, §11.4.292, §11.4.201(1), §11.4.227(B).

## Last verified

2026-12-05T05:01:00Z — read directly from `scripts/gates/cm_repro_first_anchor_wired_mutation_test.sh`
(lines 1–32 and the tail). Not executed here.
