# cm_pr_delivery_anchor_wired_mutation_test.sh — the §1.1 proof for §11.4.297's wiring, including the pinned-digest refinement notes

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:53:00Z |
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

The paired mutation for `cm_pr_delivery_anchor_wired.sh` (`CM-PR-DELIVERY-ANCHOR-WIRED`, §11.4.297).
Copies the files the gate reads into a scratch tree and runs the gate.

| Class | Requirement |
| --- | --- |
| GREEN control | the unmodified copy MUST pass (`0`) |
| golden-FALSE | a mid-body citation of `§11.4.297` elsewhere; an unrelated project section after a mirror block; a **prefix-colliding decoy heading `§11.4.2970`**; a whitespace-only edit inside the block, inside a pinned mirror block, and inside a pinned refinement note; a refinement note re-wrapped across two lines — all MUST still pass (§11.4.201(1)). `--print-digests` on the genuine tree MUST print exactly the pinned values, and a gate copy re-pinned from it after a text change MUST pass that change |
| RED mutations | every required marker phrase, every clause heading `(A)`..`(I)` **and amendment point `(A.1)`..`(A.3)`**, every escape-hatch flag, every cross-reference, every back-pointer in the three composed anchors, every mirror and its phrases, the index entry, the group file, the progressive rule file and catalog, the data-pack row, the generated wrappers, the seam binding, the three deferral rows, the account-name gate and its test, the hook bindings, a duplicated canon block, a stray second block-start form and a demoted heading — one at a time; the gate MUST exit `1` and **name that exact failed check** |
| BLIND | a broken block extractor, a missing `Constitution.md`, a lost real-file control needle, a pin digest that keeps whitespace, a note extractor that reads only the marker line, and one that ends a note at any line starting with `#` — all MUST exit `2`, never a silent PASS |

Two families here are unusual and worth understanding before editing:

1. **`P1`..`P20` marker-preserving weakenings (audit 2).** Twenty edits that keep every marker phrase but
   weaken a statement in the canon, the §11.4.288 note, the §11.4.293 note, or a mirror. Each MUST exit
   `1` **naming the pin of the text it edits** — and with the pin check disabled in a gate copy, the
   first of them MUST pass. That last step is the proof that the **pin**, not the marker, is what names
   the edit. Without it, "the gate caught the weakening" would be unattributable.
2. **`B1` / `R1` refinement-note adjacency (audit 3).** A sentence added on the line **after** each of the
   three refinement notes — and on the line **before** the §11.4.288 note — with **no blank line between**,
   MUST exit `1` and name the pin of that note. `R1` extends this to a line that starts with `#` but is not
   a heading, which is exactly the shape a naive note extractor terminates on.

Both families exist because the pins detect **text changes**, not just missing blocks: a marker-presence
gate would pass all twenty weakenings.

## Prerequisites

`bash`, `python3`, `awk`, `grep`, `cp`, `mktemp -d`. Reads the real files from the constitution directory
holding the script; writes only inside a trap-cleaned temp dir.

## Usage examples

```bash
bash scripts/gates/cm_pr_delivery_anchor_wired_mutation_test.sh
bash scripts/gates/cm_pr_delivery_anchor_wired_mutation_test.sh --quiet
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every control and every mutation behaved as required |
| `1` | `FAIL: at least one mutation survived or a golden-FALSE case tripped the gate` |
| `2` | setup failure — the gate was not GREEN on the genuine tree, an input is missing, or a mutation was a no-op |

## What a FAIL means, and the top three causes

1. **A `P*` weakening survived** — the pinned digest is not being compared, so a statement can be
   softened while every marker remains. The anchor then *looks* enforced.
2. **A `B1`/`R1` adjacency case survived** — the note extractor terminates early (at a `#`-starting line)
   or reads only the marker line, so appended text after a note is invisible.
3. **`--print-digests` did not match the pinned values** — the pins and the corpus have diverged. Re-pin
   deliberately in a reviewable commit; never by loosening the comparison.

## Related scripts

- `scripts/gates/cm_pr_delivery_anchor_wired.sh` — the gate.
- `scripts/gates/cm_pr_delivery_account_name_free_mutation_test.sh` — the sibling §11.4.297 pair.
- `scripts/gates/cm_geo_substitute_anchor_wired_mutation_test.sh`, `cm_github_issues_source_anchor_wired_mutation_test.sh` — the same family with smaller clause ranges.
- `Constitution.md` §1.1, §11.4.297, §11.4.201(1), §11.4.227(B).

## Last verified

2026-12-05T04:53:00Z — read directly from
`scripts/gates/cm_pr_delivery_anchor_wired_mutation_test.sh` (lines 1–50 and the tail). Not executed here.
