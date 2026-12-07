# cm_antimess_control_data_plane_split.sh — user guide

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
- [What it does NOT check — the honest boundary](#what-it-does-not-check-the-honest-boundary)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related](#related)
- [Last verified](#last-verified)

## Overview
`CM-ANTIMESS-CONTROL-DATA-PLANE-SPLIT` enforces §11.4.233(F): the control plane detects and
reconciles state and **never performs the data-plane work**. For every catalogue-declared
detector the gate reads each non-comment line and refuses a data-plane **invocation in command
position**: `git commit|push|add|merge|reset|checkout`, `commit_all.sh`, `commit_docs.sh`,
`push_all_upstreams.sh`, `build.sh`, and flash/deploy wrappers. A detector that commits is a
participant in the mess it reports — the §11.4.240 producer=verifier collapse one layer up.

## Prerequisites
`bash`, `python3`, `mktemp`; the catalogue from `config/antimess_invariants.tsv`.

## Usage
```bash
bash scripts/gates/cm_antimess_control_data_plane_split.sh [--repo DIR] [--config FILE] [--quiet]
```
Exit `0` PASS, `1` FAIL (each hit printed as `FAIL: line N detector: <id> (<file>:<line>)
invokes <why>: <line>`), `2` BLIND.

## What it does NOT check — the honest boundary
This is a **text instrument**. A verb assembled at run time (`"$GIT" commit`, an `eval` of a
decoded string, a helper that itself commits, a downloaded script) is **NOT seen**; that is a
declared NOT-CHECKED gap, not a claimed complete check. Comment lines are deliberately out of
scope so a detector that *documents* the split in prose is not failed for obeying it. Only the
detectors the catalogue declares are judged — a seam nobody catalogued is invisible here by
construction.

## Edge cases
* An echo that merely *mentions* `git commit` is spared: the pattern requires command position,
  and the control needle pins that direction explicitly (§11.4.201(1) — a false-positive refusal
  is a FAIL-bluff exactly as a false-negative pass is a PASS-bluff).
* Zero rows is BLIND.
* An unreadable detector is a FAIL on that row, never a silent skip.

## Internal behaviour
One embedded Python scanner; the needle runs the same `scan()` over a clean detector, a detector
that really invokes `git commit`, and a carrier line. All three directions must behave or the
gate reports BLIND.

## Related
`cm_antimess_invariant_catalogue.sh` (§11.4.233(A)), `cm_antimess_loop_is_a_guard.sh`
(§11.4.233(E)), §11.4.232 (the long-op data plane). Paired suite:
`cm_antimess_control_data_plane_split_mutation_test.sh`.

## Last verified
2026-12-07 — `PASS` on this tree (7 detectors, needle PASS); paired suite 11/11.
