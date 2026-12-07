# test_tripwire — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T12:23:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Why `pid <= 1` is a test case, and not a nicety](#why-pid-1-is-a-test-case-and-not-a-nicety)
- [(b) the carrier case](#b-the-carrier-case)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/test_tripwire.sh` (147 lines).
Tests under test: [`disk_tripwire`](../disk_tripwire.md) (§11.4.263 / §11.4.174 / §12).

## Overview

Proves the disk tripwire:

- **(a)** refuses invalid pids and `pid <= 1`,
- **(b)** never signals a process that is not a real codegraph indexer (carrier protection),
- and (per the same discipline) acts only on a process it has positively identified.

## Prerequisites

- `bash`, `/proc`, the tripwire as a sibling.

## Usage

```sh
bash scripts/codegraph/tests/test_tripwire.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every case matched |
| `1` | at least one disagreed |

## Why `pid <= 1` is a test case, and not a nicety

The sibling signal-safety anchor (§11.4.263) exists because of a measured incident: a test that used a
mock's implicit `pid` value of `1` ran `os.killpg(1, SIGKILL)`, which on Linux is `kill(-1, SIGKILL)` —
every process the user owns. The tripwire sends signals, so it must refuse `pid <= 1` and any
unparseable pid **before** signalling, and that refusal is asserted here.

## (b) the carrier case

A tripwire that matches a process by a substring (`pgrep -f codegraph`) finds the operator's `grep`, an
editor with the path open, a monitor, and the tripwire's own command line. Signalling any of those is
worse than not signalling the indexer. The case therefore includes processes that merely **mention**
codegraph and requires them untouched — the §11.4.196(D)/§11.4.201(7)(a) discipline.

## Edge cases

- The tripwire must resolve the real command line from `/proc/<pid>/cmdline`, not a name match, and must
  re-read it immediately before signalling.
- A vanished pid between check and signal is not an error: the process is simply gone.
- Tests use short-lived child processes so no real indexer is ever a target.
- The victim set is asserted **after** the run: a tripwire that "would have" signalled the wrong pid but
  did not get the chance is not proven safe.

## Related scripts

- [`disk_tripwire`](../disk_tripwire.md) — the tripwire.
- [`codegraph_safe`](../codegraph_safe.md) — the writer that arms it.
- §11.4.263 — the `killpg`/`pid <= 1` rule this suite shares.

## Last verified date

2026-12-05 — the whole file's header purpose read at this revision. Not executed.
