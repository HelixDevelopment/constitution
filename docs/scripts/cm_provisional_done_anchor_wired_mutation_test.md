# cm_provisional_done_anchor_wired_mutation_test.sh — the §1.1 proof for §11.4.290's wiring across five refined anchors

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:55:00Z |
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

The paired mutation for `cm_provisional_done_anchor_wired.sh`
(`CM-PROVISIONAL-DONE-ANCHOR-WIRED`, §11.4.290). The gate asserts the provisional-done mechanism is
wired everywhere the rule reaches: the anchor block, its **five refined anchors' back-pointers**, the
mirrors, the skill, the index, the group file, the progressive rule file and catalog, the data-pack row,
the generated wrapper and the hook binding.

| Class | Requirement |
| --- | --- |
| GREEN control | the unmodified copy MUST pass (`0`) |
| golden-FALSE | a mid-body citation of `§11.4.290` elsewhere, an unrelated project section after a mirror block, a **prefix-colliding decoy heading `§11.4.2900`** — all MUST still pass (§11.4.201(1)) |
| RED mutations | every required marker phrase, every escape-hatch flag, every cross-reference, every **back-pointer in the five refined anchors**, every mirror, the skill, the index entry, the group file, the progressive rule file and catalog, the data-pack row, the generated wrapper, the hook binding, a duplicated canon block, a stray second block-start form and a **decoy-heading swap** — one at a time; the gate MUST exit `1` naming that exact failed check |
| BLIND | a broken block extractor and a missing `Constitution.md` MUST exit `2` |

The **back-pointer** family is the point of a `*_anchor_wired` gate: an anchor that only adds text is a
claim, while an anchor whose refinements all point back at it is a wired rule. Mutating a back-pointer in
one of the five refined anchors must fail, or the refinement is only nominally composed.

The **decoy-heading swap** case is the inverse of the prefix-collision guard: rather than adding
`§11.4.2900`, it swaps a real heading for a decoy, so a gate that matched loosely would accept the swap.

## Prerequisites

`bash`, `python3`, `awk`, `grep`, `cp`, `mktemp -d`. Reads the real files from the constitution directory
holding the script; writes only inside a trap-cleaned temp dir. Each mutation operator asserts it really
changed the file — a no-op mutation is exit `2`, never a green.

## Usage examples

```bash
bash scripts/gates/cm_provisional_done_anchor_wired_mutation_test.sh
bash scripts/gates/cm_provisional_done_anchor_wired_mutation_test.sh --quiet
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every control and every mutation behaved as required |
| `1` | `FAIL: at least one mutation survived or a golden-FALSE case tripped the gate` |
| `2` | setup failure — the gate was not GREEN on the genuine tree, an input is missing, or a mutation was a no-op |

## What a FAIL means, and the top three causes

1. **A back-pointer mutation survived** — one of the five refined anchors no longer points at §11.4.290,
   so the composition the anchor claims is not enforced.
2. **A mirror mutation survived** — the rule reaches only some carriers (§11.4.227(B)).
3. **A no-op mutation (exit `2`)** — the mutator's pattern drifted from the corpus. Repair the operator;
   deleting the case would remove the proof.

## Related scripts

- `scripts/gates/cm_provisional_done_anchor_wired.sh` — the gate.
- `scripts/gates/cm_release_gate_anchor_wired_mutation_test.sh`, `cm_repro_first_anchor_wired_mutation_test.sh`, `cm_scope_and_image_noworse_anchor_wired_mutation_test.sh`, `cm_state_fields_anchor_wired_mutation_test.sh` — the same family for the other recently-landed anchors.
- `Constitution.md` §1.1, §11.4.290, §11.4.201(1), §11.4.227(B).

## Last verified

2026-12-05T04:55:00Z — read directly from
`scripts/gates/cm_provisional_done_anchor_wired_mutation_test.sh` (lines 1–36 and the tail). Not executed here.
