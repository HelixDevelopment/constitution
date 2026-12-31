# tests/review/test_risk_tier_mutation.sh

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
Paired mutants applied to scratch copies: the unmutated copies must pass (control) and each of 12 mutants must make `test_risk_tier.sh` fail. Eight mutate the tool (unknown defaults to T0, lowest tier wins, first match wins, empty diff not BLIND, `..` accepted, backslash path accepted, malformed map tier accepted, input order leaks) and four delete map rows (Jev scripts, Jev name, gates, the map's own row).

## Related scripts
[risk_tier.md](risk_tier.md), [test_risk_tier.md](test_risk_tier.md).
