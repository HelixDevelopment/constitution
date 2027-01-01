# test_run_all.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-24T13:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

`test_run_all.sh` is the self-test for `run_all.sh`, the runner that executes every `test_*.sh` in a directory.
It covers the empty-glob needle, pass propagation, fail propagation, the per-test timeout, shebang honouring,
and — added by CON-033 round 3/4 findings — the refusal of a nonsense `FASTCYCLE_TEST_TIMEOUT` value and the
guarantee that a test which **ignores TERM** still gets killed within its bound.

The reason a runner needs its own suite: a runner that silently passes when it ran nothing, or that lets a
hanging test stall the whole suite, converts every downstream green into noise. The empty-glob needle is the
sharpest example — an empty directory must make the runner FAIL with a `zero test` message, never exit 0.

## Prerequisites

- `bash` (the file has a `#!/bin/bash` shebang; run it with `bash`, a `sh` run without a tty is not supported), `awk`, `python3` (the SIGINT-reset prelude re-execs through it), `timeout` (coreutils), and the sibling `run_all.sh`.
- Fixture scripts are generated into `$tmp` with `printf`; no repository fixtures are needed.
- `FC_TEST_FAILFAST`, when set to any non-empty value, makes the suite stop at the first failure instead of
  running the remaining cases — used by mutation sweeps.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_run_all.sh
```

```bash
# mutation sweeps: first failure wins
FC_TEST_FAILFAST=1 bash scripts/fastcycle/tests/test_run_all.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All assertions held (`exit $fail` with `fail` 0). |
| `1` | Any assertion failed, or `run_all.sh` is missing. |
| `2` | `mktemp -d` failed. |

The suite **asserts** far more codes than it emits. `run_all.sh`'s own contract, as pinned here, is:

| `run_all.sh` status | Meaning |
| --- | --- |
| `0` | every member passed |
| `1` | at least one member failed (including a timed-out member) |
| `2` | an invalid `FASTCYCLE_TEST_TIMEOUT` (`0`, `abc`, `-1`, empty, `1x`, or 7+ characters) |
| `77` | no member failed but at least one skipped (the CON-262 rule) |
| `124` / `125` / `137` | child-status values the suite deliberately asserts as FAIL, not as PASS |

## Internal behaviour

- `chk NAME EXPECTED_NONZERO ACTUAL_RC` is the assertion primitive; `failx` sets `fail=1` and short-circuits
  under `FC_TEST_FAILFAST`.
- **Timeout legs:** a `sleep 30` member under `FASTCYCLE_TEST_TIMEOUT=1` must fail the suite, must print
  exactly `TIMEOUT test_h.sh`, and must do so well inside an outer `timeout 20`.
- **TERM-ignoring member:** `trap "" TERM; exec sleep 25` must still be killed, with the elapsed wall clock
  asserted `< 12s` — the kill-after path is the mechanism, and the elapsed bound is what proves it fired.
- **Bad timeout values:** each of `0`, `abc`, `-1`, `""`, `1x` must exit `2`, and the message must contain the
  specific text the case expects (`(>= 1)` for `0`, `at most 6 digits: '…'` otherwise).
- **Shebang honouring:** a `#!/usr/bin/env bash` member using `[[ … ]]` must run under bash even though the
  runner is invoked with `sh`.
- **R7b runner jobs shim:** `fixtures/triple_harness/jobs_shim_check.sh runall "$here"` must produce no output
  (a shim that leaks output is a failure).

## Edge cases

- Several legs use `timeout` with a hard outer bound, so a heavily loaded host can push the `elapsed < 12s`
  assertion close to its limit; the margin is about 4× the inner bound.
- The suite's own runtime depends on `sleep`-based fixtures, so it is one of the slower members of
  `run_all.sh` while also being a test *of* `run_all.sh` — it is invoked directly by path, never recursively.
- The `$tmp` fixtures are removed by `trap … EXIT`; a killed run leaves them behind, and a leftover
  `test_i.sh` will be picked up by any later runner pointed at that directory.

## Related scripts

- `run_all.sh` — the runner under test.
- `test_run_all_skip77_con262_red.sh` — the CON-262 exit-77 handling pinned in its own suite.
- `test_run_all_skip77_con262_mutations.sh` — the paired mutations for that handling.
