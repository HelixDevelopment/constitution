# test_fc_supervisor_unit.sh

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

Unit tests for `cycle/fc_supervisor.py`'s **tree stop** (T048 restart round 3, STRUCTURAL round;
`docs/qa/t048_restart_round3_20261008/V4_baseline.md`), plus the defence-in-depth guards added in rounds 4 and 8–12.

It exists beside the r2 stop matrix because one race is too narrow to hit on demand. Found by the matrix —
**1 row of 193**, `KILL-supervisor-nested`, 2026-10-08: when the keeper is `SIGKILL`ed, the `PDEATHSIG` chain
(worker → run supervisor → gate) unwinds *while* the main supervisor walks its tree. `walk()` reads a node's
children list then stats each child; a child that is already a zombie is skipped, and its own children —
reparented to the subreaper *after* the subreaper's list was read — are in neither list. The walk came back
**empty**, `stop_tree()` returned, the main supervisor exited, and the gate's nested `timeout` (re-parented
next) went to init and outlived the tool.

The rule under test: **an empty walk ends the stop only if it saw NO zombie.** A zombie means a cascade may
still be moving processes up, so the tree is walked again.

## Prerequisites

- `bash`, `python3`, `git`.
- `FC_SUP_UNDER_TEST` to point at the module (default: the real file; the paired-mutation runner points it at a
  mutant).
- A host that actually has `/proc/<pid>/task/<tid>/children` — several rows assert the module's refusal to run
  without it, so removing the file changes the meaning of those rows.
- `pytest`-free: the suite is a bash wrapper around a `python3 -` heredoc.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_fc_supervisor_unit.sh

# against a mutant module
FC_SUP_UNDER_TEST=/tmp/mut/fc_supervisor.py bash scripts/fastcycle/tests/test_fc_supervisor_unit.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every case held; `SUMMARY pass=N fail=0 skip=M`. |
| `1` | A case failed, or `fc_supervisor.py` under test was not found. |

The suite emits **only `0`/`1`**; it is a harness, not a C-001 result tool. The heredoc prints `SUMMARY` and
`sys.exit(0 if N["bad"] == 0 else 1)`, and because that heredoc is the **last command** its status is the
suite's status — there is no explicit `exit $?`.

One row is a **self-check of the exit table**: `[CARRY-F6-exit]` feeds undocumented codes `77`, `5`, `128`,
`-1`, `'x'` and `None` in and requires `4` for each, while documented `3`, `0` and `130` must pass through
unchanged. That row is the reason `4` appears in the transcript as an expected value rather than a failure.

## Internal behaviour

- The cases drive the **real `stop_tree()`**. Only the `/proc` view (`_children`, `_stat_fields`, `reap`) is
  replaced by a scripted sequence — the one thing a real kernel cannot be made to time deterministically —
  while the process to be stopped is a **real child process** and the signal is a **real pidfd** signal
  (§11.4.27: fakes only in unit tests).
- The `S*` guard group covers `open_verified`: S1 pid reuse, S1b unreadable `/proc` stat, S2 `pid <= 1`, S3
  self, S1-tree the same reuse seen through `stop_tree`, G1 the expected parent for a grandchild. In these
  cases the signal primitive is a **spy that records and never signals**, so no case can deliver a signal to
  pid 1 or to the test process itself (§11.4.263). `G1` alone signals two real `sleep` children of the test.
- `process_ledger`'s rmtree guard is pinned by S5 (non-replay dir), S5b (relative path), S5c (positive control),
  S5d (`replay.*` ancestor), S5e (`replayer` prefix — a prefix match that must **not** pass), S5f/S5g (trailing
  slash).
- Round 8 adds `[P1]`/`[P2]` (main's ownership walk prunes the caller's pre-existing subtrees, `V4R8-6`) and
  `[R1]`/`[R1b..f]` (`report_prepare`/`report_verified` — "was the report written" decided from **durable state**,
  driven with the real `fc_common.py` beside the module).
- Round 11's `[R11*]` plants a FIFO, a symlink, a socket, a directory, a device and a foreign-uid file at the
  paths the module opens: none may block or mislead an open (`V4R11-1`, class-wide). `[R11LOCK-*]` generalises
  it to lock files — a planted one must give BLIND `4`, refused **and said**, never a hang.
- `[R12*]` are the module-level half of the round-12 trusted-parent rule; the shell half and the end-to-end
  replays live in `test_fc_safepath_v4r12.sh`. The two files are one mechanism split by what needs a shell.

## Edge cases

- The `/proc` substitution is the honesty boundary: the suite proves the *algorithm* given a realistic
  `/proc` sequence, not that a given kernel produces that sequence. A kernel whose reparenting order differs
  could pass this suite and still lose a process.
- `[CARRY-F6-exit]` asserts the exit-table mapping but not the mapping's *reasons*; a table that maps the right
  set of codes for the wrong causes passes it.
- Rounds 9–12 groups are documented by block comments above their own definitions rather than in the file
  header — read those before assuming the header is exhaustive.
- `SKIP` rows are counted in the summary but never fail the run, so `fail=0` is not proof every case executed.

## Related scripts

- `scripts/fastcycle/tests/test_fc_supervisor_v4r5_findings.sh` — the sibling permanent guard for the round-5
  review findings.
- `scripts/fastcycle/tests/test_fc_supervisor_v4r8_stream_matrix.sh` — the caller-stream class matrix.
- `scripts/fastcycle/tests/test_fc_supervisor_v4r9_shutdown_windows.sh` — the shutdown-window enumeration.
- `scripts/fastcycle/tests/test_fc_safepath_v4r12.sh` — the shell/end-to-end half of the `[R12*]` rule.
- `scripts/fastcycle/cycle/fc_supervisor.py` — the module under test.
- `scripts/fastcycle/lib/fc_common.py` — `report_prepare` / `report_verified`, used by the `[R1*]` rows.
