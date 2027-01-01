# Memory snapshot: project_operator_decisions_2026_12_21

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: operator-decisions-2026-12-21
description: "Operator decisions and orders of 2026-12-21 (CON-537, CON-446 scope-out, allocator extra rounds, scanner, cycle-time order)"
metadata:
  node_type: memory
  type: project
  originSessionId: 89fe8dad-b0af-4655-b79f-61fb502db585
  modified: 2026-12-22T10:22:37.031Z
```

2026-12-21 decisions (AskUserQuestion answers, genuine):
- CON-446/516/517: structural replacement; D1 bubblewrap mandatory; D2 sandbox base checks; D3 check acceptance = name + full candidate head/tree id; D4 candidate check logs not published. After round-3 NO-GO: fix N5, scope class "check robustness against adversarial candidate content" out as CON-PENDING-CON446-CHECK-ROBUSTNESS (top priority 11.4.302), land with follow-ups.
- CON-537: accept all fail-closed defaults O-1 A, O-2 B, O-3 A, O-4 A, O-6 A, O-7 A; second cap of 3 review rounds granted (total 3+3).
- Allocator: third cap of 3 rounds, then one more fix round after round 8, then (round 9 NO-GO) one more fix round for R9-1/R9-2/R9-3.
- Scanner: structural replacement, D1/D3/D4/D14/D15 as in design; D7 census not authorised.
- Tag engine pass 1a narrow extra round (landed #88).
- Latest order (~15:12 and repeated 19:41): stay focused on v74 production release; too many gates/processes make cycles too long; make room for optimizations. Cycle-time analysis: /mnt/DATA7TB/claude-tmp/reviews/cycle_time_analysis/report.md. Open operator decisions from it: round-cap default (fresh budget reversal), H.4 important doc findings, D-3 propagation wrappers, gate retirements.

2026-12-22 decisions (genuine): "approve and accept everything" (02:07; CON-537 accept command only; not QA file/huge_blockers/rotations). Answers: §11.4.305 review one round granted; Codeberg removed (local stale remote); Phase 5 direct push for the engine release commit only; CON-650 PR #82 accepted as closing (engine-write part = follow-up). Allocator out of v74 (parked after round 10, first v75 item; one-line operator confirm pending). 11:21 "we do" = approve frozen clone + recent_work_validate at 6f0bf4bd; retest TMPDIR=/tmp assumed. State: main 6f0bf4bd, all 8 upstreams current; serial tail running (release clone /mnt/DATA7TB/helix-work/release/const-6f0bf4bd); retest ~8-10h unconfirmed; operator-only: huge_blockers.tsv, QA approval file, CON-498/574/645 rotations.

**Why:** review rounds (~108 for 7 items) are the biggest time sink, not gates.
**How to apply:** prefer scope-out + follow-ups, no new gates without cited failure; safe wins before tag, rest after.

2026-12-22 later: main 2c9c09f5 (PR #98 CON-313 applier fix, PR #99 CON-262 aggregator COVERED-BY-MEMBERS/PARTIAL-COVERED); validation re-run at 2c9c09f5 pending, then full retest. User order 14:15: tell them as soon as V74 is released to production; and keep docs/workable items/Issues/CONTINUATION/memory in sync. Tree is frozen for the retest: doc sync lands as one reviewed PR only after the retest evidence is recorded (generated-docs-only rule), prepared meanwhile.
