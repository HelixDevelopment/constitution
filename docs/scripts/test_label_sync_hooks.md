# test_label_sync_hooks — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T08:02:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Why the latency bound is a contract, not a nicety](#why-the-latency-bound-is-a-contract-not-a-nicety)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/hooks/test_label_sync_hooks.sh` (1231 lines).
Tests under test: the hooks under `scripts/label-sync/hooks/`, the alias-switch signal, the claude
toolkit wrapper `scripts/label-sync/toolkit/cma_label_hook.sh`, the installer
`scripts/label-sync/install_label_sync.sh`, and its `post_update_hook.sh` wiring.

## Overview

The hermetic suite for the label-sync **hooks + wiring** stream (§11.4.182 labels, §11.4.208 request
ledger, §11.4.228 / §11.4.164 auto-wiring). It is the one place that proves a label emitted by a
hook is the label the guard accepts and the label the operator reads — the three surfaces that drift
apart if each is tested only against itself.

## Prerequisites

- `bash`, `jq`, the `labelctl`/`label-busd` binaries (or a prebuilt dir passed via `LS_TEST_BIN`).
- A live-alias signal the hooks can read; the suite seeds it.

## Usage

```sh
bash scripts/hooks/test_label_sync_hooks.sh [--keep] [--fail-fast]

# env
LS_TEST_BIN=<dir>        reuse a prebuilt labelctl/label-busd dir
LS_LATENCY_MS=<ms>       per-hook median latency bound (default 150)
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every case PASSed |
| `1` | at least one case FAILed |

`--fail-fast` stops at the first FAIL and exists so that
`scripts/label-sync/prove_hook_mutations.sh` can use this suite as its oracle — a mutation test that
runs the whole suite per mutant wastes minutes per kill.

## Why the latency bound is a contract, not a nicety

`LS_LATENCY_MS` defaults to 150 ms and is asserted per hook. These hooks run on the critical path of
every tool call and every prompt, so a hook that takes a second is a hook that makes the whole
session feel broken — and, worse, it is a hook the operator will disable. A hook with no timeout
stalls every tool call; a hook with a slow body stalls them all by its own latency. The bound is the
observable proxy for "this is cheap enough to keep".

## Edge cases

- **An honest `?` field is never a failure.** A hook that could not resolve the model or effort
  emits `?`, and both the guard and this suite must treat that as valid (§11.4.182's honest-`?`
  rule). A suite that required a concrete model would force every hook to invent one.
- `--keep` leaves the temp tree in place for inspection; the default removes it, so a failed run
  does not accumulate state.
- Reusing a prebuilt binary dir (`LS_TEST_BIN`) skips the build, which is what makes the suite fast
  enough to sit inside a mutation loop — but it also means the suite tests whatever binary you
  point it at, so a stale dir produces a green run against old code.

## Internal behaviour

Seed a fake label bus and alias signal → for each case install the hook wiring in a temp home → fire
the hook event → read the emitted label / ledger row → compare against the expected label → record
per-hook latency → aggregate.

## Related scripts

- [`test_guard_track_branch_label`](test_guard_track_branch_label.md) — the consumer of the labels
  this suite produces.
- `scripts/label-sync/prove_hook_mutations.sh` — uses this suite as its fail-fast oracle.
- `scripts/label-sync/labelctl.sh` — the label bus CLI.
- `scripts/label-sync/install_label_sync.sh` — the installer exercised here.

## Last verified date

2026-12-05 — header, usage, the two environment contracts and the latency bound read at this
revision. Not executed.
