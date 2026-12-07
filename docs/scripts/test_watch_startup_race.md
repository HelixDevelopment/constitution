# test_watch_startup_race — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T12:25:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Why a startup race needs its own test](#why-a-startup-race-needs-its-own-test)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/test_watch_startup_race.py` (157 lines).
Tests under test: [`index_watch`](../index_watch.md)'s cold-start lock-file race
(§11.4.115 / §11.4.224).

## Overview

A **RED-then-GREEN** regression test for a bug found live on 2026-09-25: `index_watch.py`'s `main()`
loop exits on [the cold-start condition] — meaning a watcher started against an index that is not yet
present dies immediately instead of waiting, and the run that needed supervision proceeds unsupervised.

## Prerequisites

- `python3`; the watcher; no real index required (the race is in the startup path).

## Usage

```sh
python3 test_watch_startup_race.py
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | the watcher survives the cold start (GREEN) |
| non-zero | the watcher exited on the race (RED) |

Run against an **unfixed** watcher this must fail; against the fixed one it must pass. That ordering is
the evidence that the test is a regression test and not a description.

## Why a startup race needs its own test

The failure is intermittent by nature: on a warm index the watcher never sees the cold state, so a
normal integration run passes. Only a test that forces the cold start observes it — and only a
deterministic one (no sleeps hoping to hit the window) is usable as a gate.

## Edge cases

- The test must construct the cold state explicitly (no lock file / no index) rather than racing a real
  startup, or it becomes the very flake it is written to catch.
- Because `main()` is a loop, "did not exit" must be asserted with a bounded wait, then terminated — a
  test that waits forever hangs CI.
- The fix introduced a grace period; the paired mutation
  ([`test_watch_startup_race_mutations`](test_watch_startup_race_mutations.md)) removes it and requires
  this test to go RED, otherwise the RED test is a tautology that only agrees with the code it was
  written against (§11.4.115(F)).

## Related scripts

- [`test_watch_startup_race_mutations`](test_watch_startup_race_mutations.md) — the paired proof.
- [`index_watch`](../index_watch.md) — the watcher.
- §11.4.232(C) — progress-proven liveness, which the watcher implements.

## Last verified date

2026-12-05 — the whole file's header bug description read at this revision. Not executed.
