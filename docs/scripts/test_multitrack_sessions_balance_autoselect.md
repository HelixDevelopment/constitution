# test_multitrack_sessions_balance_autoselect.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [How to run](#how-to-run)
- [The three asserted behaviours](#the-three-asserted-behaviours)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Exit codes and evidence](#exit-codes-and-evidence)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.124 / §11.4.50 / §11.4.196
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/test_multitrack_sessions_balance_autoselect.sh`

## Overview

A wiring regression guard for
[`multitrack_sessions.sh`](multitrack_sessions.md)'s opt-in balance integration.

The finding it closes: `mt_balance_select` / `mark_spawn` / `mark_done` were
reachable **only** from the balancer's own test — never from a real spawn path and
never from a real caller. The balancer's own design explicitly includes
*proactive* (spawn-time) balance, so this was a genuine "should be wired, was not"
gap rather than a failover-only design choice.

There is **no RED_MODE switch** here; it is a straight wiring test with an explicit
no-op control.

## Prerequisites

- POSIX `sh`, `git`, `date`, `mktemp`, `diff`, `sed`, `grep`.
- The RB-05 mock `claude` (reused) plus scratch `MT_SESSIONS_DIR` and
  `MT_BALANCE_STATE_DIR`.
- Overrides: `MT_TEST_CONST_ROOT`, `MT_TEST_PROJECT_ROOT`.

## How to run

```text
sh test_multitrack_sessions_balance_autoselect.sh
```

## The three asserted behaviours

- **(A) opt-in, wired** — with `MT_BALANCE_AUTOSELECT=1` and no explicit
  `--alias`/`MT_WORKER_ALIAS`, a native operable route IS selected by
  `mt_balance_select` and used as the spawn alias; `mark_spawn`/`mark_done`
  bracket the worker lifetime, so inflight nets back to 0 afterwards.
- **(B) default-off, true no-op** — with `MT_BALANCE_AUTOSELECT` unset, the alias
  field is exactly what it was before the wiring existed (empty/ambient), proving
  zero behaviour change for every existing caller.
- **(C) caller wins** — an explicit `--alias`/`MT_WORKER_ALIAS` is never overridden,
  even with autoselect enabled.

## Edge cases and failure modes

- **Scope is native-tier routes ONLY** (a bare alias name). A `provider,model`
  route needs `ccr` invocation plumbing this spawner does not have; it is honestly
  left as a follow-up rather than invented.
- **(B) is the load-bearing compatibility assertion.** If it ever fails, every
  caller that never opted in changes behaviour.
- The battery runs three times (§11.4.50) and must be byte-identical after
  normalisation.

## Exit codes and evidence

Exit `0` iff FAIL == 0; results in `$EV/results.log`.

## Related scripts

- [`multitrack_sessions.sh`](multitrack_sessions.md) — the wiring site.
- [`multitrack_balance.sh`](multitrack_balance.md) — the selector.
- [`multitrack_alias_orchestrator.sh`](multitrack_alias_orchestrator.md) — uses its
  OWN independent `_next_available_alias`, entirely bypassing the balancer.

## Last verified

2026-12-04 — the three behaviours, the native-only scope and the reused mock path
re-read from the working tree.
