# jev-calibrate-schedule — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T08:29:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Why the trigger timer counts rows and not runs](#why-the-trigger-timer-counts-rows-and-not-runs)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/jev/jev-calibrate-schedule.sh` (158 lines).
Tests: `tests/jev/`; counts rows through [`lib_calibrate_rows`](lib_calibrate_rows.md).

## Overview

Installs, uninstalls and runs the gated calibration that three `systemd --user` timers trigger
(§11.4.285; J-04, 2026-12-01):

| Timer | Cadence | What it does |
| --- | --- | --- |
| `jev-calibrate.timer` | daily | low CPU/IO priority, **host-load gated** |
| `jev-calibrate-weekly.timer` | weekly | full recalibration, larger sample (`JEV_CALIBRATE_WEEKLY_SAMPLE`, default 200) |
| `jev-calibrate-trigger.timer` | every 15 min | runs calibration only when ≥ `JEV_CALIBRATE_TRIGGER_N` (default 200) **new** calibratable rows exist since the last run |

Manual `jev-calibrate.sh --now` is unchanged and independent.

## Prerequisites

- `systemd --user` on the host (the script installs user units only, never system-level).
- A watermark source: `samples_watermark_ts` in `jev-calibration-status.json`.

## Usage

Deliberately dry-run by default, like the sibling installers:

```sh
jev-calibrate-schedule.sh            # print what would be written/run; change nothing
jev-calibrate-schedule.sh --apply    # write the units, daemon-reload, enable the timers
```

## Exit codes / failure contract

| Code | Meaning |
| --- | --- |
| `0` | installed/printed ok |
| `1` | a step failed |
| `2` | usage error |

## Why the trigger timer counts rows and not runs

The 15-minute timer is the one that can waste the most work: a calibration that labels 200 rows is
expensive, and running it every 15 minutes on an unchanged record would burn the provider budget for
nothing. So the trigger fires on **new rows since the watermark**, not on elapsed time — and the
count is computed by the calibrator's own predicate
([`lib_calibrate_rows`](lib_calibrate_rows.md)), because the previous, weaker local `jq` program
undercounted and counted rows the calibrator would never label (review 2026-12-03 D11).

## Edge cases

- A **missing** `calibration-samples.jsonl` and an **empty** one both count as zero new rows
  (`jev_cal_new_count` returns 0 for both). The trigger therefore cannot distinguish "nothing new"
  from "the samples file vanished" — if that distinction matters, check existence in a separate
  step rather than reading the count as proof.
- `next_due_ts` in the status file is **advisory**; the timers decide. A consumer that gates on it
  instead of the timers will disagree with reality whenever a timer was stopped manually.
- The host-load gate on the daily timer exists so a calibration never competes with interactive
  work; removing it to "get calibration done faster" is how a background job becomes a stall.

## Internal behaviour

Render the three unit files → (with `--apply`) write them to the user unit directory,
`daemon-reload`, enable the timers → the trigger unit runs a bounded count and only then invokes the
calibrator.

## Related scripts

- [`jev-calibrate`](jev-calibrate.md) — the calibrator these timers drive.
- [`lib_calibrate_rows`](lib_calibrate_rows.md) — the shared row predicate.
- [`install_report_timer`](install_report_timer.md) — the sibling timer installer for the daily
  report.

## Last verified date

2026-12-05 — header timer table, dry-run default and the D11 note read at this revision. Not
executed.
