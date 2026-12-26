# scripts/context/carrier_generate.py — generate the thin carrier form (WP5b)

| Field | Value |
| --- | --- |
| Revision | 1 |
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

Generates the four governance carriers in the form declared for them: `full` (the root file is the full text, kept at `carriers/full/<STEM>.full.md`), `core` (header + L0 core + L1 index) or `cards` (core + every L2 card). The thin text is deterministic (no dates, no paths). `--write` changes the declaration and the root files of ALL selected carriers atomically: staged files, then replaced, and any failure (including a failing `carrier_body.sh --check` afterwards) puts every carrier back byte-for-byte. `--check` verifies the tree already equals what `--write` would produce; `--emit DIR` writes the thin text to a directory and touches nothing else.

## Prerequisites

`bash`, `python3`, `git`; the tree must carry `config/carrier_forms.tsv`, `progressive/` and `scripts/gates/lib/carrier_body.sh` (context-efficiency WP1, WP2, WP5a).

## Usage examples

```bash
python3 scripts/context/carrier_generate.py --form cards --carrier all --check
python3 scripts/context/carrier_generate.py --form cards --carrier all --emit /path/to/dir
python3 scripts/context/carrier_generate.py --form full --carrier all --write   # roll back
```

## Exit codes

`0` done or equal; `1` refused (move away from or back to `full` must cover all four carriers, size limit of `config/context/layer_limits.json`, stale layers, a post-check failure); `2` environment or internal error; `64` usage.

## Edge cases

A partly-full declaration is refused (§11.4.157 lockstep). Stale `progressive/` layers are refused (it runs `build_layers.py --check` unless `--skip-layer-check`). The test hook `HELIX_CARRIER_GENERATE_FAIL_AFTER=N` injects a failure after N replacements to prove the rollback. Leftover `.tmp-cg` files after a failure in the middle of a replacement are not cleaned (UNCONFIRMED beyond the injected case). The real repository carriers are not flipped by WP5b.

## Related scripts

`scripts/context/context_mode.sh`, `scripts/gates/lib/carrier_body.sh`, `scripts/context/build_layers.py`, `tests/context/test_carrier_generate.sh`.

## Last verified

2026-12-26: see `docs/qa/ctx_wp5b/` for the recorded runs; the real carriers of the repository are NOT flipped by this work item (that is WP9).
