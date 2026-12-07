# host_guard.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Output](#output)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`host_guard.sh` is the fastcycle **parallelism clamp**. It takes a fan-out width you *want* and tells
you the width the host can *safely* accept, naming the reason whenever it reduces the number.

It exists for two reasons, both measured in this repository (§11.4.133, §12.6, §12.12):

1. **Thread exhaustion.** This project's shell work is thread-bound by `RLIMIT_NPROC`, not CPU-bound.
   A fan-out of 16 on a host whose soft "Max processes" is nearly consumed does not run faster — it
   fails to `fork` and produces `EAGAIN`, which reads downstream as a gate failure.
2. **The 60 % memory ceiling.** §12.6 forbids a build or validation sweep from taking more than 60 %
   of total RAM. A guard that ignored memory would let a wide fan-out trip the OOM killer on a host
   the operator is also using.

The contract is deliberately one-directional: **the guard never raises a limit.** Ask for 4, get 4 at
most. A clamp that could increase the number would be a safety mechanism that silently authorises more
work than the caller asked for.

Run it before spawning parallel gate shards, agent fan-out, or any `xargs -P` worker pool.

## Prerequisites

- `sh` (the shebang is `#!/bin/sh`; `bash` is not required).
- `nproc`, `ps` (procps) and readable `/proc/self/limits` and `/proc/meminfo` for the live reads.
  Where `/proc/self/limits` has no "Max processes" line, the script falls back to `ulimit -u`.
- No files are read from the repository; everything else comes from the environment below.

Environment overrides — **names only, values are the caller's**:

| Variable | Meaning |
| --- | --- |
| `FC_GUARD_NPROC` | Override the CPU count. |
| `FC_GUARD_ULIMIT_U` | Override the soft process/thread limit. |
| `FC_GUARD_THREADS` | Override the current thread count. |
| `FC_GUARD_MEM_TOTAL_KB` | Override total memory. |
| `FC_GUARD_MEM_AVAIL_KB` | Override available memory. |
| `FC_GUARD_ACTIVE_AGENTS` | Current agent count. **Mandatory** for `--kind agents`; there is no live source for it. |
| `FC_GUARD_PROC_LIMITS` | (test-only) Read this file instead of `/proc/self/limits`. |

An override that is **set but empty** is treated as garbled input, not as "use the live value" — it
yields `N=1` with the matching `unreadable_*` reason. Silently falling back to a live read on an empty
override would hide a caller bug.

## Usage examples

```bash
# CPU/thread clamp for a job pool, no memory accounting
sh scripts/fastcycle/lib/host_guard.sh 16
# → N=8
# → REASON=nproc

# memory-aware clamp with a per-job estimate
sh scripts/fastcycle/lib/host_guard.sh 16 --per-job-mem-kb 524288

# clamp agent fan-out (FC_GUARD_ACTIVE_AGENTS is required for this kind)
FC_GUARD_ACTIVE_AGENTS=5 sh scripts/fastcycle/lib/host_guard.sh 8 --kind agents

# threads-per-job aware clamp
sh scripts/fastcycle/lib/host_guard.sh 16 --threads-per-job 2
```text

Read the two lines, not the exit status — the exit status is `0` even when the answer is `N=0`.

```bash
out=$(sh scripts/fastcycle/lib/host_guard.sh 16) || exit 1
n=$(printf '%s\n' "$out" | sed -n 's/^N=//p')
reason=$(printf '%s\n' "$out" | sed -n 's/^REASON=//p')
[ "$n" -gt 0 ] || { echo "no headroom: $reason" >&2; exit 0; }
```text

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | A clamp was computed. **This includes `N=0`** — a refusal is a successful answer, not an error. |
| `2` | Bad usage: missing, non-decimal, zero or over-long (more than 12 digits) number; unknown flag; flag without a value; bad `--kind`; or a garbled `FC_GUARD_ACTIVE_AGENTS` under `--kind agents`. |

A caller that treats non-zero as the only failure mode will miss `N=0` entirely. Always parse `N=`.

## Output

Exactly two lines on stdout:

```text
N=<int>
REASON=<token>
```text

`REASON` is one of: `none`, `thread_headroom`, `memory_ceiling`, `agent_cap`, `nproc`,
`thread_headroom_exhausted`, `memory_ceiling_exhausted`, `agent_cap_exhausted`, `unreadable_nproc`,
`unreadable_ulimit`, `unreadable_threads`, `unreadable_memory`, `unreadable_active_agents`.

`REASON=none` means **no reduction happened** — it does not mean "nothing was checked". A reason
token names an *actual* reduction relative to what the caller asked for, which is why a request of
exactly `1` against partial headroom of exactly `1` reports `none`: nothing was taken away.

## Edge cases

- **`N=0` means "already over the line".** When a limit's *real, pre-floor* headroom is at or below
  zero — thread limit already consumed, agent cap of 6 already reached, 60 % memory budget already
  spent — the guard returns `N=0` with the `*_exhausted` reason **regardless of the requested N**,
  including a request of exactly `1`. One more unit of work is exactly what must not be authorised.
- **`N=0` is final.** Once any limit is confirmed exhausted, nothing discovered afterwards raises the
  number back up: not a later exhaustion on a different limit (first exhaustion found stands), and not
  a later `unreadable_*` on an unrelated limit (an unreadable value says nothing about a limit already
  proven exhausted from valid data).
- **The `N=1` floor is different from `N=0`.** `N=1` is used when there is *genuinely positive*
  headroom that is merely smaller than one job's estimated need. There the guard still permits a
  single trickle of progress.
- **Unreadable input yields `N=1`** with the matching `unreadable_*` reason (conservative-safe,
  §11.4.201). This beats a later plain clamp, but never beats an `*_exhausted` verdict, in either
  temporal order.
- **Several unreadable inputs at once.** The first in evaluation order reports its reason:
  `nproc`, `ulimit`, `threads`, `active_agents`, `memory`.
- **`ulimit -u` reporting `unlimited`.** This is a legitimate value, not a parse failure — no thread
  clamp is applied.
- **`--kind agents` without `FC_GUARD_ACTIVE_AGENTS`.** `unreadable_active_agents` (exit `0`,
  `N=1`). A *garbled* value for the same variable is a usage error instead (exit `2`) — absent and
  malformed are different facts.
- **`FC_GUARD_ACTIVE_AGENTS` under `--kind jobs`.** Never read; any value, including garbage, is
  ignored.

## Internal behaviour

1. Validates the requested `N` and every numeric flag; `die()` (exit `2`) on anything malformed.
2. Resolves each limit, preferring an environment override and falling back to a live read.
3. Evaluates limits in a fixed order — `nproc`, `ulimit`, `threads`, `active_agents`, `memory` —
   recording the first unreadable reason and, separately, any confirmed exhaustion.
4. Applies `clamp()` per limit using a **strict** less-than test, so a limit only reduces `N` when it
   genuinely takes something away; that is what keeps `REASON` honest.
5. Applies the `N=1` floor when positive-but-insufficient headroom remains.
6. Overrides everything with `N=0` if any limit was confirmed exhausted.
7. Prints `N=<int>` and `REASON=<token>` and exits `0`.

The thread census keys on the **numeric real uid** (`id -ru`, selected through `ps -U`), not the
effective uid — `ps -u` would select on the effective uid and count another user's threads.

## Related scripts

**Called by** `scripts/fastcycle/gates/gate_runner.sh`, `scripts/fastcycle/gates/lib/backstop_run.py`,
`scripts/fastcycle/timing/fc_timer.sh` and `scripts/fastcycle/host/host_report.py`, plus the
host-limit and shard-protection regression tests under `scripts/fastcycle/tests/`.

See also `docs/scripts/fc_common.py.md` (process-group reaping, which is the complement of this
clamp) and `docs/scripts/gate_runner.sh.md` (the primary consumer).

## Last verified

2026-12-04 — `bash -n scripts/fastcycle/lib/host_guard.sh` → exit `0`. `sh
scripts/fastcycle/lib/host_guard.sh 4` prints exactly two lines beginning `N=` and `REASON=` and exits
`0`; `sh scripts/fastcycle/lib/host_guard.sh abc` exits `2` with a usage message on stderr.
