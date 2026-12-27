# Relayed operator decisions, 2026-12-21 and 2026-12-22

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-27 |
| Last modified | 2026-12-27T00:00:00Z |
| Status | active; **relayed, not verbatim**; written retroactively from the sources below |

## Table of contents

- [2026-12-21](#2026-12-21)
- [2026-12-22](#2026-12-22)
- [Operator-only items open after these decisions](#operator-only-items-open-after-these-decisions)

**Sources:** the conductor's auto-memory decision notes of that day (outside the repository). Every entry is a decision the operator gave interactively and the conductor relayed; the operator's own
wording is not in this repository except where an entry says **verbatim**. Anything not provable from those sources is marked
`UNCONFIRMED:`. No credential, host login or account name is recorded here (§11.4.10, §11.4.303). This record was backfilled
on 2026-12-27 under Roadmap-Item `CON-PENDING-AUDIT-DOCS` because the decisions had lived only in auto-memory
(audit gap W3-03, §11.4.215, §11.4.66). Binding force is the operator's original answer, not this file.

## 2026-12-21

- CON-446, CON-516, CON-517: structural replacement; D1 bubblewrap mandatory; D2 sandbox base checks; D3 check acceptance = name plus full candidate head and tree id; D4 candidate check logs not published. After the round-3 NO-GO: fix N5, scope the class "check robustness against adversarial candidate content" out as `CON-PENDING-CON446-CHECK-ROBUSTNESS` (top priority under §11.4.302), land with follow-ups.
- CON-537: accept all fail-closed defaults O-1 A, O-2 B, O-3 A, O-4 A, O-6 A, O-7 A; a second cap of 3 review rounds granted (total 3 plus 3).
- Allocator: third cap of 3 rounds, then one more fix round after round 8, then one more for R9-1, R9-2, R9-3.
- Scanner: structural replacement with D1, D3, D4, D14, D15 as in the design; the D7 census is not authorised. Tag engine pass 1a: a narrow extra round (landed as #88).
- Order (about 15:12 and again 19:41 CET): stay focused on the V74 production release; too many gates and processes make cycles too long; make room for optimisation. Open decisions from the cycle-time analysis: round-cap default, H.4 important doc findings, D-3 propagation wrappers, gate retirements.

## 2026-12-22

- "Approve and accept everything" (02:07; scope: the CON-537 accept command only, NOT the QA file, huge-blockers file or rotations). Answers: §11.4.305 review one round granted; Codeberg removed (local stale remote); Phase 5 direct push for the engine release commit only; CON-650 PR #82 accepted as closing (the engine-write part is a follow-up).
- Allocator OUT of V74 (parked after round 10, first V75 item; a one-line operator confirmation is pending).
- 11:21 "we do": approve the frozen clone and `recent_work_validate` at commit `6f0bf4bd`; retest `TMPDIR` assumed `/tmp`. The retest was estimated at 8 to 10 hours (UNCONFIRMED).
- Order 14:15 CET: tell the operator as soon as V74 is released to production; keep docs, workable items, Issues, CONTINUATION and memory in sync. The tree is frozen for the retest; doc sync lands as ONE reviewed PR after the retest evidence is recorded.
- Order 21:46 CET: after V74 is fully released, STOP and wait for the operator's V75 materials; do no V75 work unprompted (allocator v3, cycle-time stream and the Phase 7 live loop are not wanted until then).

## Operator-only items open after these decisions

`docs/qa/release-evidence/huge_blockers.tsv` (see 2026-12-23), the QA approval file, and the rotations CON-498, CON-574 and CON-645.
