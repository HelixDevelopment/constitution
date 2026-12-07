# heavy_suite_slot.sh — bound concurrent heavy-suite execution

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T21:10:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Bugs this library had, found by its own test](#bugs-this-library-had-found-by-its-own-test)
- [Related scripts](#related-scripts)
- [Cross-references](#cross-references)
- [Last verified](#last-verified)


## Overview

`scripts/lib/heavy_suite_slot.sh` is a bounded semaphore that limits how many
**heavy suites** (full-suite runs, mutation sweeps, build+test rounds) may run
**concurrently** on one host.

It exists because of a measured defect: the operator's TUI froze repeatedly, and
the cause was not CPU. CPU throttling was zero (`nr_throttled=0`,
`cpu.max=max`, cpu PSI `full`=0.00). The cause was **memory direct reclaim**
(`pgsteal_direct=11710`, `allocstall_movable=39`). When a thread allocates and
free memory is tight, the kernel makes *that thread* synchronously steal pages
before the allocation returns. A TUI redraw allocates, so the TUI thread
performed kernel page-stealing mid-frame. The driver was many agents each
running a multi-GB suite at once.

Bounding suite concurrency is the durable fix. Capping agent count is not: seven
agents doing light work hold memory PSI `full` at 0.00. The pressure is
`agent count × suite weight`, not count alone.

Full evidence: `docs/research/tui_glitch_root_cause.md`.

## Prerequisites

- `bash` 4+
- `flock(1)`
- a writable lock directory (`$XDG_RUNTIME_DIR`, else `/tmp`)

## Usage

```bash
source scripts/lib/heavy_suite_slot.sh

heavy_suite_acquire "full-suite"   # blocks for a slot, or returns 75
trap 'heavy_suite_release' EXIT    # in YOUR script; the lib installs its own too
# ... run the heavy work ...
heavy_suite_release
```

Check occupancy:

```bash
heavy_suite_status     # HEAVY_SUITES used=1 limit=2
```

Configuration (all optional, consumer DATA per §11.4.35):

| Variable | Default | Meaning |
| --- | --- | --- |
| `HEAVY_SUITE_SLOTS` | `2` | max concurrent heavy suites; must be a positive integer |
| `HEAVY_SUITE_WAIT_S` | `900` | seconds to wait for a slot before refusing |
| `HEAVY_SUITE_LOCK_DIR` | `$XDG_RUNTIME_DIR` or `/tmp` | where slot directories live |

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | slot acquired — the caller MAY run the heavy work |
| `2` | configuration error (non-integer or `< 1` `HEAVY_SUITE_SLOTS`) |
| `75` | **REFUSED** — all slots stayed busy for `HEAVY_SUITE_WAIT_S` |

`75` is `EX_TEMPFAIL` deliberately: a caller must be able to distinguish "the
host is busy, try later" from "the test failed". Treating a refusal as a test
failure is a false negative; treating it as success is worse.

## Edge cases

- **A refused acquire never leaves a slot behind.** Only a successful claim
  creates the directory.
- **A crashed holder does not leak its slot.** `release` is installed on
  `EXIT`/`INT`/`TERM` with the exit status preserved, so a TERMed suite frees
  its slot.
- **`HEAVY_SUITE_SLOTS=''` (empty) resolves to the default `2`**, not an error.
  `0`, `abc` and `-1` are refused with exit `2`.
- **The claim itself is serialised** by `flock` on `.claim.lock`, so two suites
  cannot both observe "one slot free".
- **`release` removes the `owner` file before `rmdir`.** An earlier version
  wrote `owner` inside the slot and then called bare `rmdir`, which fails on a
  non-empty directory — leaking every slot.

## Internal behaviour

Each slot is a directory `slot-N` under `<lockdir>/helix-heavy-suite-slots/`,
claimed with `mkdir` (atomic). `owner` records `pid name` for diagnostics.
Polling is every 2s.

## Bugs this library had, found by its own test

Recorded because each is a lesson, not history:

1. **§11.4.67(6) footgun.** `exec 9>&- 2>/dev/null` is a *command-less* `exec`
   — every redirection on that line applies to the **current shell
   permanently**. It redirected stderr to `/dev/null` for the rest of the
   shell's life, so the REFUSED message was written into the bit bucket while
   callers saw a bare exit 75 with no explanation. Now brace-scoped.
2. **EXIT trap masked the refusal code.** A bare `trap 'release' EXIT` fires on
   subshell exit and its `return 0` **overwrote** the function's status — a
   caller was told "slot acquired" when it had been refused. Now records `$?`
   and exits with it.
3. **`release` leaked every slot** (the `rmdir`-on-non-empty bug above).

## Related scripts

- `tests/lib/test_heavy_suite_slot.sh` — 13 behaviour assertions
- `scripts/audit/zero_findings_sweep.sh` — the findings sweep (a heavy suite)
- `scripts/full_suite/run_full_suite.py` — a heavy suite

## Cross-references

§12.6 (memory ceiling), §12.12 (thread headroom), §11.4.225 (quota/throttle
telemetry), §11.4.201 (conservative-safe refusal), §11.4.67(6) (exec
redirection scoping), `docs/research/tui_glitch_root_cause.md`.

## Last verified

2026-12-06 — `bash tests/lib/test_heavy_suite_slot.sh` → 13 assertions,
0 failures, `HEAVY_SUITE_SLOT: PASS`.
