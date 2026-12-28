# scripts/context/thin_tree_matrix.sh — run tests on a full and a thinned tree (WP5b)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-26 |
| Last modified | 2026-12-26T00:00:00Z |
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

Clones the repository twice with `git clone --no-local` (origin removed), generates the thin `cards` form for all four carriers in the second clone, COMMITS it there (verifying a clean tree and a thin `HEAD:CLAUDE.md`), and runs each script of a list in both clones with a fake HOME, a scrubbed PATH (`/usr/bin:/bin`, plus `MATRIX_EXTRA_PATH` when set), `nice` and a per-run cap. The header line records the revision, the thin commit and the form. Prints one TSV line per script and state and a verdict per script: `SAME-PASS`, `THIN-ONLY-FAIL`, `FULL-ONLY-FAIL`, `BOTH-FAIL-SAME-RC`, `BOTH-FAIL-DIAGNOSED` (a row of the `--known FILE` list: script, rc, reason), `BOTH-FAIL-DIFFERENT-RC`, `SKIPPED` (rc 77), `CAPPED` (124/137) or `MISSING`. The source tree is never changed.

## Prerequisites

`bash`, `python3`, `git`; the tree must carry `config/carrier_forms.tsv`, `progressive/` and `scripts/gates/lib/carrier_body.sh` (context-efficiency WP1, WP2, WP5a).

## Usage examples

```bash
bash scripts/context/thin_tree_matrix.sh --list docs/qa/ctx_wp5b_f7/invalid_unverified_rows.txt --cap 900 --known known.tsv --out /path/result.tsv
```

## Exit codes

`0` every row is `SAME-PASS` or `BOTH-FAIL-DIAGNOSED`; `1` at least one `THIN-ONLY-FAIL`; `3` any other verdict (capped, differing return codes, missing, skipped, undiagnosed both-fail); `2` environment error (empty list, bad `--cap`, missing script list, clone failure).

## Edge cases

Only COMMITTED content is tested (the clone is of a revision). A BOTH-FAIL result is not a thin-carrier finding; it is listed honestly. A run that hits the cap is CAPPED, never PASS.

## Related scripts

`scripts/gates/prove_thin_carrier_matrix.sh`, `scripts/context/carrier_generate.py`.

## Last verified

2026-12-26: see `docs/qa/ctx_wp5b/` for the recorded runs; the real carriers of the repository are NOT flipped by this work item (that is WP9).
