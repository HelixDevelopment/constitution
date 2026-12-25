# scripts/gates/prove_thin_carrier_matrix.sh — three-state gate matrix (WP5a)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-24 |
| Last modified | 2026-12-24T20:49:57Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Runs 13 carrier-reading gates against a scratch copy of a tree in three carrier states (all `full`, all `core`, one `core`) and prints one TSV line per gate and state. Run on `git archive github/main` it is the recorded RED (`matrix_before.tsv`: all 13 gates blind or failing with thin carriers (10 BLIND, 3 FAIL, in both thin states)); run on this tree it is the GREEN (`matrix_after.tsv`: 13 of 13 exit 0 in all three states).

## Prerequisites

`bash`, `awk`, `cmp`, `python3`, the gates.

## Usage examples

```bash
nice -n 15 bash scripts/gates/prove_thin_carrier_matrix.sh --label AFTER   # --src defaults to this tree
```

## Exit codes

`0` the matrix was printed and every gate exited 0 in every state; `1` a gate did not exit 0 in some state (the matrix is still printed; run on a tree before WP5a this is the expected RED); `2` environment.

## Edge cases

The scratch copy omits `docs`, `submodules`, `specs`, `assets`, `tests`, `.git`, PDFs and HTML. `cm_canonical_root_clarity` is not in the matrix: it needs a consumer root and WP5a does not change it.

## Related scripts

`scripts/gates/lib/carrier_body.sh`.

## Last verified

2026-12-24T20:49:57Z: evidence under `docs/qa/ctx_wp5a/` (RED and GREEN runs, three-state gate matrix before and after, mutation run).
