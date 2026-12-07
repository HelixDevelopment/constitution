# test_multitrack_supervisor_watch_orphan.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T10:48:16Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
  - [Environment inputs (all optional)](#environment-inputs-all-optional)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)

## Overview

Permanent regression guard for **CON-128**: `multitrack_supervisor.sh watch`
orphaned its `sleep` child when the daemon received `SIGTERM`.

`cmd_watch` used to sleep with a FOREGROUND `sleep "$_interval"` and installed no
signal traps, so a `SIGTERM`/`SIGINT`/`SIGHUP` to the daemon killed the shell but
left the `sleep` child running, reparented to init, for a whole interval (review
finding F-PRE-1; measured on the host as `sleep` processes surviving for days).
This test drives the REAL daemon, signals it, and asserts that no process
carrying the run's own interval token survives it.

**Why a dedicated test**, when `test_multitrack_supervisor_wiring.sh` already has
a step (f3) for it: that step lives inside a suite requiring the CONSUMER's RB-05
mock fixture and exits 77 (`reason=rb05_mock_absent`) whenever it runs from a
bare constitution checkout, so in this repository the orphan property had no
runnable guard at all. This test needs no fixture — the daemon's own `sleep` is
its only dependency.

**A note on a prior "claimed" proof (§11.4.226 anti-echo).** An audit of
2026-12-04 recorded the CON-128 evidence as a snippet that started a bare
`sleep 600`, signalled *that*, and reported "daemon alive: no". It never touched
the daemon and never inspected its children, so it could not have failed for any
change to `cmd_watch` — wrong-layer evidence. This test signals the daemon itself
and reads the daemon's OWN children from `/proc`, so it goes RED on the pre-fix
artifact (from real git history) and GREEN on the fix.

## Prerequisites

- `sh` (POSIX — runs under both `dash` and `bash`), `git` (to extract the
  pre-fix artifact), `/proc` (Linux) for the children read, `pgrep` for the token
  census.
- `scripts/multitrack/multitrack_supervisor.sh` (the daemon under test).
- Optional: `scripts/lib/safe_rm.sh` for scratch cleanup.

## Usage examples

```bash
# Both polarities (the default): RED battery, then GREEN battery
sh scripts/multitrack/test_multitrack_supervisor_watch_orphan.sh

# Only the pre-fix (RED) battery, or only the fixed (GREEN) battery
RED_MODE=1 sh scripts/multitrack/test_multitrack_supervisor_watch_orphan.sh
RED_MODE=0 sh scripts/multitrack/test_multitrack_supervisor_watch_orphan.sh
```

### Environment inputs (all optional)

| Variable | Meaning |
| --- | --- |
| `RED_MODE` | `both` \| `1` \| `0` (default `both`) |
| `RED_PIN` | git commit holding the PRE-FIX supervisor; default is the parent of `9dc91300` (the commit that introduced the traps and the backgrounded sleep). An unreachable pin **fails closed** — it never silently degrades into a GREEN-only run |
| `WATCH_ORPHAN_EVIDENCE_DIR` | override the evidence directory |

## Edge cases

- **Unreachable `RED_PIN`** → FAIL, never a silent GREEN-only run: the whole point
  is that the RED was observed.
- **SIGINT/SIGQUIT on a background daemon is a measured, honest limit**
  (§11.4.201(1)): POSIX says signals ignored on entry to a non-interactive shell
  cannot be trapped, and such a shell sets SIGINT/SIGQUIT to `SIG_IGN` for
  asynchronous children. `multitrack_bootstrap.sh` launches the daemon as a
  background job, so `trap ... INT` cannot fire there — measured on the host as
  `SigIgn: 0000000000000006`. That is shell semantics, not a `cmd_watch` defect,
  and the test states it rather than asserting an impossible condition.
- **Signalling discipline** (§11.4.263): every pid this test starts or finds is
  signalled only after its own `/proc` children were read, with a single positive
  pid greater than 1, and **never** a process group.

## Internal behaviour

1. Create a `mktemp -d` scratch directory; register removal through `safe_rm_rf`.
   When `bash` or that library is missing, nothing is removed — a leaked scratch
   directory, never an unguarded delete (§11.4.287(B)).
2. For the RED battery: extract the pre-fix supervisor from `RED_PIN` into the
   scratch tree, start it with a per-run interval token, signal it, then census
   for surviving processes carrying that token.
3. For the GREEN battery: repeat against the current supervisor.
4. Run the GREEN battery three times and compare the PID-free result tokens byte
   for byte (`$EV/normalized.txt`) — §11.4.50 determinism.
5. Write `PASS`/`FAIL`/`SKIP` lines to stdout and to `$EV/results.log`.

## Related scripts

- `scripts/multitrack/multitrack_supervisor.sh` — the daemon under test.
- `scripts/multitrack/test_multitrack_supervisor_wiring.sh` — the wiring suite
  whose step (f3) this test replaces in a bare checkout.
- `scripts/lib/safe_rm.sh` — the guarded scratch cleanup (§11.4.287).
- `docs/scripts/multitrack_supervisor.md` — the daemon's guide.

Cross-references: §11.4.226 (wrong-layer evidence), §11.4.201(1), §11.4.263
(signal safety), §11.4.50 (determinism), §11.4.287, §11.4.18.
