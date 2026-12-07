# test_fc_timer_golden_output_r5_regression.sh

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

T048 round-5 findings `R5-I2` + `m3` regression guard for `test_fc_timer_golden_output.sh` (which was rewritten
in round 6). It is one of six per-round guards around that file; each guard targets findings a review raised
against **the golden test itself**, not against the product.

`R5-I2`: the golden test's auto-discovery paired a without-timers and a with-timers log **182,792 s (~2.1 days)
apart**, called the noise floor "SAME-WINDOW" **without measuring anything**, and reported a false "genuine
candidate". The reviewer's §11.4.250 assessment was to stop adding pairing heuristics: **require a same-run
triplet**. Round 6 did exactly that — the golden test now pairs nothing and compares only a validated triplet from
`capture_fc_timer_triplet.sh`.

`m3`: nothing verified that a log was really captured with the timer setting its filename claims. Fixed at the
source — each triplet member's own section TSV sits at an exact, member-unique path, and the golden test
**re-counts** it.

## Prerequisites

- `bash`, `git`, `mktemp`.
- `scripts/fastcycle/lib/golden_triplet_fixture.sh` (the stand-in pre-build) and
  `capture_fc_timer_triplet.sh` — every case runs the **real harness** and the **real golden test** end to end;
  no code is extracted from either file.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_fc_timer_golden_output_r5_regression.sh
```

No flags: the file takes no arguments and reads no environment configuration.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check held; prints `=== R5-I2/m3 REGRESSION GUARD: ALL CHECKS PASS ===`. |
| `1`..`N` | `exit "$fail"` where `fail` is the **failure COUNT**. |

**This is a contract deviation and should be read carefully:** the file ends with `exit "$fail"`, so three
failed checks produce **exit 3**, not exit 1. Under C-001, `3` means "self-test failed, no result written" and
`2` means "usage/config" — here they simply mean "three checks failed" and "two checks failed". A caller that
branches on the C-001 table (or on `2`/`3` specifically) will mis-classify a failing run. Treat any non-zero as
"failed, read the `FAILURES ABOVE` block", and see the same note in the sibling `r7`/`r8`/`r10`/`r14`/
`r1restart`/`r22` guides.

The only other exit is `1` from the `mktemp -d` guard before any check runs.

## Internal behaviour

- Every case runs the **real harness** (with `lib/golden_triplet_fixture.sh` standing in for the pre-build) and
  the **real golden test** end to end. Nothing re-implements either side; a case that passes because the fixture
  or the harness was stubbed would prove nothing.
- Each **load-bearing** check is then proven by running the **same case against a MUTATED COPY** of the golden
  test. The named target is the round-5 reviewer's own proposed fix ("enforce a declared maximum … window"):
  deleting the window refusal must turn the out-of-window case from an honest SKIP into a comparison. If the
  mutation does not flip the verdict, the refusal was decoration.
- Cases: **(S1)** the reviewer's `R5-I2` repro shape — old without-timers + new with-timers logs 182,792 s apart,
  differing, **no triplet** → honest SKIP, exit `0`, no comparison, no "SAME-WINDOW", no mismatch. **(S2)** a
  valid identical triplet → `FR-002` PASS. **(S3c)** a **non-integer window is a FATAL usage error (exit `2`)**,
  never silently defaulted.
- `control needle` helper: a mutated-file anchor must be found **exactly once** (`anchor found $hits times
  (want 1)`), so a mutation that silently failed to apply cannot be mistaken for a surviving mutant.

## Edge cases

- The mutation cases depend on **literal anchor strings** in the golden test. An unrelated edit that reflows
  those lines makes the control needle report `want 1` and fails the guard for a reason unrelated to the finding —
  which is the intended behaviour (a silent no-op mutation is exactly the failure mode being prevented), but it
  means this file is coupled to the golden test's text.
- There is **no `skip` counter and no `SUMMARY pass=N` line**; the only summary is the single PASS/FAILURES line.
- The `182,792 s` figure is a **recorded measurement from the reviewer's repro**, reproduced in the fixture. It is
  not a threshold.
- `exit "$fail"` means a run with, say, five failures is indistinguishable from a config error by exit code alone
  — the printed banner is the authoritative verdict.

## Related scripts

- `scripts/fastcycle/tests/test_fc_timer_golden_output.sh` — the file under guard.
- `scripts/fastcycle/tests/test_fc_timer_golden_output_r7_regression.sh`, `_r8_`, `_r10_`, `_r14_`,
  `_r1restart_`, `_r22_` — the sibling guards; all share the `exit "$fail"` shape.
- `scripts/fastcycle/tests/capture_fc_timer_triplet.sh` — the harness whose triplet the cases drive.
- `scripts/fastcycle/lib/golden_triplet_fixture.sh` — the stand-in pre-build.
