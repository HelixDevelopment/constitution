# test_fc_timer_golden_output_r1restart_regression.sh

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

Regression guard for `test_fc_timer_golden_output.sh` covering the T048 **RESTART** round-1 findings `R2-B1`,
`R2-M2` and `R2-M3`. Built on `lib/golden_triplet_fixture.sh`: every fixture is captured by the **real**
`capture_fc_timer_triplet.sh` driving the stand-in pre-build and judged by the **real** golden test end to end —
nothing here re-implements either.

The defect is the most instructive in the whole family because it shows why a verdict-set comparison needs **two
independent channels**. Measured on the real `20261002T195009Z` triplet: when a gate's stderr lands between its
`echo -n "...: "` prompt and its verdict, the verdict is printed on the **next** line as a bare `OK` / `OK (detail)`
— **3 gates** in the real `FC0a` log. The verdict regex needs `... OK` on one line, so those verdicts were silently
dropped. And because every real member exits `1` (58 pre-existing failures), the exit-code channel could not see
one extra FAIL either. **A displaced `OK`→`FAIL` flip in `FC1` therefore PASSED** (reviewer fixture: 14/0, rc=0).

## Prerequisites

- `bash`, `git`, `mktemp`.
- `capture_fc_timer_triplet.sh` and `lib/golden_triplet_fixture.sh`.
- No arguments, no environment configuration.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_fc_timer_golden_output_r1restart_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check held; prints `=== R1-RESTART REGRESSION: ALL CHECKS PASS ===`. |
| `1`..`N` | `exit "$fail"` with `fail` = the **number of failed checks**. |

Family-wide deviation from C-001: the exit status is a **count of failures**, so `2` means "two checks failed", not
"usage/config", and `3` means "three checks failed", not "self-test failed". A caller must treat the status as
zero/non-zero and read the banner.

## Internal behaviour

Each case is one channel of the two-channel comparison:

| Case | Fixture | Expected |
| --- | --- | --- |
| `D1` | displaced bare `OK` → `FAIL` in `FC1` only; exits `1/1/1`; **equal** `Failed:` counters | **FAIL** — caught only by prompt/verdict **pairing** |
| `D1b` | displaced `OK (detail)` → `FAIL (detail)` | **FAIL** |
| `D2` | identical verdict lines, but `FC1` `Failed: 59` vs twins `58`; exits `1/1/1` | **FAIL** — caught only by the line-independent **summary-counter** channel |
| `D3` | **golden-FALSE**: displaced verdict + counters identical in all three | **PASS** (`rc 0`) |
| `D4` | noise floor: `FC0b`'s counters differ, verdicts identical | **SKIP**, never an `FR-002` PASS |
| `D5` | `FC1` has no readable summary counters (crash before summary) | **FAIL** |
| `D6` | `R2-M3`: a member log path containing `/` | triplet **invalid** (`rc 1`); and the mutant **without** the basename check accepts it — the check is load-bearing |
| `D7` | `R2-M2`: a decoy manifest key `memberXFC0aXlog=` (a regex-metachar near miss) | must **not** collide with `member.FC0a.log`; triplet stays **valid** (`rc 0`) |

`D1` and `D2` are the two halves of the fix, and each is **individually necessary**: `D1` is invisible to the
counter channel (counters equal), `D2` is invisible to the verdict-line channel (lines identical). `D3` is the
false-positive guard — the pairing detector must not fire when nothing actually flipped. `D6` and `D7` are
**guard-viability** cases: each asserts that removing the specific check flips the outcome, so neither check can be
decoration.

## Edge cases

- `D3` is the row that makes the suite honest: without a golden-FALSE fixture, "every flip is caught" and "everything
  is reported as a flip" are indistinguishable.
- `D4` deliberately produces a **SKIP**, not a PASS. A noise-floor difference is not evidence either way; treating
  it as an `FR-002` PASS is the round-5-class defect.
- `D7`'s decoy key is a **regex-metachar near miss**: `memberXFC0aXlog=` differs from `member.FC0a.log` only in the
  metacharacter positions. An unescaped lookup treats the `.` as "any character" and matches the decoy — that is the
  actual defect `R2-M2` names, and escaping is what closes it.
- The 58/59 counters in `D2` are **recorded values from the real 20261002T195009Z run**, not thresholds.
- The whole suite exists because a real run **exits 1 on all members**; a project whose gates exit 0 would find the
  counter channel empty and `D5`-style missing-summary detection correspondingly more important.
- Non-zero exit is a count; no `SKIP` counter exists beyond the per-case messages.

## Related scripts

- `scripts/fastcycle/tests/test_fc_timer_golden_output.sh` — the file under guard.
- `scripts/fastcycle/tests/test_fc_timer_golden_output_r5_regression.sh` — the triplet-requirement guard that
  predates this one.
- `scripts/fastcycle/tests/test_fc_timer_golden_output_r7_regression.sh` — continues the same per-round series.
- `scripts/fastcycle/tests/capture_fc_timer_triplet.sh` — the real harness that captures every fixture.
- `scripts/fastcycle/lib/golden_triplet_fixture.sh` — the stand-in pre-build.
