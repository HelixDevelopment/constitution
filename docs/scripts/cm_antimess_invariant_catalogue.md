# cm_antimess_invariant_catalogue.sh — user guide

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
`CM-ANTIMESS-INVARIANT-CATALOGUE` enforces §11.4.233(A): the anti-mess invariant catalogue
(`config/antimess_invariants.tsv`) must be a REAL inventory, not prose. Every row carries the
seven declared fields; `plane` and `reconcile_class` and `evidence` come from closed sets; all
four persistent planes (R/G/S/P) carry at least one invariant; ids are `INV-<plane>-NN` and
unique; and every `detector` path **exists and is executable** in the measured tree.

## Prerequisites
`bash`, `python3`, `mktemp`. The catalogue and the detectors are both resolved under `--repo`,
so a shadow tree needs both copied.

## Usage
```bash
bash scripts/gates/cm_antimess_invariant_catalogue.sh              # measure this repo
bash scripts/gates/cm_antimess_invariant_catalogue.sh --quiet      # verdict lines only
bash scripts/gates/cm_antimess_invariant_catalogue.sh --repo /path/to/tree
bash scripts/gates/cm_antimess_invariant_catalogue.sh --config FILE
```
Exit `0` PASS, `1` FAIL (each offending row printed as `FAIL: line N field: reason`),
`2` BLIND (catalogue absent, zero rows, `python3` absent, or the control needle failed).

## What it does NOT check
It asserts the inventory is real — no ghost detector, no uncovered plane, no duplicate id. It
does **not** assert that a listed invariant is the right one, nor that its detector decides
correctly; the detector's own suite and `CM-ANTIMESS-LOOP-IS-A-GUARD` cover that half. It also
does not re-check `paired_test` runnability, `reconcile_class` semantics beyond the closed set,
or any naming axis — one catalogue, three independently-failing conditions (§11.4.251).

## Edge cases
* **Zero rows is BLIND, never PASS.** A broken reader and a fully-covered system look identical
  on an empty catalogue (§11.4.201(6)), so the gate refuses to call it clean.
* **The control needle runs only on the PASS path.** On a FAIL the validator has already shown
  it can see an invalid row; on a PASS the needle hands it a deliberately FALSE inventory (a
  ghost detector, a reused id) and requires a named refusal.
* **A detector that exists but is not executable FAILs**: it cannot decide anything, so the row
  would be a claim with no seam behind it.

## Internal behaviour
A single embedded Python validator does the work; the needle calls the *same* function, so the
needle certifies the code path the verdict used. Nothing in the measured tree is written.

## Related
`cm_antimess_loop_is_a_guard.sh` (§11.4.233(E)), `cm_antimess_control_data_plane_split.sh`
(§11.4.233(F)) — the same rows, different conditions. Paired suite:
`cm_antimess_invariant_catalogue_mutation_test.sh`.

## Last verified
2026-12-07 — `PASS` on this tree (7 rows, 4 planes, needle PASS); paired suite 15/15.
