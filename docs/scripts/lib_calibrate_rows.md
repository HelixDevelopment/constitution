# lib_calibrate_rows — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T08:24:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Exports](#exports)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/jev/lib_calibrate_rows.sh` (39 lines).
Tests: `tests/jev/`; used by [`jev-calibrate`](jev-calibrate.md) and
[`jev-calibrate-schedule`](jev-calibrate-schedule.md).

## Overview

The **ONE** calibratable-row selection shared by the calibrator and its scheduler. Source it; do not
exec it.

The defect it closes is recorded in the header (lines 2-5): review 2026-12-03 D11 — the scheduler
counted rows with its **own, weaker** `jq` program (no line-by-line parse, no answer / `state_text`
rules), so a truncated line made it **undercount** and it counted rows the calibrator would never
label. Both now call these functions; there is no second copy of the selection to drift.

That is the same class as [`lib_decide`](lib_decide.md): two implementations of one predicate
diverge, and the divergence shows up as a scheduler that thinks work exists when the worker finds
none — or worse, the reverse, a scheduler that never fires because it counted zero.

## Exports

| Name | Meaning |
| --- | --- |
| `JEV_CAL_JQ_ROWS` | `jq` filter: one input object → one TSV row `(ts, type, conf, prompt-json, answer, endpoint\|model)`, or nothing |
| `JEV_CAL_JQ_RAW` | the same, preceded by the tolerant per-line parse (use with `jq -R`) |
| `jev_cal_rows <file>` | print the calibratable rows (TSV, one per row); **never fails on a bad line** |
| `jev_cal_new_count <file> <wm>` | number of calibratable rows whose `ts` (epoch seconds) is `> <wm>`; `0` for a missing/empty file |

## Prerequisites

- `bash`, `jq`.
- A `calibration-samples.jsonl` written by the decision layer.

## Usage

```sh
. scripts/jev/lib_calibrate_rows.sh
jev_cal_rows "$STATE/calibration-samples.jsonl" | wc -l
jev_cal_new_count "$STATE/calibration-samples.jsonl" 1735689600
```

## Exit codes / failure contract

`jev_cal_rows` **never fails on a bad line** — the tolerant per-line parse is the point. A truncated
JSONL line is skipped, not fatal: a single damaged row must not stop a calibration run that has
hundreds of good rows.

`jev_cal_new_count` returns `0` for a missing or empty file. Read that carefully: **zero is the
answer for "no file" and for "no new rows" alike.** A caller that treats `0` as proof that the file
exists will misreport a missing samples file as "nothing new" — the §11.4.201(6) false-null. Check
existence separately when the distinction matters.

## Edge cases

- `ts` is epoch **seconds**; a millisecond value silently makes every row look newer than any sane
  watermark, which fires the trigger on every run.
- The watermark (`samples_watermark_ts` in `jev-calibration-status.json`) is advanced by the
  calibrator, not by this library — a counter that advances on count rather than on run would
  re-fire forever.
- Rows with a non-string `question`, or with `criteria` that is not a non-empty object, are not
  calibratable; they are excluded by the filter, not by a later check.

## Internal behaviour

`JEV_CAL_JQ_RAW` applies a `-R` line parse and then `JEV_CAL_JQ_ROWS` to each line, so the same
predicate serves a whole-file read and a per-line stream. The functions wrap the filter with the
appropriate `jq` invocation and print TSV.

## Related scripts

- [`jev-calibrate`](jev-calibrate.md) — the calibrator that labels the selected rows.
- [`jev-calibrate-schedule`](jev-calibrate-schedule.md) — the scheduler that counts with the same
  predicate.
- [`lib_decide`](lib_decide.md) — the sibling shared-predicate library.

## Last verified date

2026-12-05 — the whole file (39 lines) exports, the D11 record and the zero-is-ambiguous contract
read at this revision. Not executed.
