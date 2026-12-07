# test_review_record_backfill_evidence_r2_regression.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

T085 US2 round-2 remediation regression (finding I-R2-8, IMPORTANT, 2026-09-30). It proves that
`review_record.py gate` no longer accepts a hand-authored **backfill** row as genuine review coverage
unless its `source_evidence` resolves to a REAL, EXISTING file. The defect was reproduced live before the
fix: a fabricated backfill row claiming `opus`/`xhigh`/`GO`/zero-findings with
`source_evidence="none really"` was accepted at `rc=0 COVERED`.

The suite was revised on 2026-10-08 (T048 restart round 1, R7 B1): backfill rows record **history** and
are never gate coverage, however well cited — so R2 now asserts that. R3b previously asserted that a
producer-written verdict file (`{"verdict":"GO"}` with no reviewer identity) recorded via `record` was
COVERED; that *was* the self-certification path R7 B1 reported, so it now asserts UNCOVERED, and R3c is
the genuine negative control (a reviewer-authored verdict with an authenticated dispatch). R5's
cwd-determinism check was re-pointed at that genuine live record, whose verdict can actually change if
resolution were cwd-anchored.

## Prerequisites

- `sh`, `python3`, the real `review/review_record.py`, and the scratch `records/` dir the suite creates.
- A host where the genuine-record path can run: the helper `lib/review_record_genuine.sh` builds a real
  record through the real `record` CLI, and some legs need `podman` or `setfacl`. A leg that cannot run is
  SKIPPED by name, never silently dropped.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_review_record_backfill_evidence_r2_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check ran and passed. |
| `1` | Any check FAILed. |
| `77` | Every check that RAN passed, but ≥ 1 proof leg was SKIPPED (named on its `SKIP: <leg> -- <why>` line). SKIP, never PASS (CON-033 round 3, review R2-F3). |

`77` is the important row: before that round convention, a skipped leg printed a `NOTE: … SKIPPED` line and
the suite exited `0`, so every runner counting exit status recorded a PASS for proof that never ran — the
mechanism that hid R2-F2.

## Internal behaviour

- **R1 (golden-bad)** is I-R2-8's own exact repro: a fabricated backfill row with an untraceable
  `source_evidence` placeholder must NOT count as coverage.
- **R2** asserts the stronger, post-R7 rule: even a well-cited backfill row is history only and never
  gate coverage.
- **R3b** asserts a producer-written verdict with no reviewer identity records as UNCOVERED.
- **R3c** is the genuine negative control: a reviewer-authored verdict with an authenticated dispatch is
  COVERED. Without it, "everything is UNCOVERED" would pass the suite.
- **R5** re-runs the genuine record from a different working directory to prove resolution is not
  cwd-anchored (the verdict would change if it were).
- Every check is a real invocation of the real tool (§11.4.199).

## Edge cases

- A host without `podman unshare` or `setfacl` will legitimately exit `77`; a CI job that treats any
  non-zero as a hard failure must special-case `77` or the run reads as broken.
- The suite creates and removes a `SCRATCH` dir per run (`trap … EXIT INT TERM`); a killed run leaves it
  behind.
- R2's stronger rule means older backfill-authored evidence that once counted now cannot — historical
  verdicts are not re-scored, so a mixed-era store will legitimately report fewer COVERED batches.

## Related scripts

- `test_review_record_evidence_hash_r5_regression.sh` — the round-5 forgery suite; same "genuine live
  record is the negative control" structure and the same `lib/review_record_genuine.sh` helper.
- `test_review_record_gate_authority_r1_regression.sh` … `_r4_regression.sh` — the four authority rounds.
- `test_review_record_skip_status_red.sh` — the suite that pins the `77`-is-SKIP behaviour mechanically.
