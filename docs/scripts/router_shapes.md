# tests/context/router_shapes.py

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
- [Output and exit codes](#output-and-exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Golden cases of the router from the third review of PR 147: the 103 risky shapes of round 3 plus the 104 fresh shapes of the round-3 review (each must be classified or `unresolved` with the bounded fallback, never a silent none), 18 exact cases, a masking matrix (carrier reads, risky tails, separators), a pass with an unreadable catalog (every shape of both lists must be blocked, exit 2), quoted verbs, 100,000-character inputs, MCP payloads, broken JSON and shapes that must not block. `router_ordinary.txt` holds ordinary commands whose fallback share is measured.

## Prerequisites
`python3` (standard library only), the router and its tables.

## Usage examples
```bash
ROUTER=scripts/context/router.py ROUTER_ROOT=. python3 -I tests/context/router_shapes.py
```

## Output and exit codes
One `ok`/`FAIL` line per check and a final `N passed, M failed`; exit 0 only when nothing failed.

## Edge cases
The router runs with a fake HOME and no log; the unreadable-catalog pass uses a copy of the tables with broken JSON.

## Internal behaviour
Every check runs the router as a separate process. The shape list is data, so a new reviewer shape is one more entry.

## Related scripts
[router](router.md), [router_cases](router_cases.md), [test_router](test_router.md).

## Last verified
2026-12-26: 297 passed, 0 failed (PROVISIONAL: independent review owed).
