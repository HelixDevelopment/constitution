# multitrack_host_budget.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Caller contract](#caller-contract)
- [The failure mode this file was fixed for](#the-failure-mode-this-file-was-fixed-for)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.201 / §11.4.196(D) / §11.4.180 / §12.6 / §12.7 / §12.8 / §12.12
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/multitrack_host_budget.sh`

## Overview

A **sourced library, not a CLI**. It answers one question — *"is it safe to start
one more worker right now?"* — by requiring ALL of three conditions:

1. **pool cap** — live workers < `MT_MAX_WORKERS` (default 4). There is no
   `--force` and no cap-bypass anywhere in the file.
2. **build-quiet** — no heavy build in flight (`m -j`, gradle, `build_maxres`,
   the JVM compile-daemon family).
3. **§12.6 budget** — the projected aggregate RSS of (live workers + one more)
   stays inside the host-safety lib's 60%-of-RAM ceiling, using the *same*
   arithmetic the AOSP build path already uses.

## Caller contract

```text
. /path/to/multitrack_host_budget.sh
if mt_host_budget_can_spawn; then :; else rc=$?; fi
mt_host_budget_can_spawn "$N"    # or: caller supplies the live count
```

`mt_host_budget_can_spawn` takes ONE optional argument: the caller's own live
worker count. Omitted, it auto-detects via `pgrep -f` (independently usable
before the spawn registry exists).

| Exit | Meaning |
| --- | --- |
| `0` | ALLOW |
| `1` | REFUSE — pool at `MT_MAX_WORKERS` cap |
| `2` | REFUSE — heavy build in flight |
| `3` | REFUSE — projected RSS would exceed the §12.6 budget |
| `4` | REFUSE — the host-safety lib could not be resolved/sourced |

Every path prints a human-readable reason on stdout, ALLOW included, so a caller
can capture the whole decision with `$( )`.

## The failure mode this file was fixed for

`pgrep -f "$PATTERN"` substring-matched a live `claude` worker whose *prompt
quoted the pattern*, on a host with zero real builds — so the guard refused every
spawn (§11.4.196(D) carrier footgun). The fix re-reads each matched PID's real
`/proc` cmdline and excludes the carrier, multitrack-engine, claude-worker and
self/parent classes. Two rules follow:

- **An unreadable cmdline is conservatively counted as a build** (REFUSE) when
  the PID is alive; a PID that has outright vanished is skipped. Do not "simplify"
  either half.
- Stubbable seams `_mt_host_budget_pid_cmdline` and `_mt_host_budget_pid_alive`
  exist so tests can drive the real detection mechanism without spawning builds.

## Edge cases and failure modes

- **Exit 4 is honest degradation, never a fake pass.** A missing
  `scripts/lib/host_session_safety.sh` (resolved via `$HOST_SAFETY_LIB`, then a
  sibling `../lib/` mirror, then `<repo>/scripts/lib/`) means the budget cannot
  be certified, so the answer is refusal.
- Sources nothing at load time beyond the host-safety lib; it writes no state.
  Registries are the caller's responsibility.
- `MT_HOST_BUDGET_BUILD_PGREP_PATTERN` is consumer-overridable; narrowing it
  silently disables the build-quiet guard.

## Related scripts

- [`multitrack_sessions.sh`](multitrack_sessions.md) — the primary caller.
- [`multitrack_balance.sh`](multitrack_balance.md) — decides WHICH route; this
  decides WHETHER at all.
- `scripts/lib/host_session_safety.sh` — the §12.6 arithmetic reused here.

## Last verified

2026-12-04 — exported function signatures, the five exit codes and the
carrier-exclusion rationale re-read from the working tree.
