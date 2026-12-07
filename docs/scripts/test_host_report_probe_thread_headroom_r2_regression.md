# test_host_report_probe_thread_headroom_r2_regression.sh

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

CON-161 regression guard for `probe_thread_headroom()` in `scripts/fastcycle/host/host_report.py`. It exists
because review `fsfix6` mutant **m3** (reviewer mutants Y4, Y5, Y6) survived the only test that then ran in
a canon checkout.

The reasoning in the header is the point: `test_host_report_thread_limit_r1_regression.sh` pins the soft
limit **read**, not the arithmetic, and `test_host_limits_red.sh` (which does assert `returned_n`) **SKIPs
outside a consumer layout**. So the arithmetic had no guard in a plain constitution checkout — and three
mutants lived there:

| Mutant | Defect |
| --- | --- |
| `Y4` | `per_job = headroom` instead of `headroom + 1` |
| `Y5` | `headroom = ulim - 1` instead of `ulim - thr` |
| `Y6` | dropped `thr is None` guard — an unreadable thread count becomes an uncaught `TypeError` in `host_report.py limits` |

## Prerequisites

- `bash`, `python3`.
- The REAL `host_report.py` (imported by path, never a copy) and the REAL `lib/host_guard.sh` it calls.
- `FC_GUARD_ULIMIT_U` / `FC_GUARD_THREADS` — the tool's own documented test inputs, used here to fix the
  two numbers deterministically.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_host_report_probe_thread_headroom_r2_regression.sh
```

Exit status is documented in the script's own `Usage:` line: **exit 0 when every check passes, 1
otherwise**, with the summary on the last line.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every case and every mutant kill held — `=== … pass=N fail=0 ===`. |
| `1` | `mktemp` failed, the `ps` shim could not be set up, the control needle (`$IMPL` not found) failed, or any check/mutant failed. |

There is no `2`/`3`/`4`; this is a plain assertion harness. Note the mutant loop's polarity: a mutant that
is *not* killed prints `NOT ok mutant <id> SURVIVED` and drives exit `1` — a surviving mutant is a **test
defect**, not a product defect, and the message says so.

## Internal behaviour

- The thread-headroom cases fix both inputs through the guard's injectable environment and assert the
  resulting `(headroom, per_job)` pair:

| Case | `(ulim, thr)` | Expected |
| --- | --- | --- |
| `HEADROOM` | `1000, 900` | `100`, `101` |
| `EXHAUSTED` | `100, 150` | `-50` → clamped, `1` |
| `ZERO` | `1000, 1000` | `0`, `1` |
| `UNLIMITED` | soft `unlimited` | no clamp |
| `THREADS_UNREADABLE` | `threads="xyz"` | `unmeasured`, **no exception** |
| `ULIMIT_UNREADABLE` | garbled soft limit | `unmeasured` |
| `PS_FAILS` | `FC_GUARD_THREADS` unset + a PATH shim `ps` that exits `3` | `unmeasured` |

- The **`PS_FAILS` case is CON-216**, and it is the sharpest one: the old pipeline `ps … | wc -l` read a
  *failed* `ps` as `0` threads, so headroom became the whole soft limit — a false "unlimited threads
  available" on the most constrained host. The suite puts a `#!/bin/sh\nexit 3` shim on `PATH` to
  reproduce that.
- Mutants are applied to a **copy** of the tool under `$TMP` (the checked tree is never changed), then the
  copy is re-run. Six mutants are killed: `Y4`, `Y5`, `Y6`, `Y9` (drop `unlimited`), `Y10` (floor `2`
  instead of `1`) and `RD` (CON-216: a failed `ps` reads as `"0"`).
- **Control needle:** the unmutated copy must pass before any mutant is run; without it, "all mutants
  killed" would be satisfied by a copy that fails everything.

## Edge cases

- **`YC`-style survivors.** Kill status is asserted per mutant, so a mutation that is *semantically
  equivalent* would be reported as SURVIVED. None is currently declared equivalent in this file (compare
  `test_host_report_thread_limit_r1_regression.sh`, which explicitly records one equivalent mutant).
- **Runs anywhere.** Unlike `test_host_limits_red.sh`, this suite needs no consumer layout — that is
  precisely the gap it was written to close.
- **Not covered.** `job_cap` / `agent_cap` arithmetic and the memory ceiling are other suites' territory;
  this file is `probe_thread_headroom()` only.

## Related scripts

- `docs/scripts/host_report.md` — the tool and `probe_thread_headroom()`.
- `docs/scripts/test_host_report_thread_limit_r1_regression.md` — CON-147 F2-1, the *read* path this file
  complements; read them together, since each covers the other's blind spot.
- `docs/scripts/test_host_limits_red.md` — asserts `returned_n` end-to-end but SKIPs outside a consumer
  layout.
- `docs/scripts/host_guard.md` — supplies the `FC_GUARD_*` inputs.
