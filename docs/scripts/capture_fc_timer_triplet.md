# capture_fc_timer_triplet.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:29:00Z |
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

`capture_fc_timer_triplet.sh` **produces the only evidence shape** that `test_fc_timer_golden_output.sh` accepts
for its real FR-002 / T-A01 comparison: a same-run **triplet** of `pre_build_verification.sh` captures plus a
provenance manifest.

The triplet is `FC0a` + `FC0b` (two runs **without** timers — their own diff is the noise floor) and `FC1` (one
run **with** timers), all launched under **one run-id** against the **same tree** in the **same time window**.

This file exists because of a §11.4.250 heuristic-tower finding. Rounds 1–5 of T048 kept adding
pairing/classification heuristics to the golden test so it could auto-discover *historical, non-concurrent*
captures of a drifting, flaky suite and compare them. Every heuristic compensated for that one primitive defect.
Round 6 removes the primitive: the golden test no longer pairs anything; it *requires* a triplet this harness
produced. Concurrent capture is the round-4 reviewer's manual method made mechanical.

Spec 004-fast-dev-cycles T015/T048; plan.md T-A01.

## Prerequisites

- `bash`, a `pre_build_verification.sh` that can run without timers and with them, and enough host headroom to
  run three captures concurrently.

## Usage examples

```bash
bash scripts/fastcycle/tests/capture_fc_timer_triplet.sh \
  --tree /path/to/tree --workdir /tmp/triplet
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All three members captured and the provenance manifest written. |
| non-zero | A member failed to capture, or the manifest could not be written — in which case there is **no** accepted evidence shape to hand to the golden test. |

A partial triplet is not evidence: the noise floor requires **both** FC0a and FC0b from the same window, so a
run that produces only FC1 leaves nothing comparable.

## Internal behaviour

- **Concurrent by default**: all three members start together, exactly as the reviewer's manual method did. A
  sequential capture drifts across the suite's own flakiness and the comparison then measures the drift, not the
  timer.
- **The provenance manifest is the point of the run-id.** It pins which three captures belong together, so the
  golden test cannot later pair a capture from Monday with one from Friday — the failure mode the removed
  heuristics were trying to detect after the fact.
- **The noise floor is measured, not assumed**: the FC0a-vs-FC0b diff is what "the same run twice" looks like, and
  FC1 is only meaningful relative to it.

## Edge cases

- **Host contention during capture** inflates both the noise floor and the timer numbers — which is why the three
  members share one window rather than one machine-idle assumption.
- **A tree edited between member starts** invalidates the triplet; the manifest pins the tree state for exactly
  this reason.
- **Reusing a `--workdir`** can mix captures from two runs; use a fresh directory.
- **One member killed** leaves an incomplete triplet and a non-zero exit — the correct outcome, never a
  two-member "close enough" comparison.

## Related scripts

- `scripts/fastcycle/tests/test_fc_timer_golden_output.sh` — the only consumer; it accepts nothing else.
- `scripts/fastcycle/timing/fc_timer_selftest.sh` — the timer's own self-test.
- `scripts/fastcycle/pre_build_verification.sh` — the pipeline being captured.
