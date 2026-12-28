# tests/context/router_golden.py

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
Golden runner and recall measurement for the router. Each fixture under `tests/context/golden/` (dev and holdout) or `tests/context/golden_independent/` gives a task text or command and the anchors a labeller says are required (and forbidden ones, and whether a fallback is expected). It reports recall, recall inside the budget, over-selection, determinism over N runs, p95 latency and that the shadow log holds no prompt text.

## Prerequisites
`python3` (standard library only).

## Usage examples
```bash
python3 -I tests/context/router_golden.py --root . --runs 3 --split all
python3 -I tests/context/router_golden.py --fixtures tests/context/golden_independent
```

## Output and exit codes
`ok`/`FAIL` per fixture and a `SUMMARY` JSON line; exit 0 only when no fixture failed. Recall is labelled anchors found / labelled anchors; the size figures are bytes/4 proxies.

## Edge cases
The dev and holdout labels were written by the same agent that wrote the pin table, so they are not independent evidence; the independent set was labelled by a separate agent reading only the cards, index and rule files.

## Internal behaviour
Runs the router per fixture N times, compares outputs byte for byte, then scores.

## Related scripts
[router](router.md), [cm_context_router](cm_context_router.md).

## Last verified
2026-12-25: see `docs/qa/ctx_wp3_allowlist/README.md` for the captured runs. PROVISIONAL: independent review owed.
