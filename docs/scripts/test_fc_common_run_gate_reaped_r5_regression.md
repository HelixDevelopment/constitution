# test_fc_common_run_gate_reaped_r5_regression.sh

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

T085 US2 Round 5 remediation regression for **R4-I2 (IMPORTANT**, 2026-10-02) — the process-group reaping primitive
behind every fastcycle gate execution.

This file and `test_fc_common_run_gate_reaped_r6_regression.sh` are **one mechanism in two rounds**: both guard
`fc_common.run_gate_reaped()`, and r6 exists because this file's own fixture turned out to be too generous (it gave
the detaching grandchild time to finish before the assertion, so the immediate-detach leak could not be caught). They
should be read together; r6's header says so explicitly.

The Round 4 finding had two halves:

- The Round 2/3 fix (`safe_killpg()`, `start_new_session=True`) had been applied at only **TWO of NINE** real
  gate-execution sites — `io_trace_build_map.py`'s `retrace()` and `batch_bisect.py`'s `run_gate_on_tree()`. The other
  seven (`gate_audit.run_gate`, `gate_runner_shard` run-shard, `catchset_compare` ×2, `flake_ledger`,
  `gate_runner_order`, `backstop_run`) each independently ran a bare `subprocess.run(cmd, timeout=...)` with **no
  process isolation at all**.
- **Worse**, even the two "already-fixed" sites had a gap process-group-only reaping can never close: a grandchild that
  calls **`setsid()`** leaves the traced process's own process group entirely (a brand-new session *and* group), so
  `killpg()` cannot reach it. Reproduced live in `batch_bisect`: the detached grandchild "wrote its marker **2.5 s
  after the call had already returned PASS**".

The fix is two architectural decisions:

1. **ONE shared primitive** `fc_common.run_gate_reaped()` (§11.4.227 — extend, don't duplicate) replacing all nine
   sites, reaping via a **Linux cgroup v2 "scope" per invocation**. The reasoning is the crux: *cgroup membership,
   unlike process-group membership, is INHERITED by every `fork()` and UNCHANGED by `setsid()`/`exec()`*; writing
   `"1"` to that cgroup's `cgroup.kill` file kills every member unconditionally.
2. **An honest, non-silent fallback** to the pre-existing process-group-only mechanism on a host without cgroup v2
   delegation.

## Prerequisites

- `/bin/sh`, `python3`, `mktemp`.
- **Linux with cgroup v2 delegation** to prove the closure; the suite also forces cgroups *unavailable* to prove the
  fallback, so both paths are exercised on one host.
- `lib/fc_common.py` importable (`sys.path.insert(0, "$FC/lib")`), and `FC_LIB_DIR` pointing at `$FC/lib` for the
  subprocess-style invocations.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_fc_common_run_gate_reaped_r5_regression.sh
```

No flags, no documented environment variables of its own (`FC_LIB_DIR` is set *by* the suite for the child process).

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All checks held. |
| `1` | Any `FAIL` (`if [ "$FAIL" -gt 0 ]; then exit 1; fi`). |

Notes:

- Unit-level, so only `0`/`1`; no C-001 document, no `2`/`3`/`4`, no `77`.
- **The fallback case is the interesting assertion**: the header says the file "HONESTLY documents (never hides) that
  the process-group-only fallback **retains the pre-existing R4-I2 limitation** when cgroups are forced unavailable."
  So a green run here does *not* mean setsid-escape is closed on a host without cgroup v2 — it means the limitation is
  reported. Reading this green as "safe everywhere" is the single most likely misread.
- The suite prints `PASS:`/`FAIL:` per check with `PASS`/`FAIL` counters, plus a `RESULT=` block produced by the
  embedded Python for the parts it cannot express in shell.

## Internal behaviour

- Uses a **DETERMINISTIC (no-race) genuine-`setsid`-detachment fixture** — the round's own claim is that the fixture
  does not depend on timing luck, which is precisely what r6 later found to be untrue of it in the *immediate*-detach
  case.
- The Python block imports the real `fc_common`, runs gates that spawn a `setsid()` grandchild, and asserts whether the
  grandchild's marker file appears **after** the call returns.
- Two invocation shapes: with cgroup v2 available (asserting the escape is closed) and with cgroups forced
  unavailable (asserting the documented limitation is reported rather than papered over).
- `RESULT=$(…)` captures the Python verdict block and the shell turns it into `PASS:`/`FAIL:` lines, so the assertion
  text and the mechanism live in different places — worth knowing when reading a failure.
- Scratch under `mktemp -d` with an `EXIT INT TERM` trap.

## Edge cases

- **This file's fixture gave the grandchild a head start.** r6's header records the consequence: this fixture's helper
  "writes its detachment-confirmation files **BEFORE** sleeping, giving the gate script's own 0.6 s sleep time to let
  it complete first". So the r5 green is not evidence against an immediate detach — that is why r6 exists.
- **Host dependence is intrinsic**: without cgroup v2 delegation the strong half cannot run, and the suite says so
  rather than skipping.
- **`killpg` safety**: the primitive refuses `pgid <= 1` per §11.4.263, but this file does not assert that guard — it
  is `cm_killpg_pgid_guard_mutation_test.sh`'s subject.
- **Not covered:** the nine call-site migrations themselves (this file guards the primitive, not each site), and the
  pipe-blocking half of the problem, which is r6's finding.

## Related scripts

- `test_fc_common_run_gate_reaped_r6_regression.sh` — the next round; same function, the immediate-detach repro, and a
  guard-viability mutation that reconstructs the old `communicate()`-based shape to prove *this* fix is what closes
  the exploit.
- `test_fc_common_red.sh` — the T007 RED test for the same library.
- `scripts/gates/cm_killpg_pgid_guard_mutation_test.sh` — the §11.4.263 guard for `safe_killpg`.
- `scripts/fastcycle/lib/fc_common.py` — `run_gate_reaped()` / `safe_killpg()`.
