# multitrack_claim.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes](#exit-codes)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.176(A) / §11.4.147 / §11.4.116 / §11.4.58 / §11.4.119 / §9.2
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/multitrack_claim.sh`

## Overview

The **exactly-once work-ITEM claim registry** for parallel tracks: it guarantees
that a workable item (any stable id — `ATM-NNN`, `JIRA-123`, a logical work
group) is assigned to at most ONE track at a time, so two tracks can never both
grab the same item and duplicate or clobber each other's work (§9.2).

`claim <item> <track>` is **check-and-claim inside one `flock` critical
section**: it succeeds when the item is free, is idempotent when the SAME track
re-claims it (refreshes the TTL, exit 0), and is refused with exit 3 when a
DIFFERENT track holds it. Two tracks racing produce exactly one winner and one
clean `EBUSY`.

This is the work-item analogue of the device lock. The third resource class —
the track CHECKOUT — has its own lock,
[`multitrack_checkout_owner_lock.sh`](multitrack_checkout_owner_lock.md).

## Prerequisites

- `bash`, `awk`, `flock`, `date`, `mkdir`, `mv`.
- A writable state dir (`MT_WS_STATE`, default `<repo>/.ws_state`). Tests point
  it at a temp copy so the real one is never touched.

## Usage

```text
multitrack_claim.sh claim   <item-id> <track> [--ttl SEC] [--pid PID]
multitrack_claim.sh release <item-id> [--track <id>]
multitrack_claim.sh owner   <item-id>
multitrack_claim.sh status
multitrack_claim.sh reconcile    # rebuild the snapshot from the JSONL
multitrack_claim.sh reap
multitrack_claim.sh help
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | ok (claim won, refreshed, released, or a successful read) |
| `2` | usage error |
| `3` | `claim`: EBUSY, the item is held by ANOTHER track. `owner`: NOT-CLAIMED, nobody holds it |
| `5` | malformed item id or track (e.g. a tab or empty value) |
| `1` | internal error |

Note that `owner` returning 3 does **not** mean failure in the same sense as
`claim` returning 3 — it means "no holder". Read the subcommand, not just the
code.

## Edge cases and failure modes

- **TTL reap is the crash escape** (§11.4.147): a claim carries an expiry
  (`MT_CLAIM_TTL`, default 86400 s), and every locked operation drops expired
  claims first, so a crashed track can never hold an item hostage. A very short
  TTL is a testing tool and a production hazard at the same time.
- **`release` without `--track`** releases unconditionally — any caller can free
  any item. That is intentional for operator repair and dangerous for an
  automated caller.
- **The snapshot is derived, the JSONL is the truth.** If the snapshot is lost
  or suspected stale, `reconcile` replays the append-only
  `.ws_state/claims.jsonl` and atomically rewrites `claims.snapshot`. Nothing in
  the JSONL is ever rewritten.
- State files: `.ws_state/claims.jsonl`, `claims.snapshot`, `claims.lock`;
  snapshot row shape `<item_id>|<track>|<pid>|<acquired_ts>|<expires_ts>`.

## Related scripts

- [`multitrack_device_lock.sh`](multitrack_device_lock.md) — the device analogue.
- [`multitrack_checkout_owner_lock.sh`](multitrack_checkout_owner_lock.md) — the
  checkout analogue.
- [`multitrack_build.sh`](multitrack_build.md) — the build-queue sibling.
- [`multitrack.sh`](multitrack.md) — the entry point.

## Last verified

2026-12-04 — subcommand dispatch, TTL default and exit codes re-read from the
working tree.
