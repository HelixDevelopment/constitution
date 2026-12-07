# multitrack_device_lock.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Deadlock freedom (the load-bearing claim)](#deadlock-freedom-the-load-bearing-claim)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes](#exit-codes)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.119 / §11.4.176 / §11.4.116 / §11.4.147 / §11.4.10 / §11.4.6
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/multitrack_device_lock.sh`

## Overview

The **capability-aware device arbiter**: it hands out exclusive use of a shared,
scarce pool of test devices (D1/D2 Orange Pi boards plus future `nano_kvm`
devices) across N tracks that outnumber the M devices. A track leases devices
selected by required **capability**, not just identity — the nano_kvm track asks
for `nano_kvm`, the main track leases both boards for maximal coverage.

This is the §11.4.119 single-resource-owner partition for hardware, made
mechanical.

## Deadlock freedom (the load-bearing claim)

All four Coffman conditions are broken by construction:

- **hold-and-wait eliminated** — a multi-device acquire is all-or-nothing inside
  one critical section; no track ever holds a partial set while waiting.
- **circular wait eliminated** — acquire is NON-BLOCKING: it wins the whole set
  immediately or returns `EBUSY` at once. Callers retry at a higher level
  holding nothing.
- **no-preemption relaxed** by lease TTL + heartbeat + reap: a crashed holder's
  lease expires, so a dead track can never hold the pool hostage.
- The only lock held is a short bounded `flock -w` on the registry file, taken
  for the microsecond check-and-claim and released before any device work.

## Prerequisites

- `bash`, `awk`, `flock`, `date`, `mkdir`, `mv`.
- `config/multitrack/<host>.yaml` with `device_pool` + `lease_policy`, loaded
  through `multitrack_config.sh`'s `mt_load_pool`.

## Usage

```text
multitrack_device_lock.sh pool
multitrack_device_lock.sh status
multitrack_device_lock.sh acquire --track <id> \
      ( --device <id> | --devices <id,id> | --caps <c1,c2> [--count N]
        | --count N | --policy <name> ) [--ttl SEC] [--pid PID]
multitrack_device_lock.sh heartbeat --track <id> [--ttl SEC]
multitrack_device_lock.sh release   --track <id> [--device <id>]
multitrack_device_lock.sh reap
multitrack_device_lock.sh reconcile
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | ok |
| `2` | usage error |
| `3` | EBUSY — the requested set is not fully free (acquire all-or-nothing) |
| `4` | no device with the requested capability exists (not a transient busy) |
| `1` | internal error |

Distinguishing 3 from 4 matters: 3 is "retry later", 4 is "your capability
string is wrong and no amount of retrying will help".

## Edge cases and failure modes

- **`release` without `--device`** releases *all* devices held by that track —
  the right call on a clean shutdown and the wrong one if the track intends to
  keep flashing.
- Leases are ephemeral (tmpfs by default). A reboot drops every lease, which is
  correct: a lease has no meaning across a host reboot.
- State: `MT_LOCK_DIR` (default
  `${XDG_RUNTIME_DIR:-/tmp}/<project>/multitrack/devicelock`) holds
  `events.jsonl` (append-only ACQUIRE/RELEASE/HEARTBEAT/REAP/DENY),
  `leases.snapshot` (atomic temp+rename) and `registry.lock`.
- The arbiter only **coordinates** — it never flashes, never opens a serial port
  and never touches credentials.

## Related scripts

- [`multitrack_alias_orchestrator.sh`](multitrack_alias_orchestrator.md) —
  delegates device leasing here (`acquire-devices` / `release-devices` /
  `handoff`), never reimplements it.
- [`multitrack_claim.sh`](multitrack_claim.md) — the work-item analogue.
- [`multitrack_checkout_owner_lock.sh`](multitrack_checkout_owner_lock.md) — the
  checkout analogue.

## Last verified

2026-12-04 — dispatch, exit codes and the deadlock-freedom argument re-read from
the working tree.
