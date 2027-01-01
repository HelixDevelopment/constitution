# Memory snapshot: project_operator_decisions_2026_11_16

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: operator-decisions-2026-11-16
description: "Operator decisions of 2026-11-16: non-main ref retirement classes A/B/C approved, class D parked"
metadata:
  node_type: memory
  type: project
```

- Ref audit (28 non-main refs; report scratch /mnt/DATA1TB/claude-work/scratch/refaudit_288_UMPl/out/, refs.tsv sha256 fa38a49d…): operator approved retiring class A (4 fully merged), class B (remedy_const_r1..r6, local_review-gate; content on main by patch-id) and class C (codeberg gitenv-r4, squash-landed 3281d92e), each AFTER bundling every ref per mirror and with ls-remote read-back.
- Class D (16 refs with work not on main: atm1217-replace/r3..r9, census-followups, evidence-con017, agentlabel_r7, issuerule_r7, stash2_anchors, held_precheck-gate, atm1041-v4-r7, ownership-wave2-r2): PARKED for v73.5, listed as gaps in changelog, one tracked item each later; HELD snapshot 4b138149 needs a sensitive-content check first.

**Why:** §11.4.288 clause (B)(4)/(C.7)(4) retirement. **How to apply:** retire only A/B/C with bundles; never delete class D refs.

## Later 2026-11-16 (AskUserQuestion batches 2 and 3, 14:0x CET)
- Release class: v73.4 as PROVISIONAL pre-release when queue drains (confirmed).
- Landing mode: SWITCH TO PR DELIVERY (§11.4.297) for this repo. Merger = author agent ("You do all PRs reviews and merging into main for main repo and all Submodules fully recursively"); reviewer account requested = milos85vasic only (author account too: GitHub may refuse self-review request, flag/UNCONFIRMED). Needs tracked pr-mode config file by recorded decision; PRs #7/#8 were merged by operator before this.
- Long runs: CON-046 three screens and CON-409 mutation run IN PARALLEL (watch load limits).
- Waiver gate: keep strictest (NFKC + UTS#39 skeleton), stop and ask if false refusals.
- Gitleaks: approved pinned+checksummed install under /mnt/DATA1TB, finish scan of held_precheck-gate/atm1041 refs (paths/classes only).
- CON-383 undecided pairs: keep both, link related, review later.

- Batch 3 (PR delivery config, 2026-11-16 ~14:40): "All PRs are ALWAYS created, reviewed and merged by YOU and assigned to main repo owner's account / nick" (author agent does all; assignee = owner account; reviewer-list problem answered this way, self-review refusal still reported per (D)); merge window: No window; CON-424 gate fix: both (exclude declared config by path + root-level default); extra config keys kept.

## Later answers 2026-11-16 (17:31 and 19:5x, genuine)
- PR config: merge window numeric 24h (staleness report only); amend §11.4.297 for author-only reviewer list case (needs own §11.4.209 review); allow-list extra config keys.
- ATM-2191 ref: retire (archive bundle to /mnt/DATA7TB first, delete on both GitHub repos).
- Waiver: authoriser [EMAIL] is the operator; record with tracked item, 30 days.
- Release: include vasic-digital GitHub release leg; allow forge.sh to enable releases on Codeberg (settings change).
- Gitverse UNVERIFIED-COMMIT: BLOCK the cut until fixed.
- Retest: default tier then --include-heavy with --allow-topology-gaps.
- 28 Ready-for-testing items without scheduler entry: schedule real jobs.
- Replace refs: always flag, no accept-list.
- Jev: amend stale §11.4.291 note + carriers in the Jev landing (own review); accept never-expiring start intent subject to reviewer judgement.
- CON-423: wait for round-5 review (no switch yet). Parked refs: file one tracked v73.5 item each (dedupe first).
