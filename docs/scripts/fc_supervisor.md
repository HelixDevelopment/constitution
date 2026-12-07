# fc_supervisor.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T06:38:00Z |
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

`fc_supervisor.py` is a **process supervisor for `baseline_replay.sh`**. It is a structural replacement, not
an addition: three rounds of that script each added one more stop mechanism (traps, TERM forwarding, a
session per gate, a per-run token, a `/proc` environ scan, poll-then-KILL, an `flock` on fd 9) and each
mechanism brought its own gap — a `SIGKILL`ed main left the run loop going, the lock fd leaked into hook
processes, pids could be reused between scan and kill, the environ scan could block in a signal handler.

The round-3 convergence finding (§11.4.276(E)) was that the script had a *heuristic tower* (§11.4.250) over
one primitive defect: nobody owned the children. This module replaces all of it with one rule — **every
process the tool starts is a descendant of a supervisor that owns it by construction, and is stopped by
walking that supervisor's own process tree.** No signal forwarding choreography, no pid scanning.

Forensic record: `docs/qa/t048_restart_round3_20261008/V4_baseline.md`, V4R3-1..V4R3-14.

## Prerequisites

- `python3` on Linux (it uses `PR_SET_CHILD_SUBREAPER`, which is Linux-specific).
- Invoked via `baseline_replay.sh`, which `exec`s into it — so the caller's pid, process group and session
  **become** the supervisor's.

## Usage examples

```bash
# normal use is through the replay script, not directly
bash scripts/fastcycle/verify/baseline_replay.sh --config fastcycle.yaml ...

# internal: the work process the supervisor forks
python3 scripts/fastcycle/cycle/fc_supervisor.py ...   # via _fc_run_child
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | The replay completed and the work process exited `0`. |
| `4` | `BLIND` — the supervisor could not start (a lock, a temp directory, a precondition), so nothing ran. |
| `125` | A child terminated abnormally in a way with no `128+N` form (for example an unknown wait status). |
| `128 + N` | The stop signal `N` reached the work and the work died of it — `130` for INT, `143` for TERM. |
| child's own code | Otherwise the supervisor exits with the work process's status. |

**`128 + N` is not an error class by itself.** It means "the replay was stopped", and `baseline_replay.sh`
reports it as *stopped — no report*, distinct from a failing gate. A pipeline that treats every non-zero exit
as "the gates failed" will misreport a deliberate stop as a defect.

## Internal behaviour

Three supervisor roles live in one module:

- **`M` (`main`)** — the pid the caller started. It sets `PR_SET_CHILD_SUBREAPER`, takes the replay locks
  (`O_CLOEXEC`, an `flock` on the open file description, never inherited across `exec`), creates the private
  temp directory, forks `K`, then only waits.
- **`K`** — the keeper. It handles **exactly the stop signals `M` handles**, which is why a forwarded signal
  can never be one `K` ignores (round 6, F1). A stop signal received by `M` is forwarded to `K` **once**, the
  same signal; later ones are ignored so a second signal can never cut a teardown short. `M` exits with
  `K`'s code once `K` has finished.
- **Ownership** (round 7, N1) — `M` is the parent of what the caller started, and the supervisor stops
  children by **walking its own process tree**, so a reused pid is not a hazard: nothing is stopped by an
  integer captured earlier.
- **Locks are per-open-file-description and `O_CLOEXEC`**, which is what stops the fd leaking into a hook
  process (round 3's V4R3-5). A leaked lock fd outlives its owner and blocks the next run.

## Edge cases

- **The main process is `SIGKILL`ed** — untrappable, so `M` cannot forward anything; the subreaper role and
  the tree walk are what keep the run loop from continuing orphaned.
- **Two stop signals** — the second is ignored by design; a "kill it harder" retry does not shorten teardown.
- **A child that ignores TERM** still dies on group `SIGKILL` after the grace, and the exit is `128+15`
  reflecting the signal that reached it.
- **Non-Linux hosts** cannot use `PR_SET_CHILD_SUBREAPER`; this supervisor is Linux-only by construction.

## Related scripts

- `scripts/fastcycle/verify/baseline_replay.sh` — the entry point that `exec`s into this module.
- `scripts/fastcycle/lib/triple_harness.sh` — the golden-good / golden-bad / negative-control runner the
  replay's gates use.
- `orchestration/heartbeat.sh` — liveness by advancing offset; the complementary question to "is it still
  running".
