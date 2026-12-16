# Jev calibration: owed items found in review round 1 (fresh budget) of `vehicle/jev-calib-adaptive`

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-16 |
| Last modified | 2026-12-16 |
| Status | active |
| Scope | `scripts/jev/jev-calibrate.sh`, `scripts/jev/jev-calibrate-schedule.sh` |

None of these has a tracker id. Each is `UNFILED - owed` and must be filed through the workable-items engine (never a
hand-minted id) before it is worked (§11.4.197, §11.4.302). Row numbers 5, 17, 19 and 23 refer to
`docs/jev/calibration_round3_findings.md`.

| # | Item | Severity | State | Evidence or reason |
| --- | --- | --- | --- | --- |
| P1 | **Threshold promotion violates the shadow-first rule (§11.4.285).** The recommended threshold of a question type is the first confidence bin whose OWN agreement is at or above the floor, and the type is promoted when `n_labeled >= MIN_SAMPLE` and a threshold exists, whatever the type's OVERALL agreement. Example from the reviewer: 1 row at confidence 0.55 that agrees plus 29 rows at 0.95 of which 15 agree: overall agreement 16/30 = 0.5333 against a floor of 0.90, yet the type is promoted (bin 0.55 holds 1/1 = 1.0). Pre-existing: it is in the round-2 code, not in a round-7 change. | CRITICAL | UNFILED - owed. Needs its own item. Not fixed in round 7 (the brief: fix only if trivial and safe; a correct fix changes the promotion rule and its tests, which is a design decision for the operator). | Reproduction recipe above; not run in round 7 (UNCONFIRMED by a run here, taken from the review). |
| 5 | Process-group id reuse after the leader exits (accepted residual) | Low | UNFILED - owed (accepted residual) | `docs/jev/calibration_round3_findings.md` row 5. |
| 17 | A signal sent to the whole group between forking a commit `mv` and its `trap '' INT TERM` can stop one rename (COMMIT INCOMPLETE, rc 3) | Low | UNFILED - owed (accepted residual) | Row 17. |
| 19 | The cap-reader probe uses fixed deadlines (5 s, 2 s), not scaled to load | Low | UNFILED - owed | Row 19. |
| 23 | The run clock is the wall clock, not a monotonic one | Low | UNFILED - owed (accepted residual) | Row 23. |
| P2 | **Scheduler fails open on an unreadable PSI / loadavg input, including the memory input that feeds the hard memory ceiling.** Round 9 made it visible (`psi-unreadable` / `loadavg-unreadable` in the log and on stdout, test T5u); the policy itself (fail-open vs fail-closed) is an operator decision (§11.4.66) and was NOT changed. | Important | UNFILED - owed. Operator decision pending. | `docs/findings/jev_scheduler_unreadable_psi_policy.md` (review round 3, finding 6.5). |
