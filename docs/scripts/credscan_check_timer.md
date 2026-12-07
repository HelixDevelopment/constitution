# credscan_check_timer.md — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T21:39:40Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Outputs](#outputs)
- [Exit codes](#exit-codes)
- [Edge cases — what a reader gets wrong](#edge-cases-what-a-reader-gets-wrong)
- [Side effects](#side-effects)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Source: `scripts/credscan/credscan_check_timer.sh` (the `ExecStart` of the `credscan-check.timer` unit, also usable
by hand).

## Overview

The unattended, low-priority ratchet check. It runs `credscan.py check` against the counts-only baseline, records
a counts-only status file, and never creates or refreshes a baseline — accepting the current exposure is a
deliberate operator act.

Three properties make it safe on a timer: a `flock` so two ticks cannot overlap, `nice`/`ionice` plus a `timeout`
so the scan cannot starve the host, and a `running` status written BEFORE the scan so a run killed by the OOM
killer or SIGKILL can never leave a stale `ok` behind (a reader sees `running` and can judge staleness from its
`time`).

## Prerequisites

- `bash`, `python3`, `flock`, and optionally `nice`/`ionice` (used when present).
- `HOME` set, or `CREDSCAN_STATE_DIR` given (neither → exit 2).
- A baseline at `$STATE/baseline.json`, produced by `credscan.py baseline`. Without it every tick reports
  `baseline_missing` and exits 2 — by design.

## Usage examples

```sh
bash credscan_check_timer.sh
CREDSCAN_ROOTS=/path/a:/path/b CREDSCAN_TIMEOUT=600 bash credscan_check_timer.sh
CREDSCAN_STATE_DIR=/tmp/cs CREDSCAN_ROOTS=/tmp/fixture bash credscan_check_timer.sh
```

| Env | Default | Meaning |
| --- | --- | --- |
| `CREDSCAN_STATE_DIR` | `~/.local/state/credscan` | state dir (created 0700); holds `lock`, `status.json`, `baseline.json`, `cache.json` |
| `CREDSCAN_ROOTS` | credscan's default roots | colon-separated roots; when unset `--default-roots` is passed |
| `CREDSCAN_TIMEOUT` | 6600 s | wall-clock ceiling for the scan (the first, uncached run reads everything) |

## Outputs

`$STATE/status.json` — an atomic, 0600, counts-only record: `{"exit":…,"state":"…","time":<epoch>,"violations":…}`.
States written here: `running` (before the scan), `timeout`, `killed`, `error`, and whatever `credscan.py` itself
records (`ok`, `ratchet_violated`, `partial`, `blind`, `baseline_missing`, `baseline_invalid`, `error`). stdout is
one line per event: "already running, skipping this tick", "timed out", etc.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | clean, OR another run holds the lock (a skipped tick is a success, not a failure) |
| 1 | ratchet violated |
| 2 | cannot run: no `HOME` and no `CREDSCAN_STATE_DIR`, no `flock`, uncreatable state dir, missing baseline, missing roots |
| 3 | BLIND instrument |
| 4 | internal error — including "python exited 0 but never recorded a result" |
| 5 | PARTIAL scan (unreadable/oversize entries) |
| 124 | `timeout` killed the scan |
| >=125 | the process was killed (SIGKILL/OOM 137 included) |

## Edge cases — what a reader gets wrong

- **A skipped tick exits 0.** "Already running" is reported on stdout and is not a failure; a monitoring system
  that alerts on exit 0/not-0 will not see a permanently-stuck lock here — but the `running` state in
  `status.json` will keep its old `time`, which is the staleness signal to watch.
- **The wrapper repairs a crashed run's status.** If the engine never overwrote `running`, the wrapper writes
  `killed` (rc >= 125), `error` (rc 0 with no result, or any other non-zero) — so `running` never persists after a
  finished invocation.
- **Exit 4 for "engine exited 0 without recording"** is deliberate: a silent no-op must not read as clean.
- **`CREDSCAN_ROOTS` splitting is a plain `IFS=:` read**, so a path containing a colon cannot be expressed.
- **The status file is written by both this wrapper and the engine** (the engine via `--status-file`); the wrapper
  only writes when it sees `running` still present after the scan returned.
- **The cache lives in the state dir**, so the first tick after installation is the expensive one (it reads
  everything); later ticks reread only changed files, unless the scanner source changed (the cache key includes a
  hash of `credscan.py`).
- **It never creates a baseline and never bumps one.** A shrunk count is reported by the engine as
  "below baseline"; re-baselining remains a manual `credscan.py baseline` run.

## Side effects

Creates/uses `$STATE` (0700) with `lock`, `status.json`, `cache.json`; runs a full filesystem scan under nice/ionice
with a timeout. It reads the roots; it writes nothing into them.

## Internal behaviour

Resolve `STATE` → require `flock` → `mkdir -p` + `chmod 700` → open fd 9 on `$STATE/lock` and `flock -n` (rc 1 =
already running → exit 0) → `put_status running -1` → build the argument list (`check --baseline … --status-file …
--cache …`, roots from `CREDSCAN_ROOTS` or `--default-roots`) → wrap in `nice`/`ionice` when available → run under
`timeout` → map 124 to a `timeout` status → repair a leftover `running` → exit with the engine's code.

## Related scripts

| File | Relation |
| --- | --- |
| [credscan](credscan.md) | The engine; `check` is the mode this wrapper drives |
| [install_timer](install_timer.md) | Installs this wrapper and the systemd units that call it |
| [credscan_hook](credscan_hook.md) | The interactive half (blocks a prompt) — this is the unattended half |
| [test_credscan](test_credscan.md) | Its `TimerWrapper`/`WrapperRound*` classes test this script |

## Last verified

2026-12-04 (source read in full; NOT executed — a run would scan the default roots for many minutes. Its status and
lock semantics are asserted by `test_credscan.py`'s wrapper classes).
