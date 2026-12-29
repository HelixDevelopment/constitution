# jev-calibrate — guide

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-05 |
| Last modified | 2026-12-29T19:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [The status file (read this before writing a consumer)](#the-status-file-read-this-before-writing-a-consumer)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/jev/jev-calibrate.sh` (332 lines).
Tests: `tests/jev/` gate-logic suites; the paired mutation for its wiring lives with those suites.

## Overview

The constitution-side §11.4.285 calibration loop: an LLM labels sampled **shadow** decisions and
thresholds are **earned per question type**. A type enters `enforce` only when its calibrated
agreement meets a floor and its sample meets a minimum; below that it stays in shadow.

The header is explicit that this is a **different tool** from claude_toolkit's
`scripts/jev-calibrate.sh` (`label|sweep|check` over operator-supplied ground truth, with a
`decisions.lock.json` lock). The two do not share a file format;
`docs/jev/governance-guide.md` is the disambiguation.

## Prerequisites

- `bash`, `jq`, and an LLM provider reachable by the labelling call.
- `decisions.jsonl` in `$JEV_STATE_DIR`; thresholds written to `$JEV_CONFIG_DIR`.
- At least `--sample` calibratable rows per type (promotion floor 30).

## Usage

```sh
jev-calibrate.sh [--now] [--sample N] [--question-type T] [--alias A] [--dry-run]
```

Sampling is **deterministic**: sort calibratable decisions by `ts`, take every k-th to reach
`--sample` (default 50/type). A random sample would make two runs over the same record disagree,
which turns a threshold into a coin flip.

## Exit codes / failure contract

| Code | Meaning |
| --- | --- |
| `0` | report produced — **promotion is data, not an exit code** |
| `1` | nothing to calibrate (no decisions / no calibratable rows) |
| `2` | usage error, or a required tool missing (cannot determine) |
| `3` | `labeler-failed`: every label call of the run failed (zero labeled, at least one error). Such a run promotes nothing. Thresholds earned against unchanged inputs are kept untouched; when the inputs changed (or a file is unreadable) the existing demotion of promoted types and endpoint groups applies, as before |

The `0`-on-nothing-promoted rule matters: a run that labelled 30 rows and promoted nothing is a
successful run. Signalling it as a failure would pressure the next operator into lowering the floor.

## The status file (read this before writing a consumer)

`$JEV_STATE_DIR/jev-calibration-status.json`, written atomically on every non-dry run (also when
nothing was calibratable), schema version 1:

| Field | Meaning |
| --- | --- |
| `last_run_ts` | `NOW` of the last run |
| `result` | `calibrated` \| `nothing-calibratable` \| `no-decisions` \| `labeler-failed` (all label calls failed: exit 3, extra `labeler` = `{cause, errors, alias}` with a cause class `authentication` or `unavailable`, per-type reason `labeler-failed (<cause>)`, `samples_watermark_ts` and `inputs_fingerprint` NOT advanced so the samples are labeled again once the labeler works; a partial failure is unchanged) |
| `floor`, `min_sample` | the thresholds in force for this run |
| `rows` | `{total, calibratable, skipped_uncalibratable}` |
| `per_type` | per type: `{n, agreement, promoted, mode, reason}` |
| `demoted` | previously promoted types now reverted to shadow — also printed loudly on stderr |
| `samples_watermark_ts` | max `ts` of calibratable rows seen; the schedule trigger counts rows newer than this |
| `next_due_ts` | `last_run_ts + JEV_CALIBRATE_INTERVAL_S` (default 86400) — advisory, the timers decide |
| `trigger_n` | `JEV_CALIBRATE_TRIGGER_N` (default 200) |

## Edge cases

- **Demotion is loud.** A type that loses its calibration is printed on stderr as well as recorded,
  because a silent demotion looks identical to a type that was never promoted.
- `--dry-run` writes no status file. A reader that treats "no status file" as "never calibrated" is
  correct after a dry run and wrong after a successful one — check `result`.
- `labeler-failed` (exit 3) means NO label call worked, for example because the labeler alias login expired; fix the alias (or set `MAIN_LLM_ALIAS`) and re-run. The scheduler passes exit 3 through, so the timer unit shows as failed; after it the `trigger` and `stale` runs wait `JEV_CALIBRATE_FAILED_BACKOFF_S` (default 21600 = 6 h; `0` disables the wait) while the daily and weekly runs still retry. A failed run keeps `samples_watermark_ts` and `inputs_fingerprint`, and it does not rewrite thresholds when the inputs (constitution revision, decision model) are unchanged since they were earned: promotion stays as it was and the status reports it. When the inputs changed, a promoted type is demoted to shadow as before (a stale enforce threshold must not run under changed rules); a repeated failed run then rewrites nothing. The banner and the daily report print `labeler-failed` and the cause class. Thresholds on disk whose inputs fingerprint was never recorded (status file lost, unreadable or older) are of unknown origin and are never kept on a failed run: they are demoted, as on main.
- `nothing-calibratable` is a real, recorded outcome. It is how you distinguish "the sampler is
  broken" from "the layer logged no decisions".
- The claude_toolkit calibrator's `decisions.lock.json` is **not** this tool's lock; a lock file
  from the other tool does not serialise this one.

## Internal behaviour

Sample (deterministic) → label by type through the LLM → compute agreement per type → compare
against floor and minimum sample → promote / demote → write thresholds and the status file
atomically.

## Related scripts

- [`jev-calibrate-schedule`](jev-calibrate-schedule.md) — the timers that call this.
- [`lib_calibrate_rows`](lib_calibrate_rows.md) — the ONE row selection, shared with the scheduler.
- [`jev-status`](jev-status.md) — reports `mode` per type from these thresholds.
- `docs/jev/governance-guide.md` — the two-calibrators disambiguation.

## Last verified date

2026-12-05 — header, usage, exit codes and the status-file schema read at this revision. Not
executed.
