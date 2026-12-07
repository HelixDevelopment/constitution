# wi_query.py — read-only query layer over the workable-items SQLite database

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:36:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The read layer the charts engine draws from. It knows only the **column names** of the documented
workable-items schema contract — the same contract the Go `workable-items report` subcommand consumes
— and no project-specific data at all. Exposing the contract in two independent implementations is
deliberate: a schema change that breaks one is caught by the other disagreeing.

Every function returns real rows **plus the total row count it drew from**, so a generator can cite
the population each figure came from instead of asserting a shape. There is no fabricated-data path:
an empty result is an empty list, never a synthetic filler row.

## Prerequisites

Python 3 standard library (`sqlite3` only) and a `workable_items.db` conforming to the documented
schema. The database is opened read-only (`file:…?mode=ro`), so a mis-pointed path cannot mutate it.

## Usage examples

```python
import wi_query
total = wi_query.total_items(db)                  # population for every percentage
for row in wi_query.status_distribution(db):
    ...
open_vs_closed = wi_query.open_vs_closed(db)      # splits on TERMINAL_STATUSES
events = wi_query.history_event_summary(db)
if not wi_query.has_closure_history(db):
    ...                                           # burndown has no data: say so
```

## Edge cases

**`TERMINAL_STATUSES` is the closed set, spelled out.** The four terminal statuses are the
`(→ Fixed.md)` ones; "open" is any non-terminal status. Hard-coding the vocabulary here rather than
guessing with a `LIKE '%Fixed%'` pattern is what keeps a status that merely *contains* the word from
counting as closed.

**Read-only is enforced by the connection URI, not by discipline.** `_connect_ro()` opens with
`mode=ro`, so an accidental `INSERT` fails at the driver rather than being caught in review.

**An absent `item_history` closure signal is data, not an error.** `has_closure_history()` answers a
yes/no question the burndown chart needs; the caller is expected to emit an honest `PENDING_DATA`
placeholder when it is false.

**The count is always returned with the rows.** `_group_count()` executes the grouped query and a
separate total, so the caller can print "N of M" without a second round trip that might race.

## Internal behaviour

`_connect_ro()` builds the read-only URI; the distribution helpers (`status_distribution`,
`type_distribution`, `severity_distribution`) delegate to `_group_count()` with different label
expressions; `open_vs_closed()` partitions on `TERMINAL_STATUSES`; `history_event_summary()` and
`has_closure_history()` read the history table. Nothing writes, and no function caches — each call
sees the database as it is now.

## Related scripts

`generate_charts.py` (the only in-tree caller) · `validators/validate_charts.py` ·
`scripts/workable-items/cmd/workable-items/db.go` (the sibling Go implementation of the same schema
contract) · `docs/research/charts_engine_bg004/P0_catalogue_and_tools.md` §2 (the schema).

## Last verified

2026-10-30.
