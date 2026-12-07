# test_io_trace_build_map_setsid_r5_regression.sh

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

T085 US2 Round 5 remediation regression (**R4-I2 recurrence**, 2026-10-02) for
`lib/io_trace_build_map.py`'s `retrace()` — the `io_trace_build_map.py` half of the setsid-escape gap. Its
sibling is `test_batch_bisect_r5_regression.sh`, which covers `batch_bisect.py`.

The gap is the one that made the earlier process-group fix insufficient: Round 4's review found the
setsid escape present at **both** sites that Round 3 had already declared "fixed". `retrace()` now delegates
its whole launch / timeout / reap lifecycle to `fc_common.run_gate_reaped()` (§11.4.227 shared primitive),
which reaps via a Linux **cgroup v2 scope** when available. The header's reasoning is the point: cgroup
membership is immune to `setsid()` / `exec()`, unlike the process-**group**-only mechanism `retrace()` used
before.

## Prerequisites

- `sh`, `python3`.
- `scripts/fastcycle/gates/lib/io_trace_build_map.py` and `fc_common.py`
  (`run_gate_reaped`).
- A usable cgroup v2 hierarchy for the cgroup-scope path; `cgroup_runner_available()` reports availability
  rather than assuming it.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_io_trace_build_map_setsid_r5_regression.sh
```

Exit status is documented in the script's own `Usage:` line: **`Exit: 0 all checks held; 1 any FAIL.`**

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | The setsid-detached grandchild was reaped — `== Summary: ok N / NOT ok 0 ==`. |
| `1` | Not reaped, or any setup/assertion abort. |

No `2`/`3`/`4`. The `exit 0` visible at line 76 belongs to the **fixture's** own emitted grandchild script
text (`"        exit 0\n"`), not to this suite; a reader grepping for it will mis-attribute it.

## Internal behaviour

- Uses the **deterministic, no-race genuine-setsid-detachment fixture** — the same technique as
  `test_fc_common_run_gate_reaped_r5_regression.sh` and `test_batch_bisect_r5_regression.sh`. The fixture
  genuinely calls `setsid()`, so the detached grandchild is in a different process group by construction; a
  reaper keyed on the process group cannot find it, and a cgroup-scope reaper can.
- The assertion is on the reaped outcome, not on the *mechanism*: a `retrace()` that happens to kill the
  grandchild some other way would still pass. That is deliberate — the contract is "no surviving
  grandchild", not "you must use cgroups".
- Three small inline Python probes drive the lifecycle, so a failure message names which stage
  (launch / timeout / reap) diverged.

## Edge cases

- **cgroup v2 unavailable.** The delegated lifecycle falls back; whether the grandchild is then still
  reaped is exactly what this suite measures. A host without cgroup v2 is the honest place to expect a
  failure — the previous process-group-only mechanism genuinely could not reap a setsid child.
- **`setsid` unavailable (non-Linux).** The fixture cannot produce a genuine detached grandchild, and the
  suite has no SKIP path for it; it will fail rather than pass vacuously.
- **Not covered.** Whether the reaper *also* handles a grandchild that re-parents to init and then forks
  again. This file proves one genuine detachment level, matching the reviewer's repro.
- **Recurrence framing.** The Round 4 finding was that the fix was applied at neither T085 Round 3 site; the
  file name records "r5" (the round that fixed it) while the finding ID records R4-I2 (the round that found
  it). Read both numbers together or the versioning looks inconsistent.

## Related scripts

- `docs/scripts/io_trace_build_map.md` — the tool and `retrace()`.
- `docs/scripts/test_batch_bisect_r5_regression.md` — the `batch_bisect.py` half of the same finding.
- `docs/scripts/fc_common.md` — `run_gate_reaped` and `cgroup_runner_available`.
- `docs/scripts/test_io_trace_build_map_r3_regression.md` — R3-I1, the process-group kill on every return
  path that this finding shows was still not enough.
