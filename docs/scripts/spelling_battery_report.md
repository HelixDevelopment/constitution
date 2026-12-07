# spelling_battery_report — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:33:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/hooks/spelling_battery_report.py` (39 lines).
Tests: its totals are asserted equal to the bypass suite's — no separate test file.

## Overview

Replays the committed option-**spelling** battery against
[`guard-destructive-paths`](guard-destructive-paths.md) and prints one line per spelling with the
**real** exit code, plus totals. It exists so the CHANGELOG numbers are machine evidence rather than
a claim (docstring, lines 3-6).

The spelling list lives in `test_guard_bypasses.py` (the review-round-2 F3 class). This script reads
that list with `ast` — **no import side effects** — then runs each spelling through the guard twice:
once wrapping a destructive command, once wrapping `echo hi`.

## Prerequisites

- `python3` (standard library: `ast`, `json`, `os`, `subprocess`, `sys`).
- `guard-destructive-paths.py` as a sibling file — the script resolves it from its own directory.

## Usage

```sh
spelling_battery_report.py
```

No arguments. Output is deterministic (no timestamps).

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every destructive row was BLOCKED (`rc 2`) and every benign row was ALLOWED (`rc 0`) |
| `1` | any row disagreed |

This is a **report with a verdict**, not a listener: it prints per-row detail and then decides. The
two-sided requirement is the point — a spelling that is merely always-blocked would score well on a
one-sided check while breaking every legitimate command that uses that spelling.

## Edge cases

- Reading the spelling list with `ast` instead of importing the module matters: importing
  `test_guard_bypasses.py` would execute it, and it is a test entry point.
- A guard that crashes (a third exit status) cannot satisfy either expectation, so a crash surfaces
  as a disagreement rather than as a silent pass.
- Totals must equal the bypass suite's totals. If they diverge, one of the two instruments is
  measuring a different population — fix the population, not the total.

## Internal behaviour

Parse `test_guard_bypasses.py` for the `SPELLINGS`-class literal → for each spelling build two JSON
Bash payloads → run the guard with each on stdin → compare the observed status against the expected
status → print one line per row → aggregate.

## Related scripts

- [`test_guard_bypasses`](test_guard_bypasses.md) — owns the spelling list and the payloads.
- [`test_guard_destructive_paths`](test_guard_destructive_paths.md) — the shell-side suite.
- [`guard-destructive-paths`](guard-destructive-paths.md) — the guard under measurement.

## Last verified date

2026-12-05 — the whole file (39 lines) read at this revision. Not executed.
