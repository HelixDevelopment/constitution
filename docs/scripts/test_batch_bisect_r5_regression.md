# test_batch_bisect_r5_regression.sh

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

`test_batch_bisect_r5_regression.sh` is the T085 US2 Round 5 remediation regression for the **R4-I2 recurrence**
(2026-10-02). T085 Round 4's independent review found that Round 3's `run_gate_on_tree()` fix (process-group-only
reaping) was **still incomplete**: *"a grandchild that calls `setsid` escapes the process-group kill. In
`batch_bisect` it wrote its marker 2.5 s after the call had returned PASS, which contradicts the docstring's
claim that 'any detached grandchild' stays in the group."*

Fixed by routing `run_gate_on_tree()` through the **one shared primitive**, `fc_common.run_gate_reaped()`
(§11.4.227) — a Linux **cgroup v2 scope per invocation**, whose membership is **inherited by every `fork()` and
unchanged by `setsid()`/`exec()`** (unlike process-**group** membership), so `cgroup.kill` genuinely reaches a
`setsid()`-detached grandchild.

## Prerequisites

- POSIX `sh`, `python3`, `mktemp -d`.
- `gates/batch_bisect.py` and `lib/fc_common.py`.
- **Linux with cgroup v2 available and writable** for the scope to be created. Without it the mechanism under
  test cannot exist; `UNCONFIRMED:` whether the file SKIPs or FAILs in that topology.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_batch_bisect_r5_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | `FAIL == 0` — the `setsid()`-detached grandchild was reaped. |
| `1` | The grandchild survived. |

Only `0`/`1`.

## Internal behaviour

- **The fixture is a DETERMINISTIC (no-race) genuine-`setsid`-detachment case**, mirroring
  `test_fc_common_run_gate_reaped_r5_regression.sh`'s own technique: the grandchild calls `os.setsid()` itself —
  a real, **synchronous** syscall — so the detachment is complete before the assertion runs. A `sleep`-and-hope
  fixture would make the test flaky in exactly the way that lets a recurrence through.
- **The observable is a marker the grandchild writes after the call has returned**, which is how the original
  finding was measured ("wrote its marker 2.5 s after the call had returned PASS").
- **Why a cgroup and not a process group**: this is the load-bearing technical fact of the file. A process group
  is a property of the process it is set in, and `setsid()` explicitly creates a new session and group —
  membership is therefore *not* inherited across that call. A cgroup's membership **is** inherited across
  `fork()` and is unaffected by `setsid()`/`exec()`, which is the only reason `cgroup.kill` reaches a detached
  grandchild.
- **The shared-primitive routing matters for the fix's scope**: the same `run_gate_reaped()` serves every
  gate-running site, so the next recurrence has one place to fix rather than N.

## Edge cases

- **A host without cgroup v2 delegation** cannot run the mechanism; the file's behaviour there is
  `UNCONFIRMED:` from the header.
- **A grandchild that double-forks** after `setsid()` is still in the cgroup, so the scope catches it — the
  fixture's value is that it does not rely on the grandchild being a direct child.
- **A grandchild that escapes the cgroup** (e.g. by joining another one) is a further escape class this file
  does not attempt; the honest limit is that cgroup membership is inherited, not inescapable.
- **Not covered:** round 2's hardlink backup and `target_file` escape, and round 3's normal/timeout/OSError
  paths.

## Related scripts

- `test_batch_bisect_r3_regression.sh` — the process-group fix this file proves insufficient on its own.
- `test_fc_common_run_gate_reaped_r5_regression.sh` — the primitive's own regression, whose deterministic
  `setsid` technique this file mirrors.
- `scripts/fastcycle/lib/fc_common.py` (`run_gate_reaped`) — the shared cgroup-scope runner.
