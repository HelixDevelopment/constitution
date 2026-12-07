# cm_mutation_score_on_diff_mutation_test.sh — the §1.1 proof that the threshold check and the blind-kill control needle both bite

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:45:00Z |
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

The paired mutation for `cm_mutation_score_on_diff.sh` (`CM-MUTATION-SCORE-ON-DIFF`, feature
002-anti-slop-enforcement, T408b). The gate asserts a diff's mutation score meets a threshold, and — the
half that makes the number meaningful — that the kill command was not blind.

Two mutations, each targeted at a **specific assertion**, and both are one-operator flips inside the
gate's own selftest:

| Id | Mutation | What must stop being refused |
| --- | --- | --- |
| `M1` | the score comparison `[ "$_pct" -lt "$_tv" ]` → `-gt` | the golden-TRUE fixture (a partial suite measured at **60%** against a **70%** fixture threshold) |
| `M2` | the engine's **control needle** — the sentinel-mutant guard's `-eq 0` → `-eq 999` | the blind-control case must stop reporting `KILLER_BLIND` |

`M2` is the one the header singles out: without it, *"the tests killed nothing"* and *"the kill command
can detect nothing"* collapse into the same `0%`, and the second is not a measurement at all
(§11.4.201(7)(b)). A mutation score is only evidence while the instrument is proven sighted.

The harness also carries an `assert_control` step: the **unmutated** copy must PASS its own selftest.
Without that, every "the mutation was caught" conclusion would be indistinguishable from a selftest that
fails for any reason.

## Prerequisites

POSIX `sh`, the gate and its engine, `mktemp -d`. Writes **only** inside the temp dir it removes on exit;
it never edits the tracked gate or engine (§11.4.84 — a mutation harness that mutates the working tree is
how mutation residue gets committed).

## Usage examples

```bash
sh scripts/gates/cm_mutation_score_on_diff_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every mutation was CAUGHT (the mutated gate's selftest failed) |
| `1` | a mutation SURVIVED — the gate is not validated by that assertion |
| `2` | setup error |

House convention including `2`. Output lines are `MUT-TEST<TAB>FAIL<TAB><label> — SURVIVED (mutated gate
selftest still rc=0; the assertion is decoration)` and a final
`MUT-TEST<TAB>SUMMARY<TAB>pass=<n> fail=<n>`.

## What a FAIL means, and the top three causes

1. **`M2` survived** — a blind kill command is no longer detected, so a `0%` mutation score is reported
   as a real result. This is the false-null §11.4.201(7)(b) exists to forbid.
2. **`M1` survived** — the threshold comparison is inverted or absent, so a partial suite below the
   threshold is accepted.
3. **`assert_control` failed** — the unmutated gate fails its own selftest, so the whole run measures
   nothing. Fix the gate before trusting any "caught" line.

## Related scripts

- `scripts/gates/cm_mutation_score_on_diff.sh` — the gate; `scripts/gates/mutation_score_kill_map.tsv` and `mutation_score_threshold.txt` — its checked-in data.
- `scripts/gates/cm_control_needle_required_mutation_test.sh` — the general needle rule this `M2` instantiates.
- `Constitution.md` §1.1, §11.4.115(F), §11.4.201(7)(b), §11.4.84.

## Last verified

2026-12-05T04:45:00Z — read directly from `scripts/gates/cm_mutation_score_on_diff_mutation_test.sh`
(lines 1–34 and the tail). Not executed here.
