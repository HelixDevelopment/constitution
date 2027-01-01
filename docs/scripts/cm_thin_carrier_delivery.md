# scripts/gates/cm_thin_carrier_delivery.sh — CM-THIN-CARRIER-DELIVERY (WP5a)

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

Checks the carrier form declaration: a control needle first (a good tree resolves, three bad trees are refused), then exactly one row per carrier and no extra row, each carrier resolving through `carrier_body` with its form agreeing with its file, a `cards` carrier at most 210000 B, and lockstep (all four `full` or none, as the §11.4.157 amendment of 2026-12-24 says). At WP5a all four carriers are `full`, so nothing changes in any committed carrier.

## Prerequisites

`bash`, `awk`, `cmp`, `mktemp`.

## Usage examples

```bash
bash scripts/gates/cm_thin_carrier_delivery.sh
bash scripts/gates/cm_thin_carrier_delivery.sh --root /path/to/tree
```

## Exit codes

`0` PASS; `1` FAIL; `2` BLIND (a control needle failed, or `config/carrier_forms.tsv` is absent: an absent declaration is not "nothing to check"); `64` usage.

## Edge cases

A declaration with a row for an unknown carrier fails. A carrier that is thin while another is `full` fails (lockstep). The gate does not yet check that a thin carrier keeps every anchor id: that is the generator work (WP5b).

## Related scripts

`scripts/gates/cm_thin_carrier_delivery_mutation_test.sh`, `scripts/gates/lib/carrier_body.sh`.

## Last verified

2026-12-24T20:49:57Z: evidence under `docs/qa/ctx_wp5a/` (RED and GREEN runs, three-state gate matrix before and after, mutation run).
