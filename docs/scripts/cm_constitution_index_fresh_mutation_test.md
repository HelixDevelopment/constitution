# cm_constitution_index_fresh_mutation_test.sh — the §1.1 proof that a stale anchor index is caught at the BUILD seam

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:28:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The cases](#the-cases)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_constitution_index_fresh.sh` (`CM-CONSTITUTION-INDEX-FRESH`, T048
round-4 review `R4-01`). The gate is the **build-path stage** of the index-regeneration seam: a
pre-build run FAILs while `constitution_index.yaml` and `groups/*.md` do not match a fresh
generation from `Constitution.md`.

Why it matters: if the index goes stale, `anchor_citations.py` does not fail loudly — it goes
**BLIND** at first use on `E_INDEX_SHA_MISMATCH`, i.e. a downstream consumer reports "no
citations" instead of "my index is old". That is the §11.4.201(6) false-null arriving through a
generated artefact.

## The cases

Every case runs the **real** gate — or a one-place mutant copy of it — through its CLI against a
scratch constitution root built from the **real** `Constitution.md` and the **real** generator.
The tracked files are never touched (§11.4.84).

| Case | Fixture | Required |
| --- | --- | --- |
| `G1` | golden-true: a fresh generation | exit `0` (no false refusal) |
| `G2` | golden-false: one sentence added inside an anchor body | exit `1`, naming "regenerate" |
| `G3` | golden-false: a group `.md` edited while the checksum stays fresh | exit `1` (content drift) plus the generate command |
| `G4` | BLIND: `Constitution.md` absent | exit `2` |

Mutants: `GM1` disables the drift-check branch; `GM2` makes the BLIND branch return `0`; `GM3`
reverts the repair hint to a checksum-only refresh script — which **cannot** repair a hand-edited
group, so the operator is told to run something that will not help. Each mutant must make at
least one case fail; the identity copy must pass every case.

`G3` is the sharpest case: the SHA matches, so a checksum-only gate passes, and only reading the
generated content catches the drift. `GM3` is its counterpart — a repair hint that is a bluff.

## Prerequisites

`bash`, `python3`, the generator (`scripts/anchors/`), the gate, and a writable
`${TMPDIR:-/tmp}`. The real `Constitution.md` must be readable — it is the generation input.

## Usage examples

```bash
bash scripts/gates/cm_constitution_index_fresh_mutation_test.sh
bash scripts/gates/cm_constitution_index_fresh.sh        # the gate alone, against the real root
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every case and every mutant behaved as required |
| `1` | a case did not, or a mutant survived |
| `2` | passed through from a BLIND gate case — `G4` *expects* a `2`, so a `2` here is only a harness failure when it arrives out of order |

Note the difference from most siblings: this test's own contract is `0`/`1`, but the gate it drives
legitimately uses `2` for BLIND, and `G4` exists to pin that.

## What a FAIL means, and the top three causes

1. **`G4` returned `0`** — an absent `Constitution.md` reads as "index is fresh". That is a
   false-null at the build seam and the most dangerous outcome in this file.
2. **`G3` passed** — the gate compares checksums only. A hand-edited group file ships with a
   matching SHA, and every consumer of the index now cites stale content.
3. **`G1` failed** — a fresh generation is being refused, so the seam blocks healthy work
   (§11.4.201(1)). Usually the generator and the gate disagree about the output path.

## Related scripts

- `scripts/gates/cm_constitution_index_fresh.sh` — the gate.
- `scripts/anchors/anchor_citations.py` — the consumer that goes BLIND on a stale index.
- `docs/scripts/cm_constitution_index_fresh.md` — the gate's own guide.
- `Constitution.md` §1.1, §11.4.78, §11.4.201(1)(6).

## Last verified

2026-12-05T03:28:00Z — read directly from
`scripts/gates/cm_constitution_index_fresh_mutation_test.sh` (lines 1–20). Not executed here.
