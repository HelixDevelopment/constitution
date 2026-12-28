# tests/context/fixtures/live_ab_cases.py — cases of the WP8 harness suite

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-26 |
| Last modified | 2026-12-27T12:00:00Z |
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
The Python cases run by `test_live_ab.sh`. Transcript, record and usage data in it are fixture inputs; every record produced through its fixture runner carries `evidence_class: gate-logic-fixture`.

## Prerequisites
`python3` (stdlib only).

## Usage examples
```bash
LIVE_AB=scripts/context/live_ab.py python3 -I tests/context/fixtures/live_ab_cases.py .
```

## Output and exit codes
Round 4 adds the signal cases, driven by `tests/context/fixtures/live_ab_signal_driver.py` (fixture child only). PASS/FAIL per case and a `SUMMARY` line; exit 1 on any failure.

## Edge cases
Not a test entry point on its own (manifest class `fixture`); it is run by `test_live_ab.sh`.

## Related scripts
[test_live_ab](test_live_ab.md).

## Last verified
2026-12-26: written with the WP8 harness change (Roadmap-Item CON-PENDING-CTXOPT-WP8). No live run was made; see the guide for the honest limits.
