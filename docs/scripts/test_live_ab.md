# tests/context/test_live_ab.sh — suite of the WP8 harness

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-26 |
| Last modified | 2026-12-27T15:00:00Z |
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
Runs `tests/context/fixtures/live_ab_cases.py` (321 cases) in a fake HOME. The cases are gate-logic unit tests: they prove the harness plans 246 runs under the 260 cap, refuses pay-as-you-go keys, fable and unconfirmed tiers, records only provider usage, labels fixture records, stops on the real 429 shapes, counts starts in a write-ahead ledger, redacts the token, resumes without retrying failures and reports honestly. They start no real CLI, use no network and never pass `--live`.

## Prerequisites
`bash`, `python3`.

## Usage examples
```bash
bash tests/context/test_live_ab.sh
LIVE_AB=/path/to/copy/live_ab.py bash tests/context/test_live_ab.sh   # test a mutated copy
```

## Output and exit codes
Round 4 adds the signal, setsid-grandchild, timeout-ceiling, unusable-binary, empty-ledger and survivor cases; round 5 adds the empty-scan streak, twelve repeated normal ends, escape-form redaction, timeout snapshot, the reap guards, SIGQUIT / ignored SIGHUP and the 10**400 timeout (316 in total at the round-5 head); the structural replacement adds five cases for the reviewer survivors (combined-streak bound, signal-path snapshot, merged timeout snapshot, scan gap, ignored SIGTERM and SIGQUIT) (321 in total). One PASS/FAIL line per case, then `SUMMARY N cases, M failed`; exit 0 only when none failed.

## Edge cases
Test-first: `docs/qa/ctx_wp8/red_missing_tool.txt` records the run against a missing tool. The suite proves the harness logic, not any live behaviour; the live comparison is not made.

## Related scripts
[live_ab](live_ab.md), [test_live_ab_mutation](test_live_ab_mutation.md), [live_ab_cases](live_ab_cases.md).

## Last verified
2026-12-26: written with the WP8 harness change (Roadmap-Item CON-PENDING-CTXOPT-WP8). No live run was made; see the guide for the honest limits.
