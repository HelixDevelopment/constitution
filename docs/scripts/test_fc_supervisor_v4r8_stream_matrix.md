# test_fc_supervisor_v4r8_stream_matrix.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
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

T048 V4 round 8, `V4R8-1` — **CLASS 2: "the state of the caller's streams never changes the exit code"** — as a
§11.4.276(C) class-exhaustive **matrix** rather than a row per bug found.

Round 7 closed CLASS 2 for **one** stream state (stderr a broken pipe at main's final flush). The round-7 review
then found three more members: `V4R8-1a` stdout/stderr **closed** (`>&-`: Python's `sys.stdout` is `None`,
`_flush` raised `AttributeError` → rc 1 with a traceback and a leaked temp dir); `V4R8-1b` a dead stdout reader
under `--determinism-check` (the worker died of `SIGPIPE` echoing the verdict *before* the mandatory report: rc
141, no report); `V4R8-1c` a dead stderr reader on a harness error (rc 141 instead of 4). Instead of three more
rows, this file **enumerates the class** and checks every cell against **one exit table** — which is the point:
the next member of the class should be a missing cell, not a missing test.

Runtime is **~10 minutes** for the full matrix; run it in the background (§11.4.89).

## Prerequisites

- `bash`, `python3`, `git`, `env` (see the fd caveat below).
- `FC_SUP_UNDER_TEST` / `FC_BR_UNDER_TEST` for replicas or mutants.
- `R8_ONLY` (case tags), `R8_STREAMS` and `R8_SCENARIOS` to restrict the matrix.
- No `pkill` / `pgrep -f` anywhere: signals go only through pidfds to validated pids `> 1` that this test
  started (§11.4.263).

## Usage examples

```bash
# full matrix, in the background
bash scripts/fastcycle/tests/test_fc_supervisor_v4r8_stream_matrix.sh &

# one stream state across every scenario
R8_STREAMS="closed-out" bash scripts/fastcycle/tests/test_fc_supervisor_v4r8_stream_matrix.sh

# one scenario across every stream state
R8_SCENARIOS="herr" bash scripts/fastcycle/tests/test_fc_supervisor_v4r8_stream_matrix.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every selected cell held; `SUMMARY pass=N fail=0 skip=M`. |
| `1` | A cell failed, or a file under test is missing. |

Only `0`/`1` — a harness, not a C-001 result tool. The interesting content is the **table the cells assert**,
which is the tool-under-test's contract, not the suite's:

| Scenario | Expected code | Report |
| --- | --- | --- |
| replay ok | `0` | yes |
| `--determinism-check` | `0` | yes |
| harness error | `4` | yes |
| usage error | `2` | no |
| stop `N` to main | `128+N` | no |
| `KILL` main | caller's process dies of `SIGKILL` (`-9`); the keeper still cleans up | no |
| `KILL` keeper | `137` | — |
| `KILL` worker | `137` | — |
| `KILL` run supervisor | `4` | — |
| `TERM` keeper | `143` | — |
| `TERM` worker | `143` | — |
| `TERM` run supervisor | `0` | yes — **that run is UNMEASURED and the replay goes on** |

Every cell additionally requires: **no `Traceback`** on an open stderr, nothing left running, the temp dir gone,
and every replay worktree removed.

## Internal behaviour

The class is the product of four axes:

1. **Role** — `main` (python), `keeper` (python), `worker` (bash), `run supervisor` (python). `main`, `keeper`
   and `worker` share the caller's streams by inheritance; a **run supervisor's streams are always the run's log
   file inside the tool**, so that axis is *unreachable from the caller* — `[R8RUNLOG]` proves that statically,
   and `[R8RUN]` tests the run role by invoking it directly.
2. **Caller's stdout/stderr state** — open (a read pipe), a pipe nobody reads with the caller's `SIGPIPE` at
   default, the same with `SIGPIPE` ignored, and closed. Round 9 added the members the class statement had
   omitted: **stalled** (reader alive but not reading, pipe pre-filled so every write blocks), **full**
   (`/dev/full`), **dead-out + closed-err** (mixed), `stdin` closed / open in the wrong direction, and `stdout` /
   `stderr` open in the wrong direction **by the caller** (`1<file`, `2<file`). The needle now checks main's
   `fd 0` too.
3. **Scenario** — replay ok, `--determinism-check`, harness error, usage error, stop `INT`/`TERM`/`HUP`/`QUIT` to
   main, `SIGKILL` of main / keeper / worker / run supervisor, `TERM` to keeper / worker / run supervisor. Round 9
   added `replay-sample`, `selfcheck`, `freeze`, and `stop-after-report` (`TERM` to main the moment the report
   appears).
4. **Round 10 (`V4R10-6`)** — every supervised cell records, from inside a replica, the `fd 0/1/2` of main,
   keeper and worker **at their start** and requires the expected direction for every role (`FDPROBE`). Usage and
   freeze record nothing.

The first **full** run of the matrix found one more class member, which is the best argument for the design: with
the caller's stderr **closed**, `bash` opens the script itself on `fd 2` and leaves it there (read-only,
inheritable), so main, keeper and worker ran with `"stderr" = baseline_replay.sh`. `fc_supervisor.py`'s
`_repair_std_fds` now also replaces a standard fd opened in the wrong direction. `[R8FDS]` is that row: main
started with fds 0/1/2 **closed** must give its worker `/dev/null` on all three, never a data file that a later
write to "stderr" would corrupt.

`[R8SIGPIPE]` is a **census** row: main, keeper and worker run with `SIGPIPE` **ignored** (a dead reader is an
`EPIPE` error, never death), while the gate still starts with `SIGPIPE` at its default — with a control needle
that the gate is actually found, so "no gate ran" cannot pass as "the gate had `SIGPIPE` at default".

## Edge cases

- **`STALL_SKIP`** is a declared scope exclusion: the stalling-reader cells cannot be built on every host, and the
  suite says so rather than pretending. A green here does not prove the stalled state.
- `[R8SKIP]` reports the two host facts that shrink the matrix: `SIGHUP` **ignored at entry** (`nohup`) skips the
  HUP cells with a closed reason, and an **`env` wrapper that re-opens closed fds** on this host means the
  `closed-*` cells are *skipped honestly* rather than run with genuinely closed fds. On such a host the closed-fd
  half of the class is untested while the summary still reads `fail=0`.
- The ~10-minute runtime means a half-run timer or a CI job timeout will look like a failure of a late cell; the
  suite prints each cell as it goes, so the last printed cell tells you where it stopped.
- The `TERM` run supervisor cell expects `0` **and** an UNMEASURED run — an implementation that turns that into a
  failure would be "more correct-looking" and is explicitly the wrong answer here.

## Related scripts

- `scripts/fastcycle/tests/test_fc_supervisor_unit.sh` — drives `stop_tree()` directly; the narrow races this
  matrix cannot force.
- `scripts/fastcycle/tests/test_fc_supervisor_v4r5_findings.sh` — the round-5 review guards, including
  `R7TABLE`, the ancestor of this file's single exit table.
- `scripts/fastcycle/tests/test_fc_supervisor_v4r9_shutdown_windows.sh` — the shutdown-window enumeration, which
  reuses this file's exit table via `fc_supervisor.decide_code`.
- `scripts/fastcycle/cycle/fc_supervisor.py` — `main_exit_code`, `_repair_std_fds`, `decide_code`.
- `scripts/fastcycle/cycle/baseline_replay.sh` — the `EXIT CODES` table the cells are checked against.
