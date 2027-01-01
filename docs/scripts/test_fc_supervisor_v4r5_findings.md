# test_fc_supervisor_v4r5_findings.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2027-01-01T12:45:00Z |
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

Permanent regression guard for the independent line-by-line review of committed `b61583e` (T048 V4, round 5:
`cycle/fc_supervisor.py` + `cycle/baseline_replay.sh`). **Every case was written RED-first against `b61583e` and
watched to fail for the reason it names** — this file is the transcript of a review, turned into executable
guards.

Two of the findings are worth knowing by name because they are the shapes the file exists to prevent:

- **`F1RUN`** — a caller with `SIGCHLD` **ignored** (inherited through `exec`) turned
  `fc_supervisor.py run -- true` into a **100 % CPU spin** until `--timeout`; `b61583e` exited `124` / `timed_out`
  after burning the full timeout on a child that had already finished.
- **`F3`** — `/proc/<pid>/task/<tid>/children` is treated as a **control needle at start-up**: a supervisor that
  cannot see a child it just started is BLIND, not merely blind-to-that-child. Proven with a mutant copy whose
  children path is renamed.

## Prerequisites

- `bash`, `python3`, `git`.
- `FC_SUP_UNDER_TEST` / `FC_BR_UNDER_TEST` to point at a replica or a mutant.
- A real controlling-terminal-less environment is *not* required: `TTIN`/`TTOU` ignored is injected.
- Runtime is long (the file is ~2 800 lines and drives real process trees); run it in the background (§11.4.89).
- The file carries an explicit `# fastcycle-timeout-s: 600` header (first 10 lines, justification inline): measured 194 s
  alone at load ~20, so the `run_all.sh` 240 s default times out at retest load 25-35; 600 s is ~3x, operator-tunable.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_fc_supervisor_v4r5_findings.sh

# against the reviewer's replica
FC_SUP_UNDER_TEST=/tmp/rep/fc_supervisor.py \
FC_BR_UNDER_TEST=/tmp/rep/baseline_replay.sh \
  bash scripts/fastcycle/tests/test_fc_supervisor_v4r5_findings.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every case held; `SUMMARY pass=N fail=0`. |
| `1` | A case failed, or a file under test is missing. |

Only `0`/`1` — a harness, not a C-001 result tool. Note the **absent `skip` counter**: unlike the other
supervisor suites, this one prints `SUMMARY pass=%d fail=%d` only, so a host-fact skip is invisible in the
summary line.

The tool-under-test codes this suite *asserts as data* are worth stating because they are unusual and easy to
misread as failures:

| Observed code | Where it is the PASS polarity |
| --- | --- |
| `124` | `TMO137` — a run that was `TERM`ed rather than `KILL`ed |
| `125` | `F1LOST` — child status reaped elsewhere, explicit `status_lost` marker |
| `137` | `R7N2` — keeper `SIGKILL`ed; `TMO137` after a `KILL` |
| `143` | deadline kill after `TERM` |
| `4` | `F1LOSTMAIN`, `F3`, `R7TABLE` — BLIND |

## Internal behaviour

- **`F2LEDGER`** leaves a worktree stuck at `locked: initializing` (git `SIGKILL`ed during `git worktree add`)
  and requires the supervisor's ledger processing to really remove it (unlock + `remove -f -f` + prune), then
  **verifies with `git worktree list --porcelain` before "removed" is claimed**. `F2HONEST` is the paired row:
  when removal cannot be verified the supervisor must say so (`exit 1`, `could NOT`), never claim removal.
  `F2WORKER` moves the same obligation into the worker's own `_fc_wt_cleanup`.
- **`F3`** runs a mutant whose `/proc/<pid>/task/<tid>/children` path is renamed — so the supervisor genuinely
  cannot see a child it just spawned — and requires main `exit 4` (BLIND) and the run role `exit 125` with the
  `probe_failed` marker.
- **`F5`** measures `duration_ms` to the **gate command's own exit**, with the time spent stopping the processes
  it left behind recorded **separately** as `leftover_stop_ms` / `leftover_processes`, and the row flagged.
- **`F9LEDGER` / `F9WT` / `F9LOGS`** kill the worker in the exact window between `mktemp -d` and the ledger
  entry, and require no orphaned directory to survive.
- **`F10`** is a **static oracle**: every possibly-empty array expansion must use the `bash < 4.4`-safe form.
  There is no `bash < 4.4` on the reference host, so this is checked by reading the source, not by running it.
- **`CENSUS`** is the §11.4.276(C) class sweep of inherited process state — `SIGCHLD` ignored, `SIGPIPE`
  ignored, `TTIN`/`TTOU` ignored, `HUP` ignored (`nohup`, kept), `TERM` blocked in the signal mask, an inherited
  pipe fd, an owner-masking umask, a stale `FC_BR_SUPERVISED`. **Each case is control-needled**: the inherited
  condition is proven to be in effect before its consequence is asserted (round 6's `F7` finding is exactly the
  failure of doing this — a blocked-`TERM` row that named the wrong cause).
- Round 6/7 groups (`F1TERMIGN`, `F1LATE`, `F8LATE`, `UMASKS`, `STOPCONT`, `TMO137`, `CLEANUP`, `R7N1F`,
  `R7N1L`, `R7N2`, `R7TABLE`, `R7N3*`, `R7EMPTYMK`) close classes the reviewers widened by hand. `F1TERMIGN`
  is the sharpest: a caller ignoring `TERM` *and* `SIGINT` to main must receive the signal main **actually
  received** — round 5 forwarded a fixed `TERM` the keeper ignores, costing 36 s.
- **`CLEANUP`** (`F6`): the file's own `EXIT` trap signals only `argv[0]`-marked processes, never a foreign
  observer that merely names a `$WORK` path. That is a §11.4.201(7)(a) carrier guard — a process *mentioning*
  a path is not the process under test.

## Edge cases

- `F10` proves a **source property**, not a behaviour: a macro or a new expansion form that is `bash < 4.4`-safe
  but not on the static oracle's list would be reported as a violation (and conversely). Treat a `F10` failure
  as "check the line", not "the tool is broken".
- `F1RUN`'s spin detection is CPU-time-based; on a heavily loaded host the threshold that distinguishes "spun"
  from "worked hard" is the part most likely to be flaky. The row prints the measured CPU time on failure for
  exactly this reason.
- The suite prints **no `skip` count**, so a row that silently declined to run is indistinguishable from a row
  that passed.
- `F3`'s mutant depends on `/proc/<pid>/task/<tid>/children` existing in the first place; on a kernel without it
  the mutation is not observable and the row's meaning changes.

## Related scripts

- `scripts/fastcycle/tests/test_fc_supervisor_unit.sh` — the unit-level companion; drives `stop_tree()` directly.
- `scripts/fastcycle/tests/test_fc_supervisor_v4r8_stream_matrix.sh` — the caller-stream class matrix.
- `scripts/fastcycle/tests/test_fc_supervisor_v4r9_shutdown_windows.sh` — the shutdown-window enumeration.
- `scripts/fastcycle/cycle/fc_supervisor.py` — the module under test.
- `scripts/fastcycle/cycle/baseline_replay.sh` — the replay whose worker cleanup `F2WORKER` exercises.
- `scripts/fastcycle/tests/test_fastcycle_r6_mutations.sh` — the paired-mutation runner that consumes this suite.
