# scripts/gates/cm_thin_carrier_delivery_mutation_test.sh — paired mutation test (WP5a)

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

Mutates one condition per case and requires the verdict to flip: a form changed without its file, one carrier thin and three full, a missing row, a missing full text, a duplicate row, an unknown carrier row, an oversize `cards` carrier, an absent declaration, `carrier_body` returning the thin file (the gate is BLIND, and a wired gate on a thin tree does not PASS), an anchor deleted from a full text, an anchor duplicated in a full text; plus the fail-closed set on an index-style thin tree (a thin file that still carries one block-start per anchor): the library removed, all full texts missing, a row naming another carrier's full text, a deleted declaration, a form-word typo, a thin hub nested in a consumer root, a `carrier_body` error; each must end in FAIL or BLIND, never PASS; plus controls: the real tree, an unmutated thin tree and an unmutated index tree pass. Measured 2026-12-25: 44 of 44 (round 2 adds the fail-closed cases for the state-fields wired gate and the mirror lockstep gate).

## Prerequisites

`bash`, `awk`, `cmp`, `python3`, `cp`.

## Usage examples

```bash
nice -n 15 bash scripts/gates/cm_thin_carrier_delivery_mutation_test.sh
```

## Exit codes

`0` all killed and controls green; `1` a survivor or a failed control; `2` environment.

## Edge cases

The thin tree is a scratch copy of the repository (several hundred MB), removed on exit. Takes about a minute.

## Related scripts

`scripts/gates/cm_thin_carrier_delivery.sh`.

## Last verified

2026-12-24T20:49:57Z: evidence under `docs/qa/ctx_wp5a/` (RED and GREEN runs, three-state gate matrix before and after, mutation run).
