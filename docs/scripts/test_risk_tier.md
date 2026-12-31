# tests/review/test_risk_tier.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-31 |
| Last modified | 2026-12-31T09:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Related scripts](#related-scripts)

## Overview
Golden table of 48 merged-PR diffs (at least 40 required), unknown path is T3, BLIND cases (empty, blank, NUL, `..`, absolute, missing file, malformed map), Jev and other protected paths are T3, determinism over 3 runs, order independence, the map and tool are T3, and no other file references the tool. `RISK_TIER` and `RISK_TIER_MAP` select the tool and map under test.

## Related scripts
[risk_tier.md](risk_tier.md), [test_risk_tier_mutation.md](test_risk_tier_mutation.md).
