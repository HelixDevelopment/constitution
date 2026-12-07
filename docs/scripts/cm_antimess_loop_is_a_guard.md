# cm_antimess_loop_is_a_guard.sh — user guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [What it does NOT check](#what-it-does-not-check)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related](#related)
- [Last verified](#last-verified)

## Overview
`CM-ANTIMESS-LOOP-IS-A-GUARD` enforces §11.4.233(E) with §11.4.115(F)'s mechanical half: every
catalogue-declared detector must name a **distinct, existing, executable** paired §1.1 test. A
detector never observed failing mints no verdicts, so a catalogue row whose paired test is a
ghost is a registered loop nobody can prove can refuse. The gate also refuses a detector that
names **itself** as its paired test — the §11.4.249 `gate = verifier` collapse.

## Prerequisites
`bash`, `python3`, `mktemp`; the catalogue from `config/antimess_invariants.tsv`.

## Usage
```bash
bash scripts/gates/cm_antimess_loop_is_a_guard.sh [--repo DIR] [--config FILE] [--quiet]
```
Exit `0` PASS, `1` FAIL (each offender printed as `FAIL: line N paired_test: reason`),
`2` BLIND (catalogue absent, zero rows, `python3` absent, or the control needle failed).

## What it does NOT check
It does **not** re-check the catalogue schema, its closed-set values or its plane coverage —
those are `CM-ANTIMESS-INVARIANT-CATALOGUE`'s condition, and restating them here would be the
second-source-of-truth decay §11.4.251 forbids. It also cannot read intent: that the paired test
really ships a golden-good **and** a golden-bad fixture stays §11.4.107(10) review territory,
which the gate's PASS line states out loud rather than implying completeness.

## Edge cases
* A paired test that exists but is not executable FAILs (nobody can run it).
* A paired test equal to the detector FAILs even when both files are executable.
* Zero rows is BLIND: "every detector is guarded" over an empty set is vacuous, not clean.
* The needle plants a ghost paired test **and** a self-referencing one; the validator must refuse
  both, or the gate reports BLIND instead of PASS.

## Internal behaviour
One embedded Python validator; the needle invokes the same function. The measured tree is
read-only.

## Related
`cm_antimess_invariant_catalogue.sh` (§11.4.233(A)), `cm_antimess_control_data_plane_split.sh`
(§11.4.233(F)). Paired suite: `cm_antimess_loop_is_a_guard_mutation_test.sh`.

## Last verified
2026-12-07 — `PASS` on this tree (7 detectors, needle PASS); paired suite 12/12.
