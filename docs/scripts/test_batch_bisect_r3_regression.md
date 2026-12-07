# test_batch_bisect_r3_regression.sh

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

`test_batch_bisect_r3_regression.sh` is the T085 US2 Round 3 remediation regression for finding **R3-I1**
(IMPORTANT, 2026-10-02). It proves that `batch_bisect.py`'s `run_gate_on_tree()` no longer leaves a **detached
grandchild running after a NORMAL (non-timeout) return**.

The defect chain is the point of the file. Round 2's B-R2-3 process-group-kill fix landed **only** in
`io_trace_build_map.py`'s `retrace()`, and **only** on its timeout path. A gate script that backgrounds a
detached child (`( sleep 4; dangerous_cmd ) >/dev/null 2>&1 &`) and itself exits `0` **well within** the timeout
left that child running after the caller already considered the gate "done". The review named
`batch_bisect.run_gate_on_tree`'s own `subprocess.run(timeout=…)` as having the same gap — confirmed and fixed
by running the gate in its own process group and killing the **whole group on EVERY return path** (normal,
timeout and `OSError`), via the shared `fc_common.safe_killpg()` primitive.

## Prerequisites

- POSIX `sh`, `python3`, `mktemp -d`.
- `gates/batch_bisect.py` and `lib/fc_common.py`.
- A POSIX process-group-capable OS (`killpg`).

## Usage examples

```bash
sh scripts/fastcycle/tests/test_batch_bisect_r3_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | `FAIL == 0` — no grandchild outlived its gate. |
| `1` | At least one survivor. |

Only `0`/`1`.

## Internal behaviour

- **`run_gate_on_tree()` is driven directly**, not through the whole tool — the same convention
  `test_batch_bisect_r2_regression.sh`'s Section G already uses. That makes the failure mode attributable to the
  gate-running function alone, rather than to some earlier stage.
- **The three return paths are all asserted**, because the pre-fix code only covered the timeout path. A test
  that exercised only the timeout would report the tool fixed while the normal path still leaked.
- **The oracle is a marker written by the grandchild after the call returned** — a survivor is observable by
  the marker appearing, not by a pid guess. That is a deterministic observable rather than a race-window
  heuristic.
- **The fix routes through one shared primitive** (`fc_common.safe_killpg()`) rather than per-site code, which
  is §11.4.227's extend-don't-duplicate applied to process reaping. It also means the *next* finding in this
  family (round 5's `setsid` escape) had one place to fix instead of two.

## Edge cases

- **`OSError` on the process-group kill itself** is a real return path and is covered; a fix that only handles
  the success path would leave a grandchild behind exactly when the kill failed.
- **A gate that exits quickly with a backgrounded child** is the normal-path case, and the one the pre-fix code
  missed entirely.
- **A grandchild that calls `setsid()`** escapes the process group and is **not** caught here — that is round 5's
  finding, guarded by `test_batch_bisect_r5_regression.sh`. Stating the limit explicitly is what keeps this file
  from over-claiming.
- **Not covered:** the cgroup-scope mechanism that replaces process-group killing for the `setsid` case.

## Related scripts

- `test_batch_bisect_r5_regression.sh` — the recurrence: a `setsid()`-detached grandchild survives the
  process-group kill, fixed by `fc_common.run_gate_reaped()` with a cgroup v2 scope.
- `test_batch_bisect_r2_regression.sh` — the round-2 fixes, including the other half of the R3-B3 backup bug.
- `scripts/fastcycle/lib/fc_common.py` (`safe_killpg`, `run_gate_reaped`) — the shared reaping primitives.
