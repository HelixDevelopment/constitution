# lib_test — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:47:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [The determinism contract](#the-determinism-contract)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/lib_test.sh` (266 lines).

## Overview

A tiny assertion library shared by the `codegraph_safe` test suite. Its purpose is stated precisely:
**uniform `RESULT` lines and exit status for every test file**, so `run_all.sh` can tabulate and hash
them deterministically (§11.4.50).

That is not a stylistic preference. A suite whose files print different shapes cannot be tabulated, so
the aggregate verdict becomes a human reading of mixed text — and a human reading is not a gate.

## Prerequisites

- `bash`; sourced by the test files.

## Usage

```sh
. "$(dirname "$0")/lib_test.sh"
ok  "U01 refusal on unknown subcommand"
bad "U02 …"
finish                       # prints RESULT lines + the aggregate, exits
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every assertion passed (`finish` exits with the aggregate) |
| `1` | at least one assertion failed |

## The determinism contract

`run_all.sh` **hashes** the tabulated RESULT lines across runs (§11.4.50: N identical results for a
PASS). That only works when:

- the line format is fixed (a fixed prefix, the case id, then the message);
- ordering is stable — no hash-map iteration, no timestamps in the line;
- no absolute paths, temp dir names or pids appear in a `RESULT` line, since those change per run and
  would make every run look different.

A test helper that prints `PASS (0.004s)` breaks the hash on the next run. This library exists so that
mistake is made once, in one file.

## Edge cases

- `finish` must be the last statement; a test file that exits before it reports an empty aggregate,
  which reads as "no failures".
- Assertions capture both status and output where the tool's product is output (§11.4.107(10)); an
  assertion on the exit status alone cannot see a wrong message.
- The library never calls `set -e`: a failing assertion must be *counted*, not abort the file, or one
  early failure hides every later one.
- Temp directories are created under `$TMPDIR` and removed by a `trap`, so a failed run leaves no
  fixture behind to be read as state by the next run.

## Related scripts

- [`test_unit_safe`](test_unit_safe.md) — the largest consumer.
- [`run_scope_tests`](run_scope_tests.md) — a second entry point with the same output discipline.
- §11.4.50 — the determinism rule the RESULT lines must satisfy.

## Last verified date

2026-12-05 — header purpose and the RESULT-line contract read at this revision. Not executed.
