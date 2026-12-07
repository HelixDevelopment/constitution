# multitrack_balance.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Caller contract](#caller-contract)
- [Route encoding (the part callers get wrong)](#route-encoding-the-part-callers-get-wrong)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.196 / §11.4.50 / §11.4.107(10) / §11.4.116 / §11.4.10
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/multitrack_balance.sh`

## Overview

A **sourced library, not a CLI** — the caller-side route policy for the worker
pool. The spawner takes a first-class auth selector and hardcodes no alias; this
file decides WHICH route each spawn uses.

Two capabilities, both required:

- **REUSE** — the same route may back many workers (provider routes are stateless
  per request; one native account can back several tracks). Reuse is just several
  spawns passing the same route.
- **PROACTIVE BALANCE** — spread tracks across the live-operable route set up
  front (least-loaded at spawn time), not merely fail over after a rate limit.

Priority is **native tier first**, then least-loaded *within* the reached tier.
"Native first" is by route KIND, never by a literal alias name.

## Caller contract

```text
. /path/to/multitrack_balance.sh
route=$(mt_balance_select) && echo "spawn onto: $route"
mt_balance_mark_spawn "$route" "$pid"
mt_balance_mark_done  "$route" "$pid"
mt_balance_mark_fail  "$route" rate-limit
```

Exported: `mt_balance_select`, `mt_balance_mark_spawn`, `mt_balance_mark_done`,
`mt_balance_mark_fail`, `mt_balance_mark_ok`, `mt_balance_operable_set`,
`mt_provider_operability_probe`.

Exit codes from `mt_balance_select`: `0` a route printed · `2` empty operable set
· `5` every candidate excluded or dropped (park per §11.4.101 — a bounded
non-result, never a hang).

## Route encoding (the part callers get wrong)

- native route = the bare alias name, e.g. `claude2`
- provider route = `<provider>,<model>`, e.g. `opencode,big-pickle`
- operable-set line = `kind<TAB>route`

A caller holding only bare routes may use the documented kind heuristic: a route
containing a comma is a provider route. That is a determination from the
encoding, not a guess.

## Edge cases and failure modes

- **`select` is a pure function** of (inflight registry + operable set): no
  network, no `claude`, no `ccr`. Determinism is what makes it provable against a
  mock registry. The ONE network-touching function is
  `mt_provider_operability_probe`, a separate bounded sweep that only *writes*
  the operable cache.
- **A dropped route is re-eligible only after `mt_balance_mark_ok` or a fresh
  probe.** `MT_BALANCE_DROP_THRESHOLD` (default 3 consecutive fails) is the
  drop trigger — lowering it churns routes, raising it keeps a dead route in
  rotation.
- `mt_balance_select` prints exactly one line on success. Any extra output means
  a caller polluted the pure path.
- The probe sends `ccr` a DUMMY `x-api-key`; `ccr` injects the real provider key
  server-side, so no provider secret is handled here (§11.4.10).
- State: `MT_BALANCE_STATE_DIR` with `events.jsonl`, `routes/<safe>.json`,
  `operable.cache` (`MT_BALANCE_CACHE_TTL`, default 120 s).

## Related scripts

- [`multitrack_sessions.sh`](multitrack_sessions.md) — the consumer that sets
  `MT_WORKER_ALIAS` to the selected route.
- [`multitrack_host_budget.sh`](multitrack_host_budget.md) — the WHETHER guard;
  it runs first.
- [`multitrack_fallback_monitor.sh`](multitrack_fallback_monitor.md) — calls
  `mark_fail` on a headless rate-limit signature.

## Last verified

2026-12-04 — exported function list, route encoding and select's exit codes
re-read from the working tree.
