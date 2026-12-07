# jev-banner — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T08:31:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Sharp edges](#sharp-edges)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/jev/jev-banner.sh` (108 lines).
Tests: `tests/jev/`; consumes [`jev-status`](jev-status.md) `--json`.

## Overview

Two hook surfaces in one script (J-05):

```sh
jev-banner.sh                # compact (<= 10 lines) session-start banner on stdout
jev-banner.sh --hook-json    # the same text as {"hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":…}}
jev-banner.sh --periodic     # ONE line, only when it is worth printing (see below)
```

`--periodic` prints a single line when **(a)** `JEV_STATUS_INTERVAL_MIN` minutes (default 30) have
passed since the last line, **or (b)** something changed since the last line — active endpoint,
endpoint cooldown set, credits exhausted, calibration promoted/demoted, local decision model
started/stopped — and is **silent otherwise**.

## Prerequisites

- `bash`, `jq`.
- State at `$JEV_STATE_DIR/status-line-state.json` (atomic write; a corrupt file is rewritten).

## Usage

Installed as a `SessionStart` hook and a `UserPromptSubmit` hook.

## Exit codes / failure contract

| Code | Meaning |
| --- | --- |
| `0` | always, for a normal run — **a hook must not break a session** |
| `2` | usage error |

The `0`-always rule is the deliberate opposite of the guard hooks in `scripts/hooks/`: a banner is
advisory, so its failure must never refuse a prompt or a session start.

## Sharp edges

- **The periodic path uses `--light` and never opens `decisions.jsonl`.** A banner that reads the
  full decision log on every prompt is the latency defect that gets a hook disabled — the same reason
  the guard hooks are held to a 150 ms median.
- **The periodic line reads the credits cache only; it never hits the network.** The banner's own
  fetch path (`--live-credits`, 10-minute cache) is for the session-start banner, not for the prompt
  path.
- **A key value is never printed.** The banner shows endpoint identity, not credentials.
- The state file is written atomically; a corrupt one is rewritten rather than treated as fatal,
  because an unreadable banner state must not silence the banner forever.

## Edge cases

- "Silent otherwise" has to be genuinely silent: an implementation that prints an empty line every
  prompt adds noise to the transcript without carrying information. The state file is what makes the
  quiet path cheap.
- A change trigger fires on state transitions, not on value changes that do not matter — otherwise
  a fluctuating latency figure would print a line every prompt.

## Internal behaviour

Read state → get facts from `jev-status.sh --json` (the periodic path with `--light`) → decide
whether the interval elapsed or a listed fact changed → print one line (or the banner block) → write
the state atomically.

## Related scripts

- [`jev-status`](jev-status.md) — the fact source.
- [`jev-report`](jev-report.md) — the daily report of the same facts.
- [`install_report_timer`](install_report_timer.md) — the report's timer installer.
- `settings-hooks.json.tmpl` — the template that wires this hook; **a template only, never
  auto-installed**.

## Last verified date

2026-12-05 — header contract, the two trigger conditions and the exit-code rule read at this
revision. Not executed.
