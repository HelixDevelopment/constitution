# test_fc_safepath_v4r12.sh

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

T048 V4 round 12 — the §11.4.276(E) **STRUCTURAL** round for the `V4R11-1` class at the PARENT level. Round 11
produced a NO-GO with `V4R12-1` (MINOR source-defect), `V4R12-2` (MINOR test-instrumentation), `V4R12-3`
(process-doc) and a NIT. The structural answer was: **ONE trusted-parent rule** — `fc_supervisor.py`
`_trusted_ok` / `_walk` — used by the supervisor *and*, through `fc_supervisor.py safepath` (`_fc_safe`), by
`baseline_replay.sh`.

This file carries only the rows that need the **shell half** or a real replay. The module-level rows live in
`test_fc_supervisor_unit.sh` as `[R12*]`; the two are one mechanism split across two files, not duplicates.

The reviewer's own repro is reproduced end to end as a RED row:

> `--worktree-root` whose replay-logs directory another (real, subordinate) uid owns `0777`; during the first
> gate run that uid renames the run-log directory away and plants a symlink to a victim directory.
> **Round 11 (`ac99eba`):** the second run's log is written **through** the symlink (`victim/cold_2.log`).
> **Round 12:** the replay refuses (`BLIND 4`) before creating anything there; the victim stays empty.

## Prerequisites

- `bash`, `python3`, `git`, `mktemp`.
- A **subordinate uid** for the foreign-owner rows (`unshare --map-users=auto` + `setpriv`). Without it those
  rows print `SKIP` and are **not counted** — see the honesty note under Edge cases.
- `FC_BR_UNDER_TEST` / `FC_SUP_UNDER_TEST` / `FC_CENSUS_UNDER_TEST` to point at a replica.
- `R12_ONLY` to select row groups (`LINT`, `PARITY`, `CLI`, `SH`).

## Usage examples

```bash
bash scripts/fastcycle/tests/test_fc_safepath_v4r12.sh

# only the shell/replay rows
R12_ONLY="SH" bash scripts/fastcycle/tests/test_fc_safepath_v4r12.sh

# against a mutation replica
FC_BR_UNDER_TEST=/tmp/rep/baseline_replay.sh \
FC_SUP_UNDER_TEST=/tmp/rep/fc_supervisor.py \
  R12_ONLY="PARITY CLI" bash scripts/fastcycle/tests/test_fc_safepath_v4r12.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every counted row held; `SUMMARY pass=N fail=0 skip=M` printed. |
| `1` | At least one row failed, or `baseline_replay.sh` / `fc_supervisor.py` could not be found. |

The suite itself emits **only `0`/`1`** (a harness, not a C-001 result tool). `4` appears throughout the file
as the **observed** exit code of `baseline_replay.sh`, asserted as data — a BLIND from the replay is the
PASS condition of several rows. Because `4` here means "the row held", grepping this suite's transcript for
`rc=4` and reading it as failure inverts the polarity.

## Internal behaviour

- `[R12LINT]` runs `tests/check_safepath_census.py` over **both** files: every path operation must be routed
  through a helper, proved-private, or a closed, checked exemption — closure by construction. Its own needles
  (`[R12LINT-ctl-*]`) add a raw `os.unlink(path)`, a plain redirect into a path under an unproved variable, an
  unknown tag, and a param tag on an unlisted variable; each must FAIL the lint.
- `[R12PARITY-*]` compares the extracted SHELL helper (`_fc_safe check`) against the module (`_walk`) on a table
  written from the rule, not from either implementation: ours `0755` / sticky / root's `TMPDIR` chain / a link
  of ours → trusted; ours `0777` / another uid's `0755` / `1777` / a dir below one / another uid's link / a
  missing path → refused. Divergence between the two halves is the failure.
- `[R12CLI-*]` drives `_fc_safe write` (the interrupted path) and `_fc_safe rmtree` against a planted symlink at
  the name, a `0777` directory, and a parent another uid controls; each must be refused with the target
  untouched, with a control row proving the write also *succeeds* when trusted.
- `[R12SH-*]` are real `baseline_replay.sh` runs: a foreign-owned `--worktree-root`, a foreign-owned `TMPDIR`,
  and an ours-but-`1777` `--worktree-root` (a trusted *parent* is not a *namespace* we own alone) each yield
  BLIND `4`, and `[R12SH-workerinit]` hands a worker a `0777` temp directory of ours, which must be refused
  before any work.
- `[R12SH-needle]` is the control: the same replay under trusted directories runs and writes its report
  (exit 0). Without it, "everything is refused" would also be green.

## Edge cases

- **SKIP rows are not failures and are not counted.** On a host with no subordinate uid, the foreign-owner
  rows — including the reviewer's planted-symlink repro — do not run at all, and the suite still prints
  `fail=0`. That is an honest limitation of the suite: a green here on such a host does **not** prove the
  symlink-planting row holds.
- `[R12SH-workerinit]` depends on `FC_BR_SUPERVISOR_PID=$$`, so the worker must be a **direct child of this
  shell**; running the row from a detached subshell changes the observed parent pid and the row's meaning.
- The `1777` sticky case is intentionally verdict-split — trusted as a parent, refused as a namespace. A change
  that collapses the two into one verdict fails `[R12PARITY-*]` *and* `[R12SH-wtroot-sticky]`.
- One helper inside the suite does `[ -e "$R12_STATE/swapped" ] && exit 0`; that is a **subprocess** early
  exit, not a suite verdict, and it will not make the suite green.

## Related scripts

- `scripts/fastcycle/tests/test_fc_supervisor_unit.sh` — the `[R12*]` module-level half of the same rule.
- `scripts/fastcycle/tests/check_safepath_census.py` — the census run by `[R12LINT]`.
- `scripts/fastcycle/cycle/baseline_replay.sh`, `scripts/fastcycle/cycle/fc_supervisor.py` — the files under test.
- `scripts/fastcycle/tests/test_fc_safepath_v4r13.sh` — the next round; closes `V4R13-1` (umask-002 group).
- `scripts/fastcycle/tests/test_fc_safepath_v4r14.sh` — closes the POSIX-ACL grant class (`V4R14-1`).
- `scripts/fastcycle/tests/test_fc_safepath_v4r15.sh` — closes the lock-directory home class (`V4R15-1`).
