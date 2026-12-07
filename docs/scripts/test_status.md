# `test_status.py` — unit tests of the offline pending-change report

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:25:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Caller contract](#caller-contract)
- [Exit codes](#exit-codes)
- [Edge cases it pins](#edge-cases-it-pins)
- [Why it matters](#why-it-matters)
- [BLIND vs PASS](#blind-vs-pass)
- [Related documents](#related-documents)

## Overview

`scripts/issue_sync/tests/test_status.py` pins the contract of the pre-commit hook's data source: an item
never synced is pending, an item whose content hash moved is pending, a fully matched mirror is quiet, and
item ids are printed **only** when asked. A false "nothing pending" here would make the hook decorative.

## Caller contract

```
cd scripts && python3 -W ignore -m unittest discover -s issue_sync/tests -p 'test_status.py'
```

No options, no arguments; temporary DB files only, no network and no token.

## Exit codes

`unittest`'s own: `0` all pass, `1` otherwise.

## Edge cases it pins

- With no legs recorded at all, every item is pending — an empty map is not "in sync".
- `--ids` changes the *report*, never the count: a caller that reads only the count cannot accidentally start
  printing ids into a log.
- The status reads the map table without requiring it to exist yet: a fresh DB is pending, not an error.

## Why it matters

`offline_status` is the only part of the pipeline a pre-commit hook runs, and a hook runs without a token,
without a host and without patience. If it over-reported it would be disabled; if it under-reported it would
let the mirror drift.

## BLIND vs PASS

The report is counts plus an optional id list and an exit code of `1` when anything is pending. It cannot
report "cannot determine" — it never talks to a host, so the only failure mode it can express is a database
it cannot read, which raises.

## Related documents

`docs/scripts/offline_status.md`, `docs/scripts/store.md`, `Constitution.md` §11.4.300(E).
