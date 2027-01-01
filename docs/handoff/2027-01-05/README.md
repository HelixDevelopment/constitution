# Handoff 2027-01-05 — resume procedure for a fresh session (type just: `continue`)

Written 2027-01-01 (host time) because the conductor's subscription ends 2027-01-05. A clean clone of `HelixDevelopment/constitution` plus the prompt `continue` must resume all work from this directory and [`../../CONTINUATION.md`](../../CONTINUATION.md). Where git or the hosting platform disagrees with this text, they win (§11.4.6); every table below is a snapshot and must be re-read live first.

## 0. Read first, in this order

1. This file.
2. [`../../CONTINUATION.md`](../../CONTINUATION.md) (the note titled "REV 30", then REV 28 and REV 27 for the V74 recipe; the file's own header revision number is maintained by the bump tool and is not the same number).
3. [`WORK_LOG.md`](WORK_LOG.md) and [`DECISIONS.md`](DECISIONS.md) (chronological log of the 2026-12-31 to 2027-01-01 work).
4. [`memory_snapshot/`](memory_snapshot/README.md), especially the operator-decision notes (they hold the standing orders).
5. [`followup-register/REGISTER.md`](followup-register/REGISTER.md) (every `CON-PENDING-*` follow-up).
6. [`operator-decisions-batch2/QUESTIONS.md`](operator-decisions-batch2/QUESTIONS.md) (questions not yet put to the operator).

Local-only paths: scratch directories named in the logs and registers (for example rev-s11, rev3-s12, rev5-s7, rev6-s9, rev6-s11 and the other paths under `/home/milosvasic/.cache/helix-work/`) exist only on the conductor's host and do not exist in a clean clone; everything needed to resume is in this directory, in `../../CONTINUATION.md` or on the remotes.

## 1. Live re-check commands (run before trusting any number here)

```bash
git clone git@github.com:HelixDevelopment/constitution.git && cd constitution   # remote name: use `github` if you rename it
git ls-remote origin refs/heads/main                       # main tip
git ls-remote --tags origin 'helixconstitution-v74*'       # expect only -pre-1 and -pre-2 until the cut
gh pr list --repo HelixDevelopment/constitution --state open --limit 100 \
  --json number,title,headRefName,headRefOid,isDraft
git ls-remote origin 'refs/heads/preserve/*'               # preserved branches (see section 6)
git submodule update --init --recursive                    # 29 top-level + 5 nested = 34
scripts/sync/verify_upstream_parity.sh                     # exit 0 = every upstream at main
```

## 2. State of V74 at time of writing

- Remote `main` at time of writing: `af2055693368f76483110cb24ae0e61c503e8047` (merge of PR #215), read with `git ls-remote origin refs/heads/main` on 2027-01-01 (refreshed later that day) (agents' scratch clones call that remote `github`). It moves; re-read it.
- Tags: only `helixconstitution-v74-pre-1` and `helixconstitution-v74-pre-2` exist. `helixconstitution-v74` is **NOT tagged**. The cut is operator-only (section 4).
- Evidence on older heads (`b28c3ff1b`: recent-work validation VALIDATED items=57 pass=22 fail=0 PARTIAL-COVERED; guarded retest stopped early, early failures triaged) is **void** for the final head: any non-docs merge voids it. Re-run on the final head.
- Standing orders: after V74 is released STOP and wait for the operator's V75 materials; speed waves S1a to S14 continue after the tag (plan `docs/superpowers/plans/2026-12-30-speed-waves-post-v74.md`); tell the operator when V74 is released.

## 3. Ordered plan to the tag

1. Land the PRs still needed for the tag, one at a time, each only after a positive independent review (GO or GO-with-follow-ups; review on Opus at xhigh, §11.4.209), as merge commits (§11.4.297), then `scripts/sync/verify_upstream_parity.sh` (8 upstreams). State on 2027-01-01, refreshed later that day (re-read with `gh pr list`): MERGED #190 to #200, #202 to #208, #210, #215 (merge `af2055693`) and #216 (merge `b976324b2`); #196, #203 and #206 (merge `4af72ca22`) are among them. Still open: #213 (gate env allowlist; round 2 fixer running); the mutation-harness batches #209 (B1), #211 (B4: 12 of 14 rows fixed, rows M21 and G4 are dead), #212 (B3: 16 of 17, M27 dead) and #218 (B2: 13 of 13), all in review and all touching the same file, so they must land SEQUENTIALLY; #201 (custody waiver fallback only); docs-only #179 and #180, which wait for the retest evidence; this PR #217; and #214, which is closed unmerged once #217 lands. Speed PRs #181 to #189 land only AFTER the V74 tag. Hard stop after 3 review rounds without GO (standing order P4). Open decisions that gate some of these PRs are in section 5.
2. Custody: make both custody units and the mutation harness GREEN by real work before the tag (operator decision 2027-01-01, supersedes the waiver idea). Plan in section 7.
3. Recent-work validation on the FINAL head (§11.4.46): `scripts/testing/recent_work_validate.sh --write --timeout 900 --root <clone>`; confirm the artefact `tree_state` is a 16-hex hash (not `unknown`) and its head equals the clone HEAD. Use a fresh clone with `TMPDIR` and `FULL_SUITE_TMPDIR` on a volume with free space.
4. Preflight and gates on that clone: `scripts/run_full_suite.sh --preflight`; `scripts/release/lib/require_independent_digests.sh`; `scripts/run_full_suite.sh --verify-manifest` (in a throwaway clone, not combined with other flags); `scripts/badges/compute_badges.sh --check`; regenerate stale twins with `scripts/render/render-governance-twins.sh` in a throwaway clone if `cm_docs_composite_sync` fails.
5. Guarded full retest (long; launch from an operator shell, never `nohup`): `setsid bash -c 'trap - HUP; HEAVY_SUITE_ENTRY="bash scripts/run_full_suite.sh" HEAVY_SUITE_SLOTS=2 scripts/full_suite/run_full_suite_guarded.sh --include-heavy --jobs auto > <log> 2>&1'`. One run per log; keep the full log. About 1145 units. Triage every FAIL by the PR cycle (reproduce first, §11.4.292).
6. Record evidence: `bash scripts/release/release_all.sh --record-retest-evidence <log>`, then commit `docs/qa/release-evidence/retest-latest.json` in a docs-only PR. It needs a clean tree with HEAD equal to the log's head, so nothing may be committed between the retest and this step. If the suite exits 13 the engine writes `docs/qa/release-evidence/retest-topology-gaps.txt` and the changelog must list each gap.
7. Changelog: list the 36 done-claims as owed (17 Fixed Bugs + 1 Feature, 9 Ready-for-testing Bugs, 9 Completed Tasks) and the 142 undocumented scripts (follow-up `CON-PENDING-V74-KNOWN-REDS-N1`) as explicit pre-tag steps, unless custody work has closed them (see section 7).
8. **Operator-only:** cut command (section 4), then after the tag the operator manual-QA confirm (section 4). Never self-authorise either.

## 4. Operator-only items (names only, never values)

- Platform tokens, by variable name, in `~/api_keys.sh`: `GITHUB_TOKEN_PR_WRITE` or `GITHUB_TOKEN` or `GH_TOKEN` (GitHub), `GITLAB_TOKEN`, `M3W_GITEA_TOKEN`, `GITFLIC_TOKEN` (names only; details in `scripts/release` and `docs/qa/release-runbook.md`).
- Jev live checkout path and the fast-forward of the Jev live checkout (an earlier attempt was denied by auto mode; needs a fresh operator approval or the operator doing it).
- `claude auth login` / `MAIN_LLM_ALIAS`.
- CON-574 (credential rotation) and CON-645 (hook registration).
- Credential rotation: see the operator's private list.
- **Cut command** (operator authorisation required): `bash scripts/release/release_all.sh --production --qa-after-tag --yes --platforms "github gitlab m3w gitflic"`. Message the operator at tag time.
- **Manual-QA confirm command** (run by the operator from a terminal after the tag): `bash scripts/release/release_all.sh --confirm-manual-qa helixconstitution-v74 --reviewer <id> --what <text>`. It is the only writer of `docs/qa/release-evidence/engine-written-qa-approval.txt` with real `approved-by:` and `decision:` lines.
- V75 materials (after V74).
- Other open decisions, section 5.

## 5. Open operator decisions (not yet decided)

- Confirm the intended visibility of the two product repos (`llm_catalog` and `HelixDevelopment/terminator`); the plans record the target visibility: operator decision needed.
- CON-252: DECIDED (recorder extended for directory subjects; PR #208 merged, read live).
- `test_check_deps.sh` rm-guard shim question: DECIDED (PR #207 merged).
- `GENERATED_PATH_RE` allow-list widening to `CHANGELOG.html/.pdf/.docx`: PR #200 is MERGED (read live); nothing pending.
- About 125 GB of skipped clones and a 112 GB scratch item; the DATA7TB to DATA1TB move list (see [`storage_notes/`](storage_notes/INVENTORY.md)); tag date.
- #196 was granted a 5th round and is merged; #189 is parked after 6 rounds.

## 6. Preserved branches

**Updated (later on 2027-01-01).** The earlier "zero refs" statement is obsolete: `git ls-remote origin 'refs/heads/preserve/*'` returned **132** refs at that time, **142** after the bundle refs (full list, sha and name only: [`preservation/INVENTORY.md`](preservation/INVENTORY.md)). Priority refs: `preserve/task/v74-custody-b1` to `preserve/task/v74-custody-b6` (including `b2b`), `preserve/b7/merge-dry`, `preserve/task/v74-custody-unit2-followups`, `preserve/task/v74-tmpchain-n1`. Bundles of 4 deleted clones are under `/home/milosvasic/.cache/helix-work/storage/bundles/` (`3d238ae2`, `74ce2b36`, `ea8542ec`, `s_227234861411`, with `MANIFEST_SHA256.txt`); they are LOCAL ONLY; only the 10 heads listed in the FINAL STATE below were pushed from them. Re-run the command in section 1 to confirm.

**State update (later on 2027-01-01).** Superseded by the FINAL STATE below. Operator decisions of 2027-01-01 that still stand: custody for both units plus a green harness before the tag; CON-252 extends the recorder; tag within 2027-01-15. Follow-up CON-PENDING-V74-README-CONTINUATION-ROW-STALE (README row of CONTINUATION stale) was fixed by PR #215 (MERGED, read live); until it lands the README row of CONTINUATION may show an older revision.

**FINAL STATE (refreshed on 2027-01-01, host time; supersedes the updates above where they differ; every item was read from `gh` and `git` at that time).**

- `main` at `af2055693368f76483110cb24ae0e61c503e8047` (merge of PR #215), read live with `git ls-remote origin refs/heads/main`; it moves, re-read it.
- MERGED PRs (re-read live): #190 to #200, #202 to #208, #210, #215 and #216 (including #196, #203, #206 and #215).
- OPEN PRs: #213 (gate env allowlist fix; round 2 fixer running); mutation-harness batches #209 (B1), #211 (B4, 12 of 14 rows, M21 and G4 dead), #212 (B3, 16 of 17, M27 dead) and #218 (B2, 13 of 13), all in review, to land sequentially because they touch the same file; #201 (custody waiver FALLBACK only; the seam refuses waivers for a production tag); #179 (CONTINUATION note) and #180 (changelog fill), docs-only, land after the retest; #181 to #189 (speed waves, draft, land only AFTER the V74 tag; #189 is parked after 6 rounds); this handoff PR #217; #214 (earlier handoff draft) is closed unmerged once #217 lands.
- `helixconstitution-v74` is NOT tagged (only `-pre-1` and `-pre-2`). Cut and manual-QA confirmation are operator-only (section 4).
- Preserve refs: **142** `preserve/*` branches on `github` (132 earlier ones plus the 10 `preserve/bundle-74ce2b36-*` refs below; re-count with `git ls-remote origin 'refs/heads/preserve/*' | wc -l`; list in [`preservation/INVENTORY.md`](preservation/INVENTORY.md)).
- Bundle preservation is DONE (report: [`preservation/BUNDLE_PRESERVATION_REPORT.md`](preservation/BUNDLE_PRESERVATION_REPORT.md)). 1441 local bundles plus 818 bare-repo bundles were verified and fetched into a scratch clone; 1228 fetched (all 818 bare plus 410 of the 1441), 485 could not be fetched. The remaining 546 of the 1441 (1441 - 410 - 485) are UNKNOWN: the report does not account for them (not in the fetched count and not in the unfetchable count). The 10 constitution-descended heads that were not on any remote are now the refs `preserve/bundle-74ce2b36-<abbreviated head>`: `4adcc6b04` (CON-234 round 13, 27 unique commits, contains rounds 11 and 12), `dd095a3fb` (round 12), `fed933c09` (round 11), `c7b8f6995` (git identity guard round 6), `e7bf4d413` (round 5), `9a9e77a07` (git identity guard feature), `225bd2568` (guard PE-1/PE-5 + G1 round 3), `241b5d2fc` (timed bypass checks, ancestor of `225bd2568`), `37269925d` (pre-rebase WIP snapshot of pe-g1) and `3466086e6` (case-pattern alternation fix, ancestor of `37269925d`). Two PR merge-preview refs were recorded as superseded and not pushed.
- Honest limits of the bundle preservation: **3,678 unreachable heads belong to other repositories** (they share no history with this repository) and exist ONLY in the local bundles on the conductor's host, which are not on any remote; **485 bundles are unrecoverable** from the bundles alone because their prerequisite commits (345 distinct) exist in no reachable local repository; five of them are constitution-related (74ce2b36: 0037 manifest-sonarqube-r2, 0279 review_engine r3, and the rev_sync probes 0326, 0373 and 0400, as listed in the report). One archive (`74ce2b36/0011.fullrepo.tar.gz`, 3 commits of fix227_r9) was not opened.
- Operator-only items: tokens by variable name, the Jev live checkout fast-forward, `claude auth login` / `MAIN_LLM_ALIAS`, CON-574, CON-645, the cut command and the manual-QA confirm command (all in section 4), V75 materials, and the open decisions of section 5.
- Resume instruction: in a clean clone of `HelixDevelopment/constitution` type `continue`; read this file, then [`../../CONTINUATION.md`](../../CONTINUATION.md), then run the live re-check commands of section 1 before trusting any number here.

Other branches on `github` that look like preservation: `task/v74-jev-wp9-preserve`, `wip/preserve-20261115/agentlabel_r7`, `wip/preserve-20261115/issuerule_r7`, `wip/preserve-20261115/stash2_anchors_11_4_205_206`.

## 7. Custody batch plan B1 to B7

Goal: real regression guards (registered guard, RED/GREEN verdict pair, class-matched evidence) for the 36 new done-claims so the custody ratchet unit `scripts/custody/custody_sweep_mutation_test.sh` passes, recorded serially (the recorder is not parallel-safe). Status per the log (agent claims); the B1 to B6 branches are pushed as `preserve/task/v74-custody-b1` .. `-b6` (plus `b2b`), verify with `git ls-remote origin 'refs/heads/preserve/task/v74-custody-b*'`. Helper scripts that existed only locally are kept in [`tools/`](tools/) (`plan_custody_items.py`; `pr189_cand6.patch`, the PR #189 `GIT_OPTIONAL_LOCKS=0` follow-up patch). The old PR #196 round-4 patch is superseded because #196 has merged.

| Batch | Items | State at writing |
| --- | --- | --- |
| B1 | 7 items | all 7 guards ok, preserved as `preserve/task/v74-custody-b1` |
| B2 / B2b | CON-450, 171, 313, 176, 647, 009 done; CON-443 partial (was blocked by the ldc sandbox `/home` defect; PR #206 is MERGED, so this may be unblocked: re-check); CON-539 NO-RED, moved to In progress (decision D3) | pushed as preserve ref `preserve/task/v74-custody-b2` and `b2b` (not only local) |
| B3 | CON-008, 271, 399, 496 ok; CON-252 was blocked (recorder could not fingerprint an added image directory); PR #208 is MERGED (read live), so re-check; CON-624 evidence-only (decision D2: SQL insert after schema apply) | pushed as preserve ref `preserve/task/v74-custody-b3` (not only local) |
| B4 | CON-158, 402, 653 ok; CON-046, 096, 638 NO-RED (move to In progress via the engine, D3); CON-653 whole-tree census still FAILs on main (49 unscrubbed) | pushed as preserve ref `preserve/task/v74-custody-b4` (not only local) |
| B5 | CON-446, 516, 517 ok (sandbox BLIND when `TMPDIR` is under `/home`; fixed by PR #206) | pushed as preserve ref `preserve/task/v74-custody-b5` (not only local) |
| B6 | state at writing unknown | preserve ref `preserve/task/v74-custody-b6` |
| B7 | no batch record; a dry merge note is at `WORK_LOG.md` line 106 (table unions only; needs 6 guides + 9 README rows + 1 manifest row for con158, then recording). Re-derive with [`tools/plan_custody_items.py`](tools/plan_custody_items.py) (read-only query of the workable-items DB) and the custody sweep output | none |

Custody schema apply (adds `evidence_closures`, schema v2) is idempotent. Unit 1 failed only in 2 REAL-TREE checks (pass=107 fail=2) at the time. Fallback drafted: PR #201 (waiver W-v74-01); the gate honestly refuses it (placeholder ids) and the release seam refuses waivers and known-failures for a production tag, so it is a fallback only.

## 8. Mutation-harness plan

63 of 211 rows of `tests/test_run_full_suite_mutations.sh` are dead (stale anchors). Operator decision 2027-01-01: make the harness GREEN by real work before the tag. Proposed replacement rows are in [`mutharness/proposed_rows.tsv`](mutharness/proposed_rows.tsv); registers: `CON-PENDING-V74-MUTATION-HARNESS-STALE-ANCHORS`, `CON-PENDING-V74-J14-INERT`. Method: repair each dead row against a unique anchor in the current source, prove RED (mutant caught) and GREEN, review, land (PR #188 handles the mkfix baseline).

## 9. Follow-up register

[`followup-register/REGISTER.md`](followup-register/REGISTER.md) lists every `CON-PENDING-*` placeholder and where it came from; [`followup-register/S11-FINDINGS.md`](followup-register/S11-FINDINGS.md) holds the S11 findings. Register them as real items via the reporting directive when the engine allows.

## 10. Other project plans preserved here

- [`llm-catalog-plan/`](llm-catalog-plan/STATE.md): LLM Catalog plan; `REQ-RESCAN.md` (CRITICAL: existence re-check plus SMB move detection on every scan).
- [`helix-terminator-plan/`](helix-terminator-plan/STATE.md): Helix Terminator plan; `REQ-TERMIUS-PARITY.md` (CRITICAL: production-ready, better UX than Termius) and `REQ-QA-MEDIA.md` (screenshots and full videos of all clients and flows).
- [`storage_notes/`](storage_notes/INVENTORY.md): storage inventory and cleanup log (read-only analysis; nothing deleted by it).

## 11. Standing constraints

No force-push of any kind (§11.4.113), fast-forward only, merge commits for PRs (§11.4.297), push to all upstreams and read back (§11.4.299); every change through a PR; independent review before merge (Opus xhigh, §11.4.209); no stash; never print environment values or secrets (names only, §11.4.10); no `env`/`export`/`printenv`; low host load (`nice -n 15`); heavy steps launched with `setsid`, not `nohup`; no CI/CD; English only; never touch the operator's live checkout `/home/milosvasic/Projects/constitution` from an agent without instruction; the conductor delegates work to subagents; never self-authorise the release cut.

## 12. Honest boundaries

Everything marked "agent" in the logs is an agent claim, not verified here. The scrub: one gitleaks hit and one secret-pattern value were redacted, email addresses were masked, files over 1 MB were skipped (none found). Research files of the two side projects are copied as-is (they are plans, not shipped code).

## 13. File index

- [`DECISIONS.md`](DECISIONS.md)
- [`preservation/INVENTORY.md`](preservation/INVENTORY.md)
- [`preservation/BUNDLE_PRESERVATION_REPORT.md`](preservation/BUNDLE_PRESERVATION_REPORT.md)
- [`followup-register/REGISTER.md`](followup-register/REGISTER.md)
- [`followup-register/S11-FINDINGS.md`](followup-register/S11-FINDINGS.md)
- [`helix-terminator-plan/ADR-DRAFTS.md`](helix-terminator-plan/ADR-DRAFTS.md)
- [`helix-terminator-plan/CATALOGUE-DRAFT.md`](helix-terminator-plan/CATALOGUE-DRAFT.md)
- [`helix-terminator-plan/GAPS.md`](helix-terminator-plan/GAPS.md)
- [`helix-terminator-plan/OPEN-QUESTIONS.md`](helix-terminator-plan/OPEN-QUESTIONS.md)
- [`helix-terminator-plan/PLAN.md`](helix-terminator-plan/PLAN.md)
- [`helix-terminator-plan/REQ-QA-MEDIA.md`](helix-terminator-plan/REQ-QA-MEDIA.md)
- [`helix-terminator-plan/REQ-TERMIUS-PARITY.md`](helix-terminator-plan/REQ-TERMIUS-PARITY.md)
- [`helix-terminator-plan/RESEARCH2.md`](helix-terminator-plan/RESEARCH2.md)
- [`helix-terminator-plan/RESEARCH3-SSH-LANDSCAPE.md`](helix-terminator-plan/RESEARCH3-SSH-LANDSCAPE.md)
- [`helix-terminator-plan/RESEARCH4-CONTROL-PLANE.md`](helix-terminator-plan/RESEARCH4-CONTROL-PLANE.md)
- [`helix-terminator-plan/RESEARCH5-FLUTTER-TERMINAL.md`](helix-terminator-plan/RESEARCH5-FLUTTER-TERMINAL.md)
- [`helix-terminator-plan/RESEARCH_DEDICATED.md`](helix-terminator-plan/RESEARCH_DEDICATED.md)
- [`helix-terminator-plan/RESEARCH.md`](helix-terminator-plan/RESEARCH.md)
- [`helix-terminator-plan/RESEARCH_SSH_PLATFORM.md`](helix-terminator-plan/RESEARCH_SSH_PLATFORM.md)
- [`helix-terminator-plan/STATE.md`](helix-terminator-plan/STATE.md)
- [`llm-catalog-plan/GAPS.md`](llm-catalog-plan/GAPS.md)
- [`llm-catalog-plan/OPEN-QUESTIONS.md`](llm-catalog-plan/OPEN-QUESTIONS.md)
- [`llm-catalog-plan/PLAN.md`](llm-catalog-plan/PLAN.md)
- [`llm-catalog-plan/REQ-RESCAN.md`](llm-catalog-plan/REQ-RESCAN.md)
- [`llm-catalog-plan/RESEARCH2.md`](llm-catalog-plan/RESEARCH2.md)
- [`llm-catalog-plan/RESEARCH3-SMB-IDENTITY.md`](llm-catalog-plan/RESEARCH3-SMB-IDENTITY.md)
- [`llm-catalog-plan/RESEARCH6-METADATA-PROVIDERS.md`](llm-catalog-plan/RESEARCH6-METADATA-PROVIDERS.md)
- [`llm-catalog-plan/RESEARCH_DEDICATED.md`](llm-catalog-plan/RESEARCH_DEDICATED.md)
- [`llm-catalog-plan/RESEARCH.md`](llm-catalog-plan/RESEARCH.md)
- [`llm-catalog-plan/RESEARCH_MOVIE_CATALOG.md`](llm-catalog-plan/RESEARCH_MOVIE_CATALOG.md)
- [`llm-catalog-plan/STATE.md`](llm-catalog-plan/STATE.md)
- [`llm-catalog-plan/TESTPLAN-RESCAN.md`](llm-catalog-plan/TESTPLAN-RESCAN.md)
- [`memory_snapshot/feedback_all_work_by_agents.md`](memory_snapshot/feedback_all_work_by_agents.md)
- [`memory_snapshot/feedback_review_loop_speed.md`](memory_snapshot/feedback_review_loop_speed.md)
- [`memory_snapshot/feedback_use_lumen_codegraph_always.md`](memory_snapshot/feedback_use_lumen_codegraph_always.md)
- [`memory_snapshot/MEMORY.md`](memory_snapshot/MEMORY.md)
- [`memory_snapshot/project_autonomy_order_2026_11_11_night.md`](memory_snapshot/project_autonomy_order_2026_11_11_night.md)
- [`memory_snapshot/project_final_cleanslate_order_2026_11_12.md`](memory_snapshot/project_final_cleanslate_order_2026_11_12.md)
- [`memory_snapshot/project_helix_terminator_qa_media_2026_12_31.md`](memory_snapshot/project_helix_terminator_qa_media_2026_12_31.md)
- [`memory_snapshot/project_helix_termius_parity_2026_12_31.md`](memory_snapshot/project_helix_termius_parity_2026_12_31.md)
- [`memory_snapshot/project_jev_activation_decisions_2026_12_01.md`](memory_snapshot/project_jev_activation_decisions_2026_12_01.md)
- [`memory_snapshot/project_llc_rescan_requirement_2026_12_31.md`](memory_snapshot/project_llc_rescan_requirement_2026_12_31.md)
- [`memory_snapshot/project_operator_decision_2026_11_16_release_then_qa.md`](memory_snapshot/project_operator_decision_2026_11_16_release_then_qa.md)
- [`memory_snapshot/project_operator_decision_2026_11_17_merge_all.md`](memory_snapshot/project_operator_decision_2026_11_17_merge_all.md)
- [`memory_snapshot/project_operator_decision_2026_12_20_release_when_qa_ready.md`](memory_snapshot/project_operator_decision_2026_12_20_release_when_qa_ready.md)
- [`memory_snapshot/project_operator_decisions_2026_11_02.md`](memory_snapshot/project_operator_decisions_2026_11_02.md)
- [`memory_snapshot/project_operator_decisions_2026_11_11.md`](memory_snapshot/project_operator_decisions_2026_11_11.md)
- [`memory_snapshot/project_operator_decisions_2026_11_12_evening.md`](memory_snapshot/project_operator_decisions_2026_11_12_evening.md)
- [`memory_snapshot/project_operator_decisions_2026_11_12_night.md`](memory_snapshot/project_operator_decisions_2026_11_12_night.md)
- [`memory_snapshot/project_operator_decisions_2026_11_13.md`](memory_snapshot/project_operator_decisions_2026_11_13.md)
- [`memory_snapshot/project_operator_decisions_2026_11_14.md`](memory_snapshot/project_operator_decisions_2026_11_14.md)
- [`memory_snapshot/project_operator_decisions_2026_11_15.md`](memory_snapshot/project_operator_decisions_2026_11_15.md)
- [`memory_snapshot/project_operator_decisions_2026_11_16.md`](memory_snapshot/project_operator_decisions_2026_11_16.md)
- [`memory_snapshot/project_operator_decisions_2026_11_16_night.md`](memory_snapshot/project_operator_decisions_2026_11_16_night.md)
- [`memory_snapshot/project_operator_decisions_2026_11_17_evening.md`](memory_snapshot/project_operator_decisions_2026_11_17_evening.md)
- [`memory_snapshot/project_operator_decisions_2026_11_17_late.md`](memory_snapshot/project_operator_decisions_2026_11_17_late.md)
- [`memory_snapshot/project_operator_decisions_2026_11_17.md`](memory_snapshot/project_operator_decisions_2026_11_17.md)
- [`memory_snapshot/project_operator_decisions_2026_11_17_night.md`](memory_snapshot/project_operator_decisions_2026_11_17_night.md)
- [`memory_snapshot/project_operator_decisions_2026_12_08.md`](memory_snapshot/project_operator_decisions_2026_12_08.md)
- [`memory_snapshot/project_operator_decisions_2026_12_09.md`](memory_snapshot/project_operator_decisions_2026_12_09.md)
- [`memory_snapshot/project_operator_decisions_2026_12_09_pm.md`](memory_snapshot/project_operator_decisions_2026_12_09_pm.md)
- [`memory_snapshot/project_operator_decisions_2026_12_16.md`](memory_snapshot/project_operator_decisions_2026_12_16.md)
- [`memory_snapshot/project_operator_decisions_2026_12_16_night.md`](memory_snapshot/project_operator_decisions_2026_12_16_night.md)
- [`memory_snapshot/project_operator_decisions_2026_12_18.md`](memory_snapshot/project_operator_decisions_2026_12_18.md)
- [`memory_snapshot/project_operator_decisions_2026_12_20.md`](memory_snapshot/project_operator_decisions_2026_12_20.md)
- [`memory_snapshot/project_operator_decisions_2026_12_20_pm.md`](memory_snapshot/project_operator_decisions_2026_12_20_pm.md)
- [`memory_snapshot/project_operator_decisions_2026_12_21.md`](memory_snapshot/project_operator_decisions_2026_12_21.md)
- [`memory_snapshot/project_operator_decisions_2026_12_23.md`](memory_snapshot/project_operator_decisions_2026_12_23.md)
- [`memory_snapshot/project_operator_decisions_2026_12_24.md`](memory_snapshot/project_operator_decisions_2026_12_24.md)
- [`memory_snapshot/project_operator_decisions_2026_12_29.md`](memory_snapshot/project_operator_decisions_2026_12_29.md)
- [`memory_snapshot/project_operator_decisions_2026_12_31.md`](memory_snapshot/project_operator_decisions_2026_12_31.md)
- [`memory_snapshot/project_order_sync_all_upstreams_2026_11_12.md`](memory_snapshot/project_order_sync_all_upstreams_2026_11_12.md)
- [`memory_snapshot/project_session_state_2026_11_05.md`](memory_snapshot/project_session_state_2026_11_05.md)
- [`memory_snapshot/project_session_state_2026_12_02.md`](memory_snapshot/project_session_state_2026_12_02.md)
- [`memory_snapshot/project_session_state_2026_12_09_night.md`](memory_snapshot/project_session_state_2026_12_09_night.md)
- [`memory_snapshot/project_session_state_2026_12_30.md`](memory_snapshot/project_session_state_2026_12_30.md)
- [`memory_snapshot/project_session_state_2026_12_31.md`](memory_snapshot/project_session_state_2026_12_31.md)
- [`memory_snapshot/project_stop_after_v74.md`](memory_snapshot/project_stop_after_v74.md)
- [`memory_snapshot/project_subscription_end_2027_01_05.md`](memory_snapshot/project_subscription_end_2027_01_05.md)
- [`memory_snapshot/README.md`](memory_snapshot/README.md)
- [`mutharness/proposed_rows.tsv`](mutharness/proposed_rows.tsv)
- [`operator-decisions-batch2/QUESTIONS.md`](operator-decisions-batch2/QUESTIONS.md)
- [`storage_notes/CLEANUP_LOG.md`](storage_notes/CLEANUP_LOG.md)
- [`storage_notes/INVENTORY.md`](storage_notes/INVENTORY.md)
- [`WORK_LOG.md`](WORK_LOG.md)
