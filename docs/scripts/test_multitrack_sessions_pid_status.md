# test_multitrack_sessions_pid_status.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [How to run](#how-to-run)
- [What the legs assert](#what-the-legs-assert)
- [Exit codes and evidence](#exit-codes-and-evidence)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.115 / §11.4.133 / §11.4.50 / §11.4.289
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/test_multitrack_sessions_pid_status.sh`

## Overview

Two permanent regression guards for
[`multitrack_sessions.sh`](multitrack_sessions.md):

- **C2 — pid-reuse kill hazard.** `_spawn_pid=$$` recorded the *wrapper's* own pid
  (the synchronous `-p` worker had already exited by that line) as if it were a
  live, killable worker handle. A later `cmd_stop` `kill "$_pid"` could signal an
  arbitrary unrelated process once the kernel recycled that pid — a real §11.4.133
  host-safety hazard.
- **C3 — dishonest terminal status.** Spawn completion hardcoded
  `status="running"` regardless of outcome and never demoted it, so the live-count
  helper counted every already-finished spawn as permanently "live" — falsely
  refusing a re-spawn of the SAME track as "pool at cap" once all tracks had been
  spawned once (a self-inflicted permanent DoS on the spawn pool).

## Prerequisites

- POSIX `sh`, `git`, `date`, `mktemp`, `diff`, `sed`, `grep`, `wc`.
- The RB-05 mock `claude`. When none is reachable (a standalone constitution
  checkout) the suite exits `77` with `reason=rb05_mock_absent` instead of a false
  RED. Overrides: `MT_TEST_MOCK_CLAUDE`, `MT_TEST_PROJECT_ROOT`,
  `MT_TEST_CONST_ROOT`.
- The pinned pre-fix commit reachable for the RED leg.

## How to run

```text
sh test_multitrack_sessions_pid_status.sh              # RED then GREEN
RED_MODE=1 sh test_multitrack_sessions_pid_status.sh   # RED only
RED_MODE=0 sh test_multitrack_sessions_pid_status.sh   # GREEN only
```

Default `RED_MODE=both`.

## What the legs assert

- **C2-RED** — the pid persisted to the track snapshot equals the wrapper's own
  pid, a process already exited by assertion time. The assertion is on the wrong
  *semantic* (recorded-pid == wrapper-pid), so it is deterministic and race-free —
  it never has to race real kernel pid reuse to make its point.
- **C3-RED** — the live-count helper reports 1 live worker after ONE spawn that has
  already completed successfully (the false "still running" count).
- **C2-GREEN** — the persisted pid field is EMPTY after a synchronous completion;
  and `cmd_stop` against a legacy snapshot carrying a live non-worker pid declines
  to signal it (a fake `kill` shim on PATH proves it was never invoked).
- **C3-GREEN** — the live count is 0 after a completed spawn, and still 1 for a
  snapshot seeded with `status="running"` (a genuinely live entry is not hidden).

## Exit codes and evidence

`0` iff FAIL is 0; `77` on a missing mock (honest SKIP). Evidence under
`$EV/results.log` (override `MT_PIDSTAT_TEST_EVIDENCE_DIR`).

## Edge cases and failure modes

- **Evidence class is UNIT-CLASS** (§11.4.289): every spawn here runs through the
  mock `claude` and a host-safety stub, so this is gate/logic evidence about the
  engine's code paths, never live evidence that a real worker spawn works.
- **Never signals a real process** — the fake `kill` shim intercepts every kill.
- Empty-pid is the correct terminal state for a synchronous spawn; treating an
  empty pid as "not recorded yet" and re-populating it re-introduces C2.

## Related scripts

- [`multitrack_sessions.sh`](multitrack_sessions.md) — unit under test
  (`cmd_spawn`, `_mts_live_count`, `cmd_stop`).
- [`test_multitrack_sessions_argparse.sh`](test_multitrack_sessions_argparse.md)
  and
  [`test_multitrack_sessions_balance_autoselect.sh`](test_multitrack_sessions_balance_autoselect.md)
  — the sibling session guards.

## Last verified

2026-12-04 — C2/C3 descriptions, the mock-SKIP path and the exit codes re-read
from the working tree.
