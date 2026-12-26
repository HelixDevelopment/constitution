# scripts/gates/cm_live_ab_harness.sh — gate CM-LIVE-AB-HARNESS-GUARDED

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-26 |
| Last modified | 2026-12-26T12:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Output and exit codes](#output-and-exit-codes)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Checks the guard values of the WP8 harness without starting a run: the engine's dry plan gives 246 runs, `hard_cap` is between 246 and 260, the engine keeps its code ceiling `HARD_CAP_MAX = 260`, the alias class is subscription, the credential variable is not an API-key variable, no tier is fable, the operator confirmation is recorded, and no live-run test passes the live flag.

## Prerequisites
`bash`, `python3`.

## Usage examples
```bash
bash scripts/gates/cm_live_ab_harness.sh [PROJECT_ROOT]
```

## Output and exit codes
Findings, then `VERDICT<TAB>PASS|FAIL|BLIND`; exit 0 / 1 / 2 (BLIND: an input or the engine is unreadable).

## Edge cases
The check of the live flag is a text scan of the harness tests; it proves no test names the flag as a quoted argument, not that no other route to a live run exists.

## Related scripts
[cm_live_ab_harness_mutation_test](cm_live_ab_harness_mutation_test.md), [live_ab](live_ab.md).

## Last verified
2026-12-26: written with the WP8 harness change (Roadmap-Item CON-PENDING-CTXOPT-WP8). No live run was made; see the guide for the honest limits.
