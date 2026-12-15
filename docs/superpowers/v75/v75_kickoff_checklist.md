# V75 kickoff checklist — run the moment `helixconstitution-v74` is tagged

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-15 |
| Last modified | 2026-12-15T17:30:00Z |
| Status | draft — an ordered checklist; every step is a proposal until the operator accepts this package |
| Roadmap item | UNFILED - owed (V75 planning package) |

## Table of contents

- [Before you start](#before-you-start)
- [Ordered steps](#ordered-steps)
- [Operator decisions needed at kickoff](#operator-decisions-needed-at-kickoff)
- [Not part of v75](#not-part-of-v75)

## Before you start

- Confirm the tag exists on every upstream: `git ls-remote --tags <upstream> helixconstitution-v74`
  for each declared upstream (§11.4.299). If any upstream lacks it, stop: v74 is not delivered.
- Confirm the v74 Phase 7 LLM Catalog loop has run or has an operator decision. **Phase 7 is v74 work,
  not v75** (operator decision 2026-12-09).
- Read `docs/CONTINUATION.md` (latest revision) and the memory notes; refresh CONTINUATION if it is
  older than the tag (V75-I-020).
- Light load only while running the steps below (`nice -n 10`); no parallel heavy jobs (§12.6).

## Ordered steps

| # | Step | Command / action | Done when |
| --- | --- | --- | --- |
| 1 | **Id allocator first.** If it did not land in v74, land `vehicle/id-allocator-structural` through its review (structural replacement if round 5 is NO-GO). | review → PR → merge commit → read back | `scripts/workable-items/id_allocator.py` on `main` on every upstream |
| 2 | Reserve ids for this checklist's filings in one batch | `id_allocator.py reserve` (never type a number) | reservation refs exist |
| 3 | **Re-key / link ids.** Link every collision in `docs/findings/id_collisions_con_2021_2026.md` with duplicate-of or recurrence links. No renumbering. | tracker engine link commands | each collided id resolves both meanings |
| 4 | **File owed items.** File every `V75-I-NNN` row of [`v75_inputs_inventory.md`](v75_inputs_inventory.md) §2 through the allocator; record the planning label in the description for traceability | `workable-items add` with allocator ids | every row has a real id; this package updated with the mapping |
| 5 | Save the detached `wt-gates-base` commit `11034c69` to a named ref before any worktree cleanup (V75-I-010) | `git update-ref refs/heads/<name> 11034c69` after a check that it still exists | ref present locally and pushed |
| 6 | Map the v76/v77 risk rows and UNBUILT_PROMISES rows to tracker ids or fix commits | read-only mapping | every row has an id, a commit, or a filed item |
| 7 | **Branch cleanup per decisions.** Retire only vehicles whose unique commits are on `main` on every upstream (§11.4.288(B)(4)); leave the 332 merged remote branches alone (decision 2026-12-09 pm); keep `wt-pi-matrix`, `wt-pi-matrix2`, `wt-lumen` until their commits are preserved | per-branch `git rev-list --count <upstream>/main..<ref>` = 0 | no branch with unique commits deleted |
| 8 | Respawn or disposition every `wip(recovery)` vehicle (V75-I-009) | per vehicle | each reviewed or recorded with content preserved |
| 9 | Carry v74's open hardening ledger into v75's scope under existing ids (§11.4.230(F.4)(2)) | ledger join | every open entry present in v75 scope |
| 10 | Ask the operator the kickoff decisions below; record each answer (§11.4.66) | — | answers in the memory note and ledger |
| 11 | Accept epics; create specs from [`v75_speckit_seed.md`](v75_speckit_seed.md) in roadmap order | `/speckit-specify` with the real tracker id | one spec per accepted epic |
| 12 | Start Tier 0 of [`v75_candidate_roadmap.md`](v75_candidate_roadmap.md) | — | first QA build of v75 cut per §11.4.230(D.3) |

## Operator decisions needed at kickoff

1. v75 release class: production or pre-release train with PROVISIONAL labelling?
2. v75 release trigger (§11.4.230(F.2)): `per-ready-candidate`, `periodic`, or `whichever-first`?
3. Keep the 19 new-capability rows in v75 or move them (OQ-06)?
4. D20 and spend: is there a standing live-test window and budget for v75 (OQ-04)?
5. Disposition of the `Auto-commit` mechanism and the three 0-byte root files (OQ-07, OQ-08).
6. Not-applicable disposition for gates with no subject in this repository (OQ-05).
7. Rename or annotate `docs/mission/v75/` to avoid confusion with release v75 (V75-I-018).

## Not part of v75

- The Phase 7 LLM Catalog loop (v74).
- Any v74 tag-bar item: it must be closed or recorded before the v74 tag, not carried silently.
- Renumbering any existing id.
