# CON-651 — Reopens history

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-09 |
| Last modified | 2026-12-15T16:00:00Z |
| Status | active |

**Item:** CON-651 — The tracker exporter drops the §11.4.44 revision header from the generated summaries (Type: Bug, Status: Reopened).

**Reopen count:** 1, derived from `item_history` rows with `event_type = 'Reopened'` in `docs/workable_items.db` (§11.4.55). This document restates those rows; the database is the source of truth.

## Reopen 1 — 2026-12-08

| Field | Value |
| --- | --- |
| History row | 1310 |
| By | AI |
| On | 2026-12-08T05:25:16Z (history row 1310, as accepted; the `Reopened-Details` body line in `docs/Issues.md` carries the §11.4.34 form 2026-12-08) |
| Reason | captured-evidence-contradicts |
| Evidence | `docs/qa/anchor_305_round5_2026-12-07/spotted_con651_recurrence_summary_header_dropped.txt` |
| Prior closure | `Fixed` on 2026-12-07 (history row 1253), evidence `docs/mission/v77/evidence/CON-651-closeable-measurement.txt` |
| Investigation after reopen | `root-cause-found-with-evidence` -> `root-cause-unconfirmed` (history row 1311) |

Note (2026-12-09, corrected 2026-12-15): on 2026-12-09 the `On:` value was normalised to the §11.4.34 `YYYY-MM-DD` form in the `docs/Issues.md` body line and, wrongly, also by editing history row 1310 in place (row 1360 records that edit). History rows are append-only, so on 2026-12-15 row 1310 was restored to its original value `2026-12-08T05:25:16Z` (read from commit 7d2677ed) and row 1361 records the restore. The body line keeps the `YYYY-MM-DD` form. This document is written by hand; no generator exists for it (owed, see `docs/qa/gates_main_7d2677ed_2026-12-09/README.md`).

Related finding (2026-12-09, gate sweep of main 7d2677ed, UNCONFIRMED as the same root cause): `docs/codegraph/Status_Summary.md` lost its `**Revision:**` / `**Last modified:**` lines in commit 318e1ec5 (metadata backfill), so `CM-STATUS-SUMMARY-REVISION-HEADER` fails and `scripts/testing/generate_status_summary.py --check` reports the file STALE.
