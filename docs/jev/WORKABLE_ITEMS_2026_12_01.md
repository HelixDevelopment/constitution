# Jev activation — workable items (J-01..J-08)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-03 |
| Last modified | 2026-12-04T16:17:32Z |
| Status | active |
Revision 2 · 2026-12-02 · status: active · source: [MASTER_TODO](MASTER_TODO.md)

These items were created in the SQLite database `docs/workable_items.db` by `scripts/reporting/report_item.sh` (section 11.4.202) with `--no-sync --no-tracker`. The derived Issues/Fixed documents and the external trackers were NOT regenerated (no trackers are configured in `.helix/reporting.yaml`); run the project's workable-items export to refresh the derived documents. Related: [troubleshooting](troubleshooting.md), [user manual](user-manual.md).

| MASTER_TODO row | Item id | Type | Title | State |
| --- | --- | --- | --- | --- |
| J-01 | CON-600 | Bug | Jev ranking placed TypeSafe last | Queued in DB; toolkit code in working tree, review pending (MASTER_TODO: DONE, awaiting review) |
| J-02 | CON-601 | Bug | Gate lacks error classification, cascade and cooldown | Queued in DB; code in toolkit working tree (hotfix J-09 STOPPED at review round 5 NO-GO, operator decision owed) |
| J-03 | CON-602 | Feature | Calibration-sample log with state_text and criteria | Queued in DB; gate sample log written, calibrator consumer verified (MASTER_TODO: see J-04) |
| J-04 | CON-603 | Feature | Calibrator consumer and systemd user timers | Queued in DB; MASTER_TODO PARTIAL: code verified, timers NOT installed (`--apply` after review) |
| J-05 | CON-604 | Feature | Status banner, periodic line, change alerts, daily report, credits | Queued in DB; MASTER_TODO DONE incl. follow-ups F1-F4; hooks and report timer not installed |
| J-06 | CON-605 | Bug | Running local decide-* profile not detected | Queued in DB; MASTER_TODO detection and placement DONE; host-tier cause of instances 0 UNCONFIRMED |
| J-07 | CON-606 | Task | Live test harness for the Jev activation | Queued in DB; MASTER_TODO DONE-pending-rerun (`tests/jev_live`) |
| J-08 | CON-607 | Task | Jev documentation and workable items | Queued in DB; MASTER_TODO DONE-pending-final-sync |

Each item carries the structured description (what, scope, reproduction, acceptance) written by the engine; acceptance for every item requires machine evidence on a clean deployment and an independent review (sections 11.4.209, 11.4.289). Root causes: RC1 (J-02), RC2 (J-01, J-02), RC3 (J-03, J-04), RC4 (J-05), RC5 (J-06).


Gaps (2026-12-02): every row above is still `Queued` in `docs/workable_items.db`; no status was changed without evidence (reviews are pending). MASTER_TODO items J-09..J-14, U-01, S-01 and U-02 have no database item yet.
