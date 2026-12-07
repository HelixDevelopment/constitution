# jev-place — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T08:16:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Sharp edges worth knowing before reading the code](#sharp-edges-worth-knowing-before-reading-the-code)
- [Environment (names only)](#environment-names-only)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/jev/jev-place.sh` (see the file; the header documents every subcommand
and every exit code).
Tests: `tests/jev/` gate-logic suites, including `tests/jev/fixtures/mark_census.py` driven by the
`JEV_TRACE_FILE` seam.

## Overview

The capacity-gated **local** decision-model placement producer (§11.4.291): it reads
`llmctl capacity --json` under the §11.4.291(C) contract table, keeps a per-user **lease set** per
profile, starts the best fitting `systemone`-native decide profile **on demand**, keeps the
llmctl-local entry of the decision-endpoint cache as a **view derived from the lease registry**, and
stops the model when the **last** lease is released — only a model this producer started.

It never calls `llmctl enable`, `disable`, `switch` or `auto`; every llmctl call is time-bounded and
none runs while the lease lock is held.

## Usage

```sh
jev-place.sh verdict   [--json]                # placement state + verdict per candidate (no start, no stop)
jev-place.sh acquire   <holder> [--pid P] [--ttl S]
jev-place.sh heartbeat <holder>                # refresh a lease
jev-place.sh release   <holder>                # drop a lease; last release stops every constitution-started model
jev-place.sh reap                              # drop leases whose holder pid is dead or heartbeat expired
jev-place.sh status    [--json]                # lease sets + last placement entry + current route
```

## Exit codes / failure contract

| Code | Meaning |
| --- | --- |
| `0` | done |
| `2` | usage / config error / cannot determine (`jq` absent) |
| `3` | `heartbeat`: the holder holds **no** lease (released, reaped, released because its endpoint went, or never taken) — the session must **not** route locally; a lease is never assumed (§11.4.291(J)(1)) |
| `4` | lease lock timeout — no lease taken, the caller falls back |
| `5` | no local placement (no fit / undetermined / start refused / join refused / gateway refused); the placement entry names the fallback route |
| `6` | `release`: an `llmctl stop` failed or timed out — the lease set is **kept** (with `stop_failed {at, rc}`) and retried later, never orphaned |

The distinction between `3` and `4` is the point: `3` says "you hold nothing, do not route locally",
`4` says "I could not even decide, fall back". Collapsing them lets a session route to a model it
has no lease on.

## Sharp edges worth knowing before reading the code

- **A start is named by the intent and judged as a process, not by its starter alone** (Round 14,
  review R13-B1). Round 13 judged a start intent by its starter; a starter SIGKILLed while its
  bounded `llmctl start` was in flight left that start running, another acquire read the unit absent,
  removed the intent, stopped and dropped the set — and the start then brought the unit up with no
  set, no lease, no owed stop: the next acquire adopted it as operator-started (a leak). Now every
  start runs in [`jev-start-gate`](jev-start-gate.md), spawned **before** the starting mark; the mark
  and the intent are written in one registry write naming that process; only then is the gate opened.
- **A stop that is not run because the set changed before its turn is not a failure** — `release`
  exits `0` for it and logs `not run at its turn: <reason>`.
- **`JEV_LEASE_TTL` must exceed the re-evaluation cadence plus the llmctl timeout**; otherwise it is
  a config error and refused (§11.4.291(J)(1)). A TTL shorter than the cadence guarantees a lease
  reaped while its holder is still alive.

## Environment (names only)

`JEV_LLMCTL_BIN`, `JEV_LLMCTL_TIMEOUT` (20 s read), `JEV_LLMCTL_START_TIMEOUT` (300 s start/stop),
`JEV_PLACE_PROFILES`, `JEV_PLACE_PROTOCOLS`, `JEV_PLACE_MAX`, `JEV_LEASE_TTL` (900 s),
`JEV_REEVAL_CADENCE` (300 s), `JEV_LOCK_TIMEOUT` (10 s), `JEV_RECORD_RETRIES` (3), `JEV_PROJECT`,
`LLMCTL_TENANT_ID`, `JEV_STATE_DIR` / `JEV_HOME`, `CMA_PROVIDERS_DIR`, `LLMCTL_GATEWAY_URL` /
`LLMCTL_CACERT`, and the test-only clock/trace seams `JEV_NOW_FILE`, `JEV_NOW_EPOCH`, `JEV_MONO_FILE`,
`JEV_TRACE_FILE` (all gated on `JEV_TEST=1`).

## Edge cases

- An operator-started model is **never** stopped by `release`: the registry records
  `constitution_started` per set, and only those are stopped.
- A holder whose pid is dead or whose heartbeat expired is reaped by `reap`, resolved through the
  real process command line, not a bare name match.
- `verdict` and `status` are read-only; they never start or stop anything.

## Related scripts

- [`jev-start-gate`](jev-start-gate.md) — the gated start process.
- [`lib_decide`](lib_decide.md) — usable-capacity classification, shared with the gate.
- [`jev-status`](jev-status.md) — surfaces the current route.
- `scripts/gates/cm_jev_detection.sh` — the detection gate.

## Last verified date

2026-12-05 — header usage, exit-code table, the Round-14 start-intent fix and the env list read at
this revision. Not executed.
