# tests/context/test_router.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-25 |
| Last modified | 2026-12-25T22:00:00Z |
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
Suite for `router.py`, written before the router: golden fixtures with a reviewer-written oracle, fixture count and group coverage, determinism, bounded fail-closed fallback at every budget tier, the push class after an ambiguous prompt, class order by risk, must/should never overlapping, blocking of an unparseable risky command, exit 2 on unreadable input, shadow-only mode, declarations that only add, the data check, truncation of a huge prompt, and control needles.

## Prerequisites
`bash`, `python3`.

## Usage examples
```bash
nice -n 15 bash tests/context/test_router.sh      # env ROUTER, ROUTER_ROOT, ROUTER_RUNS
```

## Output and exit codes
`ok`/`FAIL` per check and `N passed, M failed`; exit 0 only when none failed (54 checks at landing).

## Edge cases
Fake HOME inside a mktemp directory; never touches the operator's shadow log.

## Internal behaviour
Each check runs the router on a payload file and compares one field.

## Related scripts
[router](router.md), [test_router_mutation](test_router_mutation.md).

## Last verified
2026-12-25: see `docs/qa/ctx_wp3/README.md` for the captured runs. PROVISIONAL: independent review owed.
