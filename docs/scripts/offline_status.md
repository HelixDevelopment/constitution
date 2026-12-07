# offline_status.py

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
- [Exported surface](#exported-surface)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`offline_status.py` produces an **offline pending-change report**: it compares each workable item's current
content hash against the recorded hash in `issue_sync_map`, **with no network at all**.

It is the pre-commit hook's tool. A commit is the moment where "the mirror is now out of date" becomes a
fact worth knowing, and doing that check must not depend on a tracker being reachable — a hook that needs
the network is a hook that blocks commits on a flaky connection, which is how hooks get disabled.

An item is **pending** when either holds:

- it is **not mapped** on a recorded leg, or
- its **mapped hash differs** from the current content hash.

"Not mapped on a recorded leg" is the subtle one: an item mirrored to two hosts but only recorded for one is
pending for the other. Absence of a record is not absence of an obligation.

The report is **counts only**. Ids are listed **only when `--ids` is given** — a commit hook wants a number,
not a wall of item ids.

## Prerequisites

- `python3` and the standard-library `sqlite3`.
- A readable workable-items DB (default `docs/workable_items.db`).
- An existing `issue_sync_map` table; if the mirror has never run, every item is unmapped and therefore
  pending.
- **No network.**

## Usage examples

```bash
# counts only (the hook's normal use)
python3 scripts/issue_sync/offline_status.py

# list the pending item ids too
python3 scripts/issue_sync/offline_status.py --ids

# point at a specific DB
python3 scripts/issue_sync/offline_status.py --db docs/workable_items.db --ids
```

As a library:

```python
from issue_sync import offline_status as off
report = off.status(db_path, ids=False)
```

`UNCONFIRMED:` the CLI flag names (`--ids`, `--db`) are inferred from the module's documented
`status(db_path, ids=False, items=None)` signature and its "ids are listed only when `--ids` is given"
note; confirm the exact spellings with a `--help`-less source read before scripting them.

## Exported surface

| Name | Kind | Contract |
| --- | --- | --- |
| `status(db_path, ids=False, items=None)` | function | Returns the pending report. Counts only unless `ids=True`. `items` optionally restricts the population. |

## Exit codes

The module is primarily a library; `status(...)` returns a report. A CLI invocation follows the package's
three-valued convention:

| Code | Meaning |
| --- | --- |
| `0` | Report produced (including "nothing pending"). |
| `2` | Cannot determine — the DB or the sync map is unreadable. |

## Edge cases

- **The mirror has never run.** `issue_sync_map` may not exist, so **every** item is unmapped and therefore
  pending. That is correct: nothing has been mirrored yet.
- **An item mapped to one host but not another.** Pending for the missing leg — this is the case a naive
  "does a row exist for this item?" check would miss.
- **An item whose content changed since the last sync.** Pending (hash differs).
- **An unreadable DB.** Cannot determine (`2`); never reported as "nothing pending". An empty report and a
  failed read must not look the same.
- **No network.** The whole point — this runs offline.
- **`--ids` not given.** Counts only; the hook's output stays a number.
- **A stale `issue_sync_map` row for a deleted item.** The item is gone; whether it leaves a stale row is a
  cleanup concern for the sync, not a pending change here.

## Internal behaviour

1. Opens the DB (`store.open_db`).
2. Reads the items and computes each one's current content hash via `payload`.
3. Left-joins against `issue_sync_map` on the recorded legs.
4. Classifies each item: pending if unmapped on a leg, or if the recorded hash differs.
5. Returns counts (and ids when requested).

## Related scripts

**Imports** `payload.py` (canonical content hash) and `store.py` (DB access and the sync map).

**Used by** the pre-commit hook.

**Sibling**: `mode.py` (the other hook-oriented helper — the effective mode, decided by the real validator).

See also `docs/scripts/payload.md`, `docs/scripts/store.md` and `docs/scripts/mode.md`.

## Last verified

2026-12-04 — `python3 -c "import ast;ast.parse(open('scripts/issue_sync/offline_status.py').read())"` →
exit `0`. `python3 -c "import issue_sync.offline_status as o; print(callable(o.status))"` prints `True`.
