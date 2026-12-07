# jev-start-gate — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T08:18:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The defect it closes](#the-defect-it-closes)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/jev/jev-start-gate.sh` (36 lines).
Tests: exercised indirectly by the `jev-place` suite; the trace seam `JEV_TRACE_FILE` records every
call.

## Overview

The **gated start process** of [`jev-place`](jev-place.md) (§11.4.291, round 14, review R13-B1). It
is not meant to be run by a person:

```sh
jev-start-gate.sh <fifo> <out> <seconds> <llmctl> start <profile>
```

The header states the ordering invariant it exists to enforce: the start process exists **before**
the start intent that names it is written, and it runs `llmctl start` only after it reads the word
`go` from the FIFO — which `jev-place.sh` writes only **after** the registry write that holds the
starting mark and the intent naming *this* process (pid + start time). So every `llmctl start` that
runs is named by a durable intent, and an intent names a process whose life covers the whole start.

## The defect it closes

Round 13 judged a start intent by its starter alone. A starter SIGKILLed mid-`llmctl start` left the
start running (it is no longer that process's child); another acquire read the unit absent, removed
the intent, stopped, and dropped the set; the start then brought the unit up with **no set, no
lease, no owed stop, and no intent** — and the next acquire adopted it as operator-started. That is
a model leak: a running decision model nothing owns and nothing will stop.

## Prerequisites

- `bash`, a FIFO created by the parent, and the `llmctl` binary path passed as an argument.
- Only `jev-place.sh` invokes it, as a background child, **outside** the lease lock.

## Usage

Parent-driven only. The three positional arguments before `llmctl` are the gate FIFO, the output
file, and the bounded timeout in seconds.

## Exit codes / failure contract

| Situation | Effect |
| --- | --- |
| `go` read from the FIFO | runs `llmctl start <profile>`, writes its result to `<out>`, exits with the start's status |
| parent dies before `go` | the gate is never opened, so `llmctl` **never runs** — the recorded property that makes the intent safe |
| timeout elapses before `go` | no start; the parent records the failed intent |

The contract is about **ordering**, not status: the guarantee is "a start that ran is named by a
durable intent", which holds because the intent write precedes the `go` write.

## Edge cases

- The FIFO is opened **read-write first** (never blocks), then reopened read-only through
  `/proc/self/fd` (never blocks: a writer exists), then the read-write descriptor is closed. That
  sequence is what lets the child wait without deadlocking if the parent has not opened its end yet
  — a plain blocking open on a FIFO whose writer never arrives is the classic hang.
- A starter that dies **after** opening the gate leaves a start that the parent's failure path must
  recognise through the named process (pid + start time), not through "is my child alive".
- Timeouts are bounded by the parent's `JEV_LLMCTL_START_TIMEOUT`; this process does not add a
  second, competing deadline.

## Internal behaviour

Open the FIFO sequentially as described → block for `go` (or the timeout) → on `go`, `exec`-style run
`llmctl start <profile>` writing to `<out>` → propagate the status.

## Related scripts

- [`jev-place`](jev-place.md) — the only caller; owns the registry, the lock and the mark.
- [`lib_decide`](lib_decide.md) — capacity classification used when choosing the profile to start.
- §11.4.291(J) — the shared-instance lease rules this ordering implements.

## Last verified date

2026-12-05 — the whole file (36 lines) header and its ordering invariant read at this revision. Not
executed.
