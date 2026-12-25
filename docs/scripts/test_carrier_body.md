# scripts/gates/test_carrier_body.sh — test-first suite for carrier_body (WP5a)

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

Twenty-two cases over scratch roots: all-full, core form, missing row, missing target, dangling link, both form disagreements, unknown form, no declaration, a non-carrier name, duplicate row, a path outside the root, the sourced-function form, a row naming another carrier's full text, an absolute and a relative symlink escape, `--check` on a good, a broken and an undeclared tree, and a `carriers/full` directory without a declaration. Written before the library; its first run (library absent) is the recorded RED in `docs/qa/ctx_wp5a/red_carrier_body.txt`.

## Prerequisites

`bash`, `awk`, `cmp`, `mktemp`.

## Usage examples

```bash
nice -n 15 bash scripts/gates/test_carrier_body.sh
```

## Exit codes

`0` every case passes; `1` a case failed (or the library is missing).

## Edge cases

Scratch roots are removed by a trap. The real tree is only read.

## Related scripts

`scripts/gates/lib/carrier_body.sh`, `docs/scripts/carrier_body.md`.

## Last verified

2026-12-24T20:49:57Z: evidence under `docs/qa/ctx_wp5a/` (RED and GREEN runs, three-state gate matrix before and after, mutation run).
