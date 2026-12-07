# jev-report — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T08:33:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [What it contains](#what-it-contains)
- [Sharp edges](#sharp-edges)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/jev/jev-report.sh` (84 lines).
Tests: `tests/jev/`; consumes [`jev-status`](jev-status.md).

## Overview

A dated daily decision-layer report in Markdown (J-05). It covers the **local calendar day** (default
today) and is written atomically, mode `0600`, to:

```text
${JEV_REPORT_DIR:-<home>/.local/state/jev/reports}/jev-report-<date>.md
```

Re-running overwrites the same file. When run inside a governed project (`JEV_PROJECT_DIR`, else
`CLAUDE_PROJECT_DIR`, else the git work tree) **whose `docs/qa/` directory already exists**, a copy is
also emitted to `docs/qa/jev-report-<date>.md` — the directory is **never created**.

## Prerequisites

- `bash`, `jq`.
- `decisions.jsonl` rows for the day at `$JEV_STATE_DIR`.
- A project tree if the project copy is wanted.

## Usage

```sh
jev-report.sh [--date YYYY-MM-DD] [--no-live-credits] [--no-project]
```

`--no-project` (or `JEV_REPORT_NO_PROJECT=1`) turns off the project copy.

## Exit codes / failure contract

| Code | Meaning |
| --- | --- |
| `0` | report written |
| `2` | usage error, or no `jq` (cannot determine) |

## What it contains

- decisions per endpoint/result, from the day's `decisions.jsonl` rows;
- **failover events**;
- credits — OpenRouter **exact** via `jev-status.sh --live-credits` (10-minute cache); TypeSafe
  balance **UNKNOWN** (no API) plus logged token usage;
- calibration and agreement per type;
- local placement / models;
- the active endpoint.

## Sharp edges

- **`TypeSafe balance` is UNKNOWN by construction, not by omission.** There is no API to ask. A
  report that printed a number there would be inventing one — the report says `UNKNOWN` and prints
  logged token usage instead.
- **A key value is never written.** Mode `0600` is the second layer: the report names endpoints and
  status classes, never credentials.
- **The project copy never creates `docs/qa/`.** Emitting a file into a directory the project did not
  ask for is how a governance tool starts writing into trees that do not expect it.
- `--no-live-credits` makes the run fully offline; the report then shows the cached credit figure and
  the run is reproducible from local state alone.

## Edge cases

- A day with no decisions still produces a report: "no decisions" is a fact worth recording, and a
  missing file is indistinguishable from a broken timer.
- The report is per **local** calendar day. A run at 00:05 summarises the previous day only if
  `--date` names it; the default is today.
- Re-running for the same date overwrites — there is no append, so a correction produces a corrected
  file rather than a second one.

## Internal behaviour

Resolve the date and output paths → read the day's decision rows → gather status facts → render
Markdown → write atomically (`0600`) → optionally copy into the project's existing `docs/qa/`.

## Related scripts

- [`jev-status`](jev-status.md) — the fact source.
- [`jev-banner`](jev-banner.md) — the live surface of the same facts.
- [`install_report_timer`](install_report_timer.md) — the daily timer that runs this.
- [`jev-calibrate`](jev-calibrate.md) — produces the calibration figures reported.

## Last verified date

2026-12-05 — header, output paths, content list and the exit codes read at this revision. Not
executed.
