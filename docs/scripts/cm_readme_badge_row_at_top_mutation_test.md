# cm_readme_badge_row_at_top_mutation_test.sh — the §1.1 proof that the badge row must be a row, directly after the H1

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:56:00Z |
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

The paired mutation for `cm_readme_badge_row_at_top.sh` (`CM-README-BADGE-ROW-AT-TOP`, §11.4.259). The
gate asserts a README carries its badge row **immediately below the H1**, above the introduction — the
operator's "reader's first visual signal" requirement — and that the row holds at least `--min-badges`
badges.

Six sub-cases against a disposable scratch README (never the real working tree, §11.4.84):

| Case | Fixture | Required |
| --- | --- | --- |
| `T1` | golden-GOOD: a badge row of 2 badges directly after the H1 | PASS |
| `T2` | the badge row replaced with ordinary prose | FAIL |
| `T3` | restore | PASS |
| `T4` | the H1 removed entirely | FAIL (`BLIND` → exit `2`; still nonzero, still "did not PASS" as required) |
| `T5` | `--min-badges` raised above what the row provides | FAIL |
| `T6` | **false-positive guard**: a realistic 2-badge row with `--min-badges` satisfied | PASS |

`T4` is deliberately tolerant about *how* the gate refuses: with no H1 there is no "top" to measure, so
the gate reports BLIND (`2`). The test asserts "did not PASS", which is the property that matters — a
BLIND result and a FAIL both satisfy it, while a `0` would not.

`T6` is the over-fire guard: a compliant row with a realistic count must pass, or the gate will be
satisfied only by padding the README with badges nobody maintains.

## Prerequisites

`bash`, `mktemp`, `grep`, and the gate in the same directory. Creates and removes a temp dir; no writes
outside it. Parses clean under `bash -n`.

## Usage examples

```bash
bash scripts/gates/cm_readme_badge_row_at_top_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every sub-case behaved as required |
| `1` | at least one sub-case did not |
| `-` | `0`/`1` only; the **gate's** `2` (BLIND, no H1) is expected by `T4` and is not this test's code |

Machine-parsed summary: `MUTATION-TEST-SUMMARY: pass=6 fail=0`.

## What a FAIL means, and the top three causes

1. **`T2` passed** — a badge row replaced by prose is accepted, so the gate is matching badge syntax
   anywhere in the file rather than requiring a row at the top.
2. **`T5` passed** — `--min-badges` is ignored, so a README with one badge satisfies a configured floor.
3. **`T6` failed** — a compliant row is refused. That over-fire pushes authors to add badges for their
   own sake, which is the opposite of the rule's intent.

## Related scripts

- `scripts/gates/cm_readme_badge_row_at_top.sh` — the gate.
- `scripts/gates/cm_badge_closed_color_vocabulary_mutation_test.sh`, `cm_badge_machine_derived_source_mutation_test.sh`, `cm_badge_self_validated_mutation_test.sh` — the rest of the §11.4.259 badge family.
- `scripts/badges/compute_badges.sh` — the badge computer.
- `Constitution.md` §1.1, §11.4.259, §11.4.57, §11.4.84.

## Last verified

2026-12-05T04:56:00Z — read directly from `scripts/gates/cm_readme_badge_row_at_top_mutation_test.sh`
(lines 1–36 and the tail). Not executed here.
