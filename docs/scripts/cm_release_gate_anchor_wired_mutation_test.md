# cm_release_gate_anchor_wired_mutation_test.sh — the §1.1 proof for §11.4.298's wiring, including its closed gate-state table

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:57:00Z |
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

The paired mutation for `cm_release_gate_anchor_wired.sh` (`CM-RELEASE-GATE-ANCHOR-WIRED`, §11.4.298).
The same `*_anchor_wired` shape as its siblings, applied to the per-product release gate — with two
extra mutation families.

| Class | Requirement |
| --- | --- |
| GREEN control | the unmodified copy MUST pass (`0`) |
| golden-FALSE | a mid-body citation of `§11.4.298` elsewhere; an unrelated project section after a mirror block; a **prefix-colliding decoy heading `§11.4.2980`**; a whitespace-only edit inside the block, inside a pinned mirror block and inside the **pinned release-gate note**; the release-gate note **re-wrapped across two lines** — all MUST still pass. `--print-digests` on the genuine tree MUST print exactly the pinned values, and a gate copy re-pinned from it after a text change MUST pass that change |
| RED mutations | every required marker phrase, every clause heading `(A)`..`(G)`, **every row of the closed gate-state table and a fifth row**, every escape-hatch flag, every cross-reference, the back-pointer in §11.4.293, every mirror and its phrases, the index entry, the group file, the progressive rule file and catalog, the data-pack row, the generated wrappers, the seam binding, the deferral row, the hook bindings, a duplicated canon block, a stray second block-start form and a demoted heading — one at a time; the gate MUST exit `1` naming that exact check |
| `R1`..`R10` weakenings (audit 2) | ten marker-preserving edits to the canon, the §11.4.293 release-gate note and each mirror; each MUST exit `1` **naming the pin of the text it edits**, and with the pin check disabled in a gate copy `R5` MUST pass — the step that proves the **pin**, not the marker, is what names the edit |
| `B1` / `R1` adjacency (audit 3) | a sentence added on the line **after** the release-gate note and on the line **before** it, with no blank line between, and one that starts with `#` but is no heading — each MUST exit `1` naming the note's pin |
| BLIND | a broken block extractor, a missing `Constitution.md`, a lost real-file control needle, a pin digest that keeps whitespace, a note extractor that reads only the marker line, and one that ends a note at any line starting with `#` — all MUST exit `2` |

The **closed gate-state table** row family deserves attention. §11.4.298 defines
`RELEASABLE` / `BLOCKED-NO-HARDWARE` / `BLOCKED-NO-BASELINE` / `REFUSED-REGRESSED`. Mutating a row and
adding a **fifth** row both must fail: removing a state hides a verdict, and inventing one breaks the
closed set.

## Prerequisites

`bash`, `python3`, `awk`, `grep`, `cp`, `mktemp -d`. Reads the real files from the constitution directory
holding the script; writes only inside a trap-cleaned temp dir.

## Usage examples

```bash
bash scripts/gates/cm_release_gate_anchor_wired_mutation_test.sh
bash scripts/gates/cm_release_gate_anchor_wired_mutation_test.sh --quiet
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every control and every mutation behaved as required |
| `1` | `FAIL: at least one mutation survived or a golden-FALSE case tripped the gate` |
| `2` | setup failure — the gate was not GREEN on the genuine tree, an input is missing, or a mutation was a no-op |

## What a FAIL means, and the top three causes

1. **A gate-state row mutation survived** — a verdict state can be removed or a fifth invented, so the
   table is documentation rather than a closed set.
2. **An `R*` weakening survived while its marker stayed** — the pinned digest is not compared; a
   statement can be softened with the gate still green.
3. **A `B1` adjacency case survived** — the note extractor terminates early, so text appended after the
   pinned note is invisible.

## Related scripts

- `scripts/gates/cm_release_gate_anchor_wired.sh` — the gate.
- `scripts/gates/cm_pr_delivery_anchor_wired_mutation_test.sh` — the sibling with the larger clause range and the same pin machinery.
- `scripts/gates/cm_scope_and_image_noworse_anchor_wired_mutation_test.sh` — whose §11.4.293 back-pointer this gate pins.
- `Constitution.md` §1.1, §11.4.298, §11.4.201(1), §11.4.227(B).

## Last verified

2026-12-05T04:57:00Z — read directly from
`scripts/gates/cm_release_gate_anchor_wired_mutation_test.sh` (lines 1–40 and the tail). Not executed here.
