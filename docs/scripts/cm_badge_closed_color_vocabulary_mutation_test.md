# cm_badge_closed_color_vocabulary_mutation_test.sh — the §1.1 proof for `CM-BADGE-CLOSED-COLOR-VOCABULARY`

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:19:00Z |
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

The paired mutation for `cm_badge_closed_color_vocabulary.sh` (§11.4.259). The gate asserts
every README badge colour is from the closed set **green / amber / red / gray** — the vocabulary
that makes a badge row readable at a glance and machine-checkable.

Six sub-cases, run in a disposable `mktemp -d` scratch tree (§11.4.84 — never the real working
tree), and each FAIL case must cite the specific reason code `NO_CLOSED_COLOR_TOKEN`:

| Case | Fixture | Required verdict |
| --- | --- | --- |
| `T1` | golden-GOOD: two badges on one row, both closed-vocabulary colours | PASS |
| `T2` | one badge's colour changed to `yellow` — outside the closed set | FAIL, citing `NO_CLOSED_COLOR_TOKEN` |
| `T3` | restore | PASS — proves the gate re-evaluates live, not stuck FAIL |
| `T4` | `brightgreen` — a shields.io *decorative variant*, not a closed-set word | FAIL, citing `NO_CLOSED_COLOR_TOKEN` |
| `T5` | restore again with `red` + `gray` | PASS |
| `T6` | **false-positive guard**: no badge row at all | PASS (vacuous) |

`T4` is the case that makes this test worth having. `brightgreen` is a real shields.io colour,
so a reviewer reading the README would not flag it — only the closed vocabulary catches it.
`T6` is the other half: "there is nothing to judge" must be a vacuous PASS, not a spurious
FAIL (§11.4.201(1)).

## Prerequisites

`bash`, the gate `scripts/gates/cm_badge_closed_color_vocabulary.sh`, a writable
`${TMPDIR:-/tmp}`, and `grep`. The harness writes the gate's output to
`${TMPDIR:-/tmp}/.mtest_out.$$` and greps it for the expected reason code.

## Usage examples

```bash
bash scripts/gates/cm_badge_closed_color_vocabulary_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every sub-case behaved as required |
| `1` | at least one sub-case did not — the gate is decoration |

**Finding — no environment/BLIND code.** This script defines only `0` and `1`; the neighbours in
this directory generally also define `2` for environment error. A missing gate or an unwritable
temp dir therefore lands on `1`, indistinguishable from a genuine "the gate is decoration".
Reported to the conductor; the three `cm_badge_*` mutation tests share this shape.

The final line is a machine-parsed summary, `MUTATION-TEST-SUMMARY: pass=6 fail=0`, emitted for
the full-suite runner (which reads the last twelve lines).

## What a FAIL means, and the top three causes

1. **`T2` or `T4` passed** — the gate is not enforcing the closed set. Most often the colour
   extractor matches a *substring* of the badge markdown rather than the colour position, so a
   decorative variant sneaks through.
2. **`T3`/`T5` restore failed** — the gate cached its verdict or reads a stale file; a gate that
   cannot come back from a FAIL is as useless as one that never fails.
3. **`T6` failed** — the gate refuses a README with no badge row. That is a FAIL-bluff: absence
   of the subject is not a violation of the subject's rule.

## Related scripts

- `scripts/gates/cm_badge_closed_color_vocabulary.sh` — the gate.
- `scripts/gates/cm_badge_machine_derived_source_mutation_test.sh`, `cm_badge_self_validated_mutation_test.sh` — the sibling badge pairs.
- `scripts/badges/compute_badges.sh` — the badge computer.
- `Constitution.md` §1.1, §11.4.259, §11.4.201(1).

## Last verified

2026-12-05T03:19:00Z — read directly from
`scripts/gates/cm_badge_closed_color_vocabulary_mutation_test.sh` (lines 1–30, 61–128). Not
executed here.
