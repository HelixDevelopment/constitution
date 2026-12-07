# run_full_suite_guarded.sh — full suite behind the heavy-suite limiter

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T21:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Cross-references](#cross-references)
- [Last verified](#last-verified)


## Overview

The **recommended** entry point for the §11.4.40 full suite. It acquires a
heavy-suite slot from `scripts/lib/heavy_suite_slot.sh` *before* starting the
suite, so several agents cannot drive the host into memory direct reclaim at
once.

The defect it prevents, measured 2026-12-06: the operator's TUI froze. CPU was
ruled out (`nr_throttled=0`, `cpu.max=max`, cpu PSI `full`=0.00). The mechanism
was **memory direct reclaim** (`pgsteal_direct=11710`,
`allocstall_movable=39`) — the kernel makes the *allocating* thread steal pages,
and a TUI redraw allocates, so the TUI thread performed page-reclaim mid-frame.
Concurrent multi-GB suites were the driver. Evidence:
`docs/research/tui_glitch_root_cause.md`.

## Prerequisites

- `bash` 4+, `flock(1)`, `python3`
- The suite's own prerequisites, unchanged

## Usage

```bash
scripts/full_suite/run_full_suite_guarded.sh --include-heavy
scripts/full_suite/run_full_suite_guarded.sh --verify-manifest
```

Every argument is passed through verbatim to `run_full_suite.py`, so this is a
drop-in replacement for the direct call.

Configuration:

| Variable | Default | Meaning |
| --- | --- | --- |
| `HEAVY_SUITE_SLOTS` | `2` | max concurrent heavy suites |
| `HEAVY_SUITE_WAIT_S` | `900` | how long to wait for a slot before refusing |
| `HEAVY_SUITE_LOCK_DIR` | `$XDG_RUNTIME_DIR` / `/tmp` | slot directory root |

## Exit codes

| Code | Meaning |
| --- | --- |
| `0..124` | the suite's own status, passed through unchanged |
| `75` | **NOT RUN** — no slot freed in time (host pressure) |
| `2` | limiter configuration error |

`75` is `EX_TEMPFAIL` and must never be read as a suite failure. A caller that
treats 75 as FAIL will report broken tests that never ran; a caller that treats
it as PASS will report a green suite that never ran. Both are §11.4 bluffs.

## Edge cases

- **Refusal is loud and named**: `run_full_suite_guarded: NOT RUN (slot refused)`
  on stderr, so the absence of a verdict is visible rather than silent.
- **The slot is released on every exit path**, including a suite that crashes,
  because the library installs an EXIT/INT/TERM trap that preserves `$?`.
- Running the unguarded `run_full_suite.py` directly still works; it simply is
  not protected by the limiter.

## Internal behaviour

```bash
source scripts/lib/heavy_suite_slot.sh
heavy_suite_acquire "run_full_suite" || exit $?
exec python3 scripts/full_suite/run_full_suite.py "$@"
```

`exec` replaces the shell, so the suite inherits the process and the slot stays
held for exactly the suite's lifetime.

## Related scripts

- `scripts/lib/heavy_suite_slot.sh` — the limiter
- `tests/lib/test_heavy_suite_slot.sh` — limiter behaviour tests
- `scripts/full_suite/run_full_suite.py` — the suite itself

## Cross-references

§11.4.40 (full-suite retest), §12.6 (memory ceiling), §12.11, §12.12,
§11.4.225 (quota/throttle telemetry), §11.4.201 (a guard must assert the real
condition), `docs/research/tui_glitch_root_cause.md`.

## Last verified

2026-12-06 — under a held slot the wrapper printed
`run_full_suite_guarded: NOT RUN (slot refused)` and exited **75** (verified
without a pipeline, which would have masked the status).
