# cm_production_readiness_tracker_present_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T19:21:10Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Honest boundary](#honest-boundary)

## Overview
The paired §1.1 meta-test for `cm_production_readiness_tracker_present.sh`
(`CM-PRODUCTION-READINESS-TRACKER-PRESENT`, §11.4.260). §11.4.260 mandates a specific
document — a per-component × invariant × evidence matrix over a CLOSED ten-invariant set —
and has no independent tree state to compare it against, so the document IS the condition.
This is the config-validity class `docs/research/root_cause_mistake_pattern.md` §3.2 allows
explicitly, not the archetype failure of mutating a proxy ledger a gate happens to read.
Each case builds a whole scratch project root with its own `docs/PRODUCTION_READINESS.md`
and its own git index.

## Prerequisites
`bash`, `git`, `python3`, `mktemp`.

## Usage examples
```bash
scripts/gates/cm_production_readiness_tracker_present_mutation_test.sh
# exits 0 only when every case holds AND every mutant is caught
```

## Edge cases
- `G3` is present-but-untracked: a tracker outside the index has no diff, no history and no
  authorship (§11.4.215), so it must FAIL.
- `G5` removes the `**T**` (testability) legend token: the invariant set is closed, so an
  undeclared invariant must FAIL rather than silently vanish from the matrix and the badge.
- `G6` keeps the legend but drops the matrix: a two-column `| Field | Value |` metadata pair
  must not satisfy the matrix check (this was a real false PASS in the gate's first version).
- `CM_PRTRACKER_GATE_UNDER_TEST` overrides the gate path for the mutants.

## Internal behaviour
1. Six cases run against the real gate: complete, absent, untracked, no header, one
   invariant token removed, legend-without-matrix.
2. Five mutants must each be caught: `GM0` identity, `GM1` the closed-set token check
   disabled, `GM2` the matrix check disabled, `GM3` absence returning PASS, `GM4` the
   tracked-ness check bypassed.
3. Output is `PASS:`/`FAIL:` lines plus `SUMMARY pass=N fail=M`. Measured 2026-12-06:
   `SUMMARY pass=11 fail=0`.

## Related scripts
- `scripts/gates/cm_production_readiness_tracker_present.sh` — the gate under test.
- `scripts/testing/doc_header_scaffold.py` — the canonical §11.4.44 header engine whose two
  accepted spellings the gate mirrors.
- `scripts/badges/compute_badges.sh` — the §11.4.259 badge that reads the tracker.
- `docs/scripts/cm_production_readiness_tracker_present.md` — the gate's guide.

## Honest boundary
The harness proves the gate can see a missing tracker, a missing header, a missing invariant
and a missing matrix. It does not prove any cell's claim true — that is §11.4.262 /
§11.4.226, and the gate declares it a NOT-CHECKED gap.

**Last verified:** 2026-12-06 (`pass=11 fail=0`).
