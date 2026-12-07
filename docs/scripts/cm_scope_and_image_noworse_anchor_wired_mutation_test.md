# cm_scope_and_image_noworse_anchor_wired_mutation_test.sh — the §1.1 proof for §11.4.293's wiring, including both closed vocabularies

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:03:00Z |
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

The paired mutation for `cm_scope_and_image_noworse_anchor_wired.sh`
(`CM-SCOPE-AND-IMAGE-NOWORSE-ANCHOR-WIRED`, §11.4.293) — scope discipline plus the image no-worse
proof.

| Class | Requirement |
| --- | --- |
| GREEN control | the unmodified copy MUST pass (`0`) |
| golden-FALSE | a mid-body citation of `§11.4.293` elsewhere; an unrelated project section after a mirror block; a **prefix-colliding decoy heading `§11.4.2930`**; a whitespace-only edit inside the block — all MUST still pass (§11.4.201(1)) |
| RED mutations | every required marker phrase, every escape-hatch flag, every cross-reference, every **back-pointer in the three composed anchors**, **every closed-vocabulary value (three verdicts, four out-of-scope reasons) in the canon, every mirror and the skill**, every mirror, the skill, the index entry, the group file, the progressive rule file and catalog, the data-pack row, the generated wrappers, the seam binding, **both deferral rows**, the hook binding, a duplicated canon block, a stray second block-start form and a demoted heading — one at a time; the gate MUST exit `1` naming that exact check |
| BLIND | a broken block extractor, a missing `Constitution.md` and a lost real-file control needle MUST exit `2` |

The vocabulary family is the substance: §11.4.293(C) closes the image verdict to **three** values
(`NO-WORSE-PROVEN` / `REGRESSED` / `INCOMPARABLE-BASELINE-MISSING`) and §11.4.293(A) closes the
out-of-scope reason to **four** (`fix-gate-or-test` / `generated-regeneration` / `upstream-merge` /
`operator-order`). Mutating any one of the seven, anywhere it appears, must fail — otherwise the sets are
closed only in the canon and open in every mirror and the skill.

`both deferral rows` matters too: this anchor has two deferred mechanism gates
(`CM-COMMIT-NAMES-ROADMAP-ITEM`, `CM-IMAGE-NO-WORSE-PROVEN`), and a gate that only pins one leaves the
other free to disappear from the ledger.

## Prerequisites

`bash`, `python3`, `awk`, `grep`, `cp`, `mktemp -d`. Reads the real files from the constitution directory
holding the script; writes only inside a trap-cleaned temp dir.

## Usage examples

```bash
bash scripts/gates/cm_scope_and_image_noworse_anchor_wired_mutation_test.sh
bash scripts/gates/cm_scope_and_image_noworse_anchor_wired_mutation_test.sh --quiet
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every control and every mutation behaved as required |
| `1` | `FAIL: at least one mutation survived or a golden-FALSE case tripped the gate` |
| `2` | setup failure — the gate was not GREEN on the genuine tree, an input is missing, or a mutation was a no-op |

## What a FAIL means, and the top three causes

1. **A verdict or reason value survived its mutation** — the closed set is no longer closed where it
   matters, so an image can be released with a verdict the canon does not define.
2. **A back-pointer mutation survived** — one of the three composed anchors no longer points here.
3. **A deferral-row mutation survived** — a deferred mechanism gate vanished from the ledger, which is
   the §11.4.227(A) silent-gate-debt channel.

## Related scripts

- `scripts/gates/cm_scope_and_image_noworse_anchor_wired.sh` — the gate.
- `scripts/gates/cm_release_gate_anchor_wired_mutation_test.sh` — whose §11.4.298 gate pins the back-pointer into §11.4.293.
- `scripts/gates/cm_provisional_done_anchor_wired_mutation_test.sh`, `cm_repro_first_anchor_wired_mutation_test.sh`, `cm_state_fields_anchor_wired_mutation_test.sh` — the sibling anchor-wiring pairs.
- `Constitution.md` §1.1, §11.4.293, §11.4.227(A), §11.4.201(1).

## Last verified

2026-12-05T05:03:00Z — read directly from
`scripts/gates/cm_scope_and_image_noworse_anchor_wired_mutation_test.sh` (lines 1–30 and the tail). Not executed here.
