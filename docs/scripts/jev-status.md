# jev-status — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T08:14:00Z |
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

Source: `constitution/scripts/jev/jev-status.sh` (522 lines).
Tests: `tests/jev/`; consumed by [`jev-banner`](jev-banner.md) and [`jev-report`](jev-report.md).

## Overview

The decision-layer status reporter (§11.4.281(D)). Default output is human-readable sections; `--json`
emits a documented schema. Two fields carry the weight:

- `mode` — the **effective** mode (`shadow|enforce|unknown`), computed through the shared
  `jev_effective_mode`, **never** just the stored text;
- `mode_stored` and `mode_reason` — what the env file says, and why the effective mode differs.

`mcp_mode_mismatch` is `true` when any MCP `jev` entry's `JEV_MODE` differs from the env file's
stored `JEV_MODE`. That flag exists because "the operator set enforce in the env file" and "the
enforcing layer is what the MCP server is actually running" are different facts, and only one of
them is visible from the env file.

## Prerequisites

- `bash`, `jq` for `--json` (absent ⇒ exit 2).
- State at `$JEV_STATE_DIR`, config at `$JEV_CONFIG_DIR`, endpoint cache at `$CMA_PROVIDERS_DIR`.

## Usage

```sh
jev-status.sh          # human-readable sections
jev-status.sh --json   # machine-readable schema (version-tagged)
```

## Exit codes / failure contract

| Code | Meaning |
| --- | --- |
| `0` | report produced |
| `2` | usage error, or no JSON engine for `--json` |

A status reporter does not fail because the layer is unhealthy — an unhealthy layer is reported *in*
the report. Only "I cannot produce a report" exits non-zero.

## Edge cases

- **Stored ≠ effective is the normal degraded state.** Reading `mode_stored` and calling it the mode
  is the exact mistake the two-field split prevents; a consumer that binds to `mode_stored` will
  report `enforce` while the layer is in shadow.
- A missing `jev-detection.json` / `jev-thresholds.json` appears as `null`, not as an empty object:
  "no record" and "record with no endpoints" are different states and a consumer must be able to
  tell them apart.
- `--light` is the cheap variant used by the periodic banner path: it never opens `decisions.jsonl`.
  A status call from inside a hook must use `--light`; the full read on every prompt is the latency
  defect that gets a hook disabled.
- `--live-credits` fetches credits through a 10-minute cache; the banner reads the cache only.

## Internal behaviour

Load the detection record, thresholds, bootstrap stamp and env file → compute the effective mode via
the shared helper → detect MCP mismatches → render sections or JSON. Read-only: it writes nothing.

## Related scripts

- [`jev-banner`](jev-banner.md) — the session banner that consumes `--json` / `--light`.
- [`jev-report`](jev-report.md) — the daily dated report that embeds the same facts.
- [`jev-calibrate`](jev-calibrate.md) — writes the thresholds this reads.
- [`jev-place`](jev-place.md) — the placement producer whose route the report shows.

## Last verified date

2026-12-05 — header schema, the stored-vs-effective split and the exit codes read at this revision.
Not executed.
