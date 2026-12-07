# test_host_limits_red.sh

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

T144 RED test (SpecKit-004 "fast-dev-cycles", User Story 6, plan task T-F04, contract
`host-resource-attribution.md` HR-005/HR-006) for the `limits` and `limits-diff` subcommands of
`scripts/fastcycle/host/host_report.py`.

The suite had to be **rewritten after T153 Round-1 NO-GO finding B3**, and the reason is the most useful
thing in the file: the original fixture set `FC_GUARD_NPROC=8` in its "AMPLE" host state, so
`host_guard.sh`'s *first* check clamped every probe's `returned_n` to 8 immediately. By the time the
memory / thread / agent-cap checks ran, `n` was already far below `requested_n`, so the old assertion
(`enforced: true` **and** `returned_n < requested_n`) was satisfied regardless of whether those checks did
anything at all. Three of the guard's four budget mechanisms were therefore unproven by a test that looked
green.

## Prerequisites

- `bash`, `python3`.
- The guard `scripts/fastcycle/lib/host_guard.sh` (the `FC_GUARD_*` convention is inherited through the
  child process's environment, not re-implemented).
- `scripts/lib/host_session_safety.sh` — the suite sources `tests/lib/consumer_required.sh` and declares
  it as a required consumer dependency via `fc_require_consumer`.
- The tool under test at `scripts/fastcycle/host/host_report.py`.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_host_limits_red.sh
```

Driving one probe by hand, exactly as the suite does it:

```bash
env FC_GUARD_ULIMIT_U=100000 FC_GUARD_THREADS=100 \
    FC_GUARD_MEM_TOTAL_KB=67108864 FC_GUARD_MEM_AVAIL_KB=67000000 \
    FC_GUARD_NPROC=2000000 \
    FC_HOST_AGENT_REGISTRY_STATUS_PATH=/tmp/registry_0_active.tsv \
  python3 scripts/fastcycle/host/host_report.py limits \
    --speedup t144-probe --phase before --out /tmp/limits.json
```

## Exit codes

| Code | Emitted by | Meaning |
| --- | --- | --- |
| `0` | suite | All assertions passed (`[ "$FAIL" -eq 0 ]`). |
| `1` | suite | `host_report.py` absent, or any assertion failed. |
| `1` | **the tool**, asserted here | `hr_bad_limit_weakened`: a `limits-diff` that detects a weakened `agent_cap` exits `1` and names `agent_cap`. |
| `0` | **the tool**, asserted here | `limits` with a clean host state; `limits-diff` when before/after are identical. |

So this suite asserts a four-way distinction in the tool: `0` output-written, `0` no-difference,
`1` weakened-limit finding named, and non-`0`-with-no-output for a broken invocation. It emits only `0`/`1`
itself and does not use C-001's `2`/`3`/`4`.

## Internal behaviour

- **Fixture state.** `AMPLE` pins `FC_GUARD_NPROC=2000000` — deliberately well above `PROBE_N` (1,000,000)
  — plus `FC_GUARD_THREADS=100`, `FC_GUARD_ULIMIT_U=100000` and ~64 GiB of memory, so CPU count can never
  be the binding constraint on any probe.
- **Agent registry fixtures.** `mk_registry <path> <n>` writes a controlled
  `agent_registry.status.tsv` with exactly `n` unique keys, each latest-status `dispatched`. Three are
  built (0, 5 and 6 active) and injected via the `FC_HOST_AGENT_REGISTRY_STATUS_PATH` testability seam —
  a convention that mirrors the already-established `FC_HOST_CPU_STAT_PATH`, so the suite never reads this
  host's real, live registry.
- **`assert_limit`.** Compares `enforced`, `reason` **and** `returned_n` for one named limit row, all
  three exact. The header is explicit that this replaced "some reduction happened" with the specific reason
  string and the specific derived `N` — exactly `1` or `0` where appropriate, never merely
  "less than a million".
- **`job_cap` is exercised directly**, bypassing `host_report.py` entirely. Its underlying
  `host_safe_aosp_jobs` has no reason-string concept at all (its only per-call output is a bare job count)
  and accepts no `FC_GUARD_*`-style override, so the suite pins an explicit small ceiling **below** its
  natural capacity and asserts it is honoured. That is the second half of the B3 fix: proving the mechanism
  is not "similarly ignoring" the request.
- **`limits-diff` uses a derived oracle.** Both `limits.json` documents are hand-constructed rather than
  produced by calling `limits`, so a tool that both writes and grades its own documents cannot pass.
- **§11.4.225 throttle needle.** A final Python block feeds synthetic `cpu.stat` content and asserts a
  quiet-phase control with `nr_throttled_delta == throttled_usec_delta == 0`, a load phase with
  `nr_throttled_delta=14` / `throttled_usec_delta=8600`, and that the load-phase delta strictly exceeds the
  quiet-phase control — the §11.4.225 requirement that a progressive-degradation verdict rest on
  throttle-accounting *deltas against a quiet control*, never on averages.
- **Paired mutation.** The bottom of the file mutates `probe_memory_ceiling()`'s per-job forcing value to a
  hardcoded `1` (ignoring the real measured budget), re-runs, and confirms the `memory_ceiling`
  reason/`returned_n` assertion FAILs before reverting.

## Edge cases

- **`FC_GUARD_NPROC` below the requested `N`.** The historical defect: every probe passes for the wrong
  reason. If you copy this fixture pattern into a new suite, keep the CPU count above `PROBE_N`.
- **`FC_HOST_AGENT_REGISTRY_STATUS_PATH` unset.** The tool falls back to the real live agent registry, and
  the `agent_cap` assertions become host-dependent. There is no SKIP path for this; the suite would fail.
- **`job_cap` bypassed call.** Because that half never goes through `host_report.py`, a defect in the
  tool's `job_cap` *wiring* (as opposed to the underlying mechanism) is not covered here.
- **`limits-diff` "identical" case.** Asserts exit `0`, not "no output" — an empty diff is a clean answer.

## Related scripts

- `docs/scripts/host_report.md` — the tool under test (`limits`, `limits-diff`).
- `docs/scripts/host_guard.md` — the limiter whose `FC_GUARD_*` convention is inherited here.
- `docs/scripts/test_host_guard_red.md` — T011, the guard's own suite; this file is its integration-level
  consumer.
- `docs/scripts/test_host_cleanup_refusal_red.md`, `docs/scripts/test_host_exclusive_bytes_red.md` — the
  other two contract fixtures in the same host-attribution family.
