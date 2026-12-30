# QA evidence — index

**Revision:** 36
**Last modified:** 2026-12-30T00:00:00Z

Index of every Markdown document under `docs/qa/`. This file exists so that no document below is
an orphan: `README.md` links a directory, and a directory link resolves to its `README.md`
(§11.4.212 — no document may be unreachable from the README). Titles are each document's own
H1, read from the file itself; nothing here is invented.

Captured QA and review evidence: verification runs, review rounds, mutant tables and per-run logs.

**382 documents.** (counting rule: `git ls-tree -r --name-only HEAD -- docs/qa | grep -c '\.md$'` — every
`.md` under `docs/qa/`, including the per-directory `README.md` files; of these, 129 are such README.md
files, leaving 253 content documents. 2026-12-20 (merge of `main` `468662c4` into `task/v74-bar-reconcile`): re-measured on the merged index with `git ls-files docs/qa | grep -c '\.md$'` (382) and `| grep -c '/README\.md$'` (129); `main` alone held 381 / 129, and the branch adds `v74_manual_release_notes_step.md` (+1); a count taken before the conflict was resolved read 384 / 131 because unmerged paths are listed twice, and that figure is not used. 2026-12-18 (merge of `main` `289c137b` into `vehicle/gates-main-structural`): +1 for `con653_round3/README.md` (main side), 381 / 129. 2026-12-17 (merge of `main` `403ec24d` into `vehicle/gates-main-structural`): re-measured with the rule
above on the merged index (380 `.md` / 128 README.md); the records of both branches follow. Vehicle records:
2026-12-15 (review r2 of `vehicle/gates-main`, F8): re-measured with the rule above on the vehicle merge commit `6f216480`: 379 `.md` files, 128 of them paths ending `/README.md`; the +2 are `gates_main_7d2677ed_2026-12-09/README.md` and its `sweep/CLASSIFICATION.md`, both orphans until this entry; control needles: `gates_main_7d2677ed_2026-12-09/README.md` counted 1, a fabricated name counted 0. 2026-12-15 (review r3 of `vehicle/gates-main`): re-measured with the rule above on vehicle commit `31035b53`: 379 `.md` files, 128 of them paths ending `/README.md`. Round 3 adds no `.md` file: its evidence is `.txt` logs under `gates_main_7d2677ed_2026-12-09/red/r3/` and `green/r3/`, linked from that directory's README (revision 5). Control needles: `gates_main_7d2677ed_2026-12-09/README.md` counted 1, a fabricated name counted 0. 2026-12-16 (review r4 of `vehicle/gates-main`): re-measured with the rule above on the staged evidence commit (the index, `git ls-files`): 379 `.md` files, 128 of them paths ending `/README.md`. Round 4 adds no `.md` file: its evidence is `.txt` logs under `gates_main_7d2677ed_2026-12-09/red/r4/` and `green/r4/`, linked from that directory's README (revision 6). Control needles: `gates_main_7d2677ed_2026-12-09/README.md` counted 1, a fabricated name counted 0. The `Last modified` value of revision 26 (`2026-12-15T23:59:00Z`) was later than its commit and is replaced.
Main records:
2026-12-17 (merge of `main` `a420d8c7` into the doc-links branch):
re-measured with the rule above on the merged tree (378 `.md` / 127 README.md). The two records below are the
earlier per-branch measurements. 2026-12-15 (CON-2022 review round 4, branch `task/retest-evidence-head-length`): re-measured with the rule above; commit `4f1b441b` and `github/main` `839ba8a9` each held 376 `.md` files, 126 of them paths ending `/README.md` (this index included), so the 367 stated here was 9 low on `main` already; +1 for `con2022_retest_head_review_r4_2026_12_15/README.md` gives 377 / 127; control needles: `v74_manual_qa_catalogue.md` counted 1, a fabricated name counted 0. Doc-links branch record (2026-12-09 doc-links round 3: +1, the follow-ups list below). 2026-12-09 (doc-links round 2): re-measured on the tree of commit
`6582df3e` with the rule above, 375 `.md` / 126 README.md; the 367 / 124 stated before were stale; control
needle: a fabricated name counted 0. 2026-12-09 (v74 pre-release integration merge of main `a0766483` and
the skill-frontmatter vehicle): re-measured with the rule above on the merged tree; main held 366 `.md` / 124
README.md (the 365 stated here was 1 low after the third-party register merge), the vehicle adds
`skill_frontmatter_structural_scope_note.md`; control needles: that file counted 1, a fabricated name counted 0.
The vehicle side had stated 333 / 104 against its own older tree. 2026-12-09: +1 for `anchor_305_round3_2026-12-09/README.md` (the tree of
commit `48a65047` held 364 `.md` files and 122 README.md files; control needles: the round-2 README counted 1, a
fabricated name counted 0; 123 README.md files with this one). 2026-12-09: +1 for `anchor_305_round2_2026-12-08/README.md` (the tree of
commit `45550003` held 363 `.md` files and 121 README.md files, measured with the rule above; control needles: the
structural-round README counted 1, a fabricated name counted 0). 2026-12-08: +1 for `anchor_305_structural_2026-12-08/README.md`. Re-measured 2026-12-08 with the `anchor_305_round5_2026-12-07/`
addition (one `README.md`): the tree of commit `4403d5b2` already held 361 `.md` files and 119 README.md
files, so the 332 / 104 previously stated here were stale by 29 / 15 before this change; control needles of the
measurement: a known file counted 1, a fabricated name counted 0.)

- [Claim-vs-reality ledger (section 11.4.266)](claim_reality_ledger.md)
- [Context efficiency WP1: generated L1 index, L2 cards and gate — evidence (CON-PENDING-CTXOPT-WP1; the document count above was not re-measured for this link)](ctx_wp1/README.md)
- [Context efficiency WP2: generated L0 core and footprint gate — evidence (CON-PENDING-CTXOPT-WP2)](ctx_wp2/README.md)
- [Context efficiency WP3: allow-list router — evidence (CON-PENDING-CTXOPT-WP3-ALLOWLIST)](ctx_wp3_allowlist/README.md)
- [Context efficiency WP4: context delivery hook, per-class blocking, ledger — evidence (CON-PENDING-CTXOPT-WP4)](ctx_wp4/README.md)
- [Context efficiency WP5b: evidence](ctx_wp5b/README.md)
- [Context efficiency WP7: skill surface gate — evidence (CON-PENDING-CTXOPT-WP7)](ctx_wp7/README.md)
- [Secret-scanner false-PASS cluster (v74): reproduction, class inventory, results](scanner_cluster_2026_12_20/README.md)
- [Class inventory: work-tree compare of a failed write (CON-537 forward fix)](sync_upstreams_2026_12_18_con537/class_inventory.md)
- [Scope note — SKILL.md frontmatter fix, structural item (round-5 re-scope)](skill_frontmatter_structural_scope_note.md)
- [Mandated-artefact audit, 2026-12-05 (section 11.4.227 — existence, wiring and freshness of every mandated artefact; CON-671)](mandated_artefact_audit_2026-12-05/AUDIT.md)
- [Auto-commit pin review, 2026-10-31](auto_commit_pin_review_2026_10_31.md)
- [Escape-ratchet baseline — the evidence for the one operator decision (CON-629 / CON-642)](escape_ratchet_baseline_decision.md)
- [Release readiness — helixconstitution-v73.5 (next tag)](release-readiness.md)
- [Release runbook](release-runbook.md)
- [v74 manual QA catalogue and result form (section 11.4.185)](v74_manual_qa_catalogue.md)
- [v74 manual release-notes step (DRAFT, replaces CON-641 for the v74 tag)](v74_manual_release_notes_step.md)
- [Independent review, full-suite fix vehicle, round 8 (sections 11.4.142 / 11.4.209)](review_cgs8_round8_2026_11_11.md)
- [Independent review: vehicle/fix235 (CON-235, CON-236)](review_fix235_2026_11_11.md)
- [Independent §11.4.142 / §11.4.209 review: fsfix6 bundle (round 6 of CON-146 / CON-147 / CON-158)](review_fsfix6_round6_2026_11_11.md)
- [Independent §11.4.142 / §11.4.209 review: fu_a bundle (follow-ups CON-159, CON-160, CON-161, CON-162)](review_fu_a_2026_11_11.md)
- [Independent review: follow-up bundle fu_b (CON-184, CON-185, CON-183, CON-102 M6 partial)](review_fu_b_2026_11_11.md)
- [Independent review: follow-up bundle fu_c (CON-186..CON-191) on main fc57ad0c](review_fu_c_2026_11_11.md)
- [Independent review: v73.4 release-prep vehicle (`vehicle/rel734`, `ec58c0ae`)](review_rel734c_2026_11_11.md)

## `anchor_305_round3_2026-12-07/`

- [§11.4.305 round 3 — lifecycle path inventory and the contribution-branch retirement test](anchor_305_round3_2026-12-07/README.md)

## `anchor_305_round5_2026-12-07/`

- [§11.4.305 round 5 — structural fix: one register row per fix, the unreadable end, an expiry for every row, and a reviewed-digest lock](anchor_305_round5_2026-12-07/README.md)

## `anchor_305_structural_2026-12-08/`

- [§11.4.305 structural re-scope — compact block as canonical excerpts, one pin set over every state, two machines](anchor_305_structural_2026-12-08/README.md)

## `anchor_305_round2_2026-12-08/`

- [§11.4.305 second structural round — review findings F1-F14 fixed: fork-pin justification, revert commits, a machine-read transition table, review-bound digests and whole-sentence excerpts](anchor_305_round2_2026-12-08/README.md)

## `anchor_305_round3_2026-12-09/`

- [§11.4.305 third structural round — round-2 findings R2-1 to R2-9 fixed: an unconditional release digest seam, consequence-bound transition rules, and text fixes](anchor_305_round3_2026-12-09/README.md)

## `gates_main_7d2677ed_2026-12-09/`

- [Gates failing on `main` 7d2677ed — root causes, fixes and evidence (2026-12-09)](gates_main_7d2677ed_2026-12-09/README.md)
- [Full gate sweep on main 7d2677ed: what failed and why](gates_main_7d2677ed_2026-12-09/sweep/CLASSIFICATION.md)

## `con2022_retest_head_review_r4_2026_12_15/`

- [CON-2022 review round 4 follow-ups — record-mode anchoring, HEAD guards, merge with `main`](con2022_retest_head_review_r4_2026_12_15/README.md)

## `bug-audit-2026-12-03/`

- [Verification evidence — nine long-lived Bug items audited in the 2026-12-03 overnight cycle](bug-audit-2026-12-03/VERIFICATION.md)

## `retest-partial-2026-12-04/`

- [Partial §11.4.40 retest — stopped deliberately, and why](retest-partial-2026-12-04/VERIFICATION.md)

## `repro-gate-unset-2026-12-04/`

- [Verification evidence — six Bug items closed with reproduction_state UNSET](repro-gate-unset-2026-12-04/VERIFICATION.md)

## `stack_conflict_audit_2026_12_05/`

- [Agent / extension / tooling stack conflict audit — read-only adversarial audit, 16 findings + 6 cleared (CON-653)](stack_conflict_audit_2026_12_05/AUDIT.md)

## `con_timeout_hang_2026_12_06/`

- [A `timeout 90` wrapper that ran 14,295 seconds (3h 58m)](con_timeout_hang_2026_12_06/README.md)

## `index_lane_2026_12_07/`

- [CON-212 evidence — 2026-12-06T15:28:59Z host anton](index_lane_2026_12_07/con212/README.md)

## `fastcycle_consumer_section_con487_con488_2026_12_07/`

- [Fastcycle consumer section — CON-487 and CON-488 evidence](fastcycle_consumer_section_con487_con488_2026_12_07/README.md)

## `docs_lane_2026_12_06/`

- [SPECKIT004 mermaid assets: how mmd-08 and mmd-09 were produced (CON-252)](docs_lane_2026_12_06/con252_mermaid_assets.md)
- [docs-lane run record 2026-12-06: check.sh output and the twelve killed mutants](docs_lane_2026_12_06/run.txt)

## `con-270/`

- [CON-270 verification evidence](con-270/VERIFICATION.md)

## `con-582/`

- [CON-582 reproduction, 2026-12-04](con-582/REPRODUCTION_2026_12_04.md)

## `con-615/`

- [CON-615 verification — §12.9 the DISK axis of §12](con-615/VERIFICATION.md)

## `con-636/`

- [CON-636 — codegraph suite entries SKIP-with-closed-reason when topology is absent](con-636/VERIFICATION.md)

## `con-637/`

- [CON-637 — mcpro1 read-only runner re-derived for codegraph upstream 1.6.4](con-637/VERIFICATION.md)

## `con030_review/`

- [CON-030 vehicle report](con030_review/con030_author_report_r1.md)
- [CON-030 fix round 2: author report](con030_review/con030_author_report_r2.md)
- [CON-030 round 4: author report (structural round, review r3 H1 to H6)](con030_review/con030_author_report_r4.md)
- [CON-030 round 5: author report (review r4 K1 to K12, M1 to M6)](con030_review/con030_author_report_r5.md)
- [CON-030 root cause (read-only investigation, 11.4.102 / 11.4.292)](con030_review/con030_rootcause_r0.md)
- [Independent review: CON-030 vehicle (round 1 of max 5)](con030_review/review_con030_r1.md)
- [CON-030 independent review, round 2 (section 11.4.209 / 11.4.142)](con030_review/review_con030_r2.md)
- [CON-030 independent review, round 3 (section 11.4.209 / 11.4.142)](con030_review/review_con030_r3.md)
- [CON-030 independent review, round 4 (section 11.4.209 / 11.4.142)](con030_review/review_con030_r4.md)
- [CON-030 independent review, round 5 (section 11.4.142 / 11.4.209)](con030_review/review_con030_r5.md)
- [CON-030 independent review, round 6 (sections 11.4.142 / 11.4.209 / 11.4.194(6))](con030_review/review_con030_r6.md)
- [CON-030 independent review, round 7 (sections 11.4.142 / 11.4.209 / 11.4.194(6))](con030_review/review_con030_r7.md)
- [CON-030 independent review, round 8 (sections 11.4.142 / 11.4.209 / 11.4.194(6))](con030_review/review_con030_r8.md)

## `con031_excluded_review/`

- [CON-031 full-suite excluded list: investigation (2026-11-05)](con031_excluded_review/excluded_analysis.md)
- [CON-031 excluded list: plan (2026-11-05)](con031_excluded_review/excluded_plan.md)
- [CON-031 excluded-list vehicle: independent review, round 1 of at most 5](con031_excluded_review/review_con031_excluded_r1.md)

## `con033_review/`

- [Independent review: vehicle/con033 (CON-033), round 2 of at most 5](con033_review/review_con033_r2.md)
- [Independent review: vehicle/con033 (CON-033), round 3 of at most 5 (delta review)](con033_review/review_con033_r3.md)
- [Independent review: vehicle/con033 (CON-033), review round 7 (structural round past R_max, operator decision 2026-11-11)](con033_review/review_con033_r7.md)

## `con046_review/`

- [Independent review: vehicle/con046 (CM-SUBMODULE-PIN-NOT-DOWNGRADED)](con046_review/review_con046.md)
- [Independent re-review, round 2: vehicle/con046 (CM-SUBMODULE-PIN-NOT-DOWNGRADED)](con046_review/review_con046_r2.md)
- [Independent re-review, CON-046 round 3 (vehicle/con046)](con046_review/review_con046_r3.md)
- [Independent re-review, CON-046 round 4 (structural), vehicle/con046](con046_review/review_con046_r4.md)
- [CON-046 review, round 5 of 5 (final round of the 11.4.276(G) budget): vehicle/con046](con046_review/review_con046_r5.md)
- [CON-046 review, round 6 of 6 (operator-extended budget; R_max reached): vehicle/con046 at 349f9a12](con046_review/review_con046_r6.md)
- [CON-046 review, structural round CON-108 (round 1 of a fresh budget; 7th review overall): uncommitted working tree](con046_review/review_con046_r7.md)
- [Independent review: CON-046 round 8 (CON-146), CM-SUBMODULE-PIN-NOT-DOWNGRADED](con046_review/review_con046_r8.md)

## `con046_review/r11_runs/screen3_diagnosis/`

- [**`con046_review/r11_runs/screen3_diagnosis/`** — CON-046 round 11: why screen 3 failed (2026-11-13)](con046_review/r11_runs/screen3_diagnosis/README.md)

## `con046_review/r12_runs/`

- [**`con046_review/r12_runs/`** — CON-046 round 12: fixer evidence](con046_review/r12_runs/README.md)

## `con046_review/r13_runs/`

- [**`con046_review/r13_runs/`** — CON-046 round 13: fixer evidence](con046_review/r13_runs/README.md)

## `con046_review/r14_runs/`

- [CON-046 round 14: erratum to the round-13 evidence (append-only)](con046_review/r14_runs/ERRATUM_r13.md)
- [**`con046_review/r14_runs/`** — CON-046 round 14: fixer evidence](con046_review/r14_runs/README.md)

## `con047_probe_corpora/`

- [Independent review: vehicle/census-safe (cb31e32..dbe1b65)](con047_probe_corpora/review_census_safe.md)
- [Independent re-review, round 2: vehicle/census-safe (head bc788b7)](con047_probe_corpora/review_census_safe_r2.md)
- [Independent re-review, round 3: vehicle/census-safe (head 2e5f352)](con047_probe_corpora/review_census_safe_r3.md)

## `con117_writer_default/`

- [**`con117_writer_default/`** — CON-211 evidence: writer default patch set follows the registry default](con117_writer_default/README.md)

## `con227_234_2026_11_11/round10/`

- [CON-234 class, round 10: RELEASE_ENV_KEEP refuses what ssh sends, the locale grammar, the missing proofs added](con227_234_2026_11_11/round10/threat_model.md)

## `con227_234_2026_11_11/round11/`

- [**`con227_234_2026_11_11/round11/`** — CON-234 round 11 (structural): network children get a fixed allow-list](con227_234_2026_11_11/round11/README.md)
- [CON-234 round 11: mutant table](con227_234_2026_11_11/round11/mutants.md)
- [Independent review: fix227 vehicle (CON-234), round 10](con227_234_2026_11_11/round11/review_fix227_r10.md)
- [Spawn-site inventory, round 11 (R10-1): every command position of the release scripts, by class](con227_234_2026_11_11/round11/spawn_sites.md)
- [CON-234 class, round 11: one spawn wrapper for every network child, the SendEnv reader removed](con227_234_2026_11_11/round11/threat_model.md)

## `con227_234_2026_11_11/round12/`

- [**`con227_234_2026_11_11/round12/`** — CON-234 round 12 (structural): the network-spawn gate becomes default-deny by syntax](con227_234_2026_11_11/round12/README.md)
- [Class inventory of the network-spawn gate, round 12](con227_234_2026_11_11/round12/class_inventory.md)
- [Mutants of round 12](con227_234_2026_11_11/round12/mutants.md)
- [Spawn-site inventory, round 12: every program the release scripts run, by gate class](con227_234_2026_11_11/round12/spawn_sites.md)
- [CON-234 class, round 12: the network-spawn gate becomes default-deny by syntax](con227_234_2026_11_11/round12/threat_model.md)

## `con227_234_2026_11_11/round13/`

- [**`con227_234_2026_11_11/round13/`** — CON-234 round 13 (structural): the network-spawn gate becomes a byte pin plus a positive-shape analyser](con227_234_2026_11_11/round13/README.md)
- [Class inventory of the network-spawn gate, round 13](con227_234_2026_11_11/round13/class_inventory.md)
- [CON-234 round 13: the mutants of the network-spawn gate](con227_234_2026_11_11/round13/mutants.md)
- [CON-234 class, round 13: the network-spawn gate as a byte pin plus a positive-shape analyser](con227_234_2026_11_11/round13/threat_model.md)

## `con227_234_2026_11_11/round13/b2_investigation/`

- [B2 investigation (2026-11-14): commands](con227_234_2026_11_11/round13/b2_investigation/commands.md)

## `con227_234_2026_11_11/round14/`

- [**`con227_234_2026_11_11/round14/`** — CON-234 round 14 (structural): C43 made deterministic, the manifest made true, a landing gate](con227_234_2026_11_11/round14/README.md)
- [Follow-up draft: K8 N2 accepts the loop-guard mutant B2 under a soft descriptor limit of 1024](con227_234_2026_11_11/round14/followup_k8_n2_nofile.md)

## `con227_234_2026_11_11/round4/`

- [CON-234 class, round 4 (structural): threat model, design and census](con227_234_2026_11_11/round4/threat_model.md)

## `con227_234_2026_11_11/round5/`

- [Incident J7: an unscoped `pkill` in the round-4 fixer's session](con227_234_2026_11_11/round5/incident_j7.md)
- [CON-234 class, round 5 (structural): threat model, design and census](con227_234_2026_11_11/round5/threat_model.md)

## `con227_234_2026_11_11/round6/`

- [CON-234 class, round 6 (structural): channel census, threat model and design](con227_234_2026_11_11/round6/threat_model.md)

## `con227_234_2026_11_11/round7/`

- [CON-234 class, round 7 (structural): child environments built positively](con227_234_2026_11_11/round7/threat_model.md)

## `con227_234_2026_11_11/round8/`

- [CON-234 class, round 8 (structural): exact allow-list with value checks, closed descriptors, no re-exec loop](con227_234_2026_11_11/round8/threat_model.md)

## `con227_234_2026_11_11/round9/`

- [CON-234 class, round 9: every inheritable descriptor closed, RELEASE_ENV_KEEP bounded, the missing tests added](con227_234_2026_11_11/round9/threat_model.md)

## `con402_fallout_r2/`

- [**`con402_fallout_r2/`** — CON-402 audit fallout, round 2: evidence](con402_fallout_r2/README.md)
- [CON-402 audit fallout, round 2: follow-up items and honest boundaries](con402_fallout_r2/followups.md)

## `con402_fallout_r3/`

- [**`con402_fallout_r3/`** — CON-402 audit fallout, round 3: evidence](con402_fallout_r3/README.md)
- [CON-402 audit fallout, round 3: follow-up items and honest boundaries](con402_fallout_r3/followups.md)

## `con402_fallout_r4/`

- [**`con402_fallout_r4/`** — CON-402 audit fallout, round 4: evidence](con402_fallout_r4/README.md)
- [CON-402 audit fallout, round 4: follow-up items and honest boundaries](con402_fallout_r4/followups.md)

## `con402_fallout_r5/`

- [**`con402_fallout_r5/`** — CON-402 audit fallout, round 5: evidence](con402_fallout_r5/README.md)
- [CON-402 audit fallout, round 5: follow-up items and honest boundaries](con402_fallout_r5/followups.md)

## `con402_fallout_r5/landing_main_e5db4a1c/`

- [**`con402_fallout_r5/landing_main_e5db4a1c/`** — CON-402 fallout round 5: landing merge with main e5db4a1c (PROVISIONAL)](con402_fallout_r5/landing_main_e5db4a1c/README.md)

## `drift_seam_2026_11_16/`

- [**`drift_seam_2026_11_16/`** — Drift seam, tripwire T4 and scanner e2e topology fix (2026-11-16)](drift_seam_2026_11_16/README.md)
- [Follow-ups proposed by the drift-seam fix (2026-11-16)](drift_seam_2026_11_16/followups.md)

## `engine_created_at_2026_11_13/`

- [**`engine_created_at_2026_11_13/`** — CON-339 evidence: the engine keeps `items.created_at`, and `restore-created-at` repairs rows it rewrote](engine_created_at_2026_11_13/README.md)

## `engine_created_at_2026_11_13/round2/`

- [**`engine_created_at_2026_11_13/round2/`** — Engine created_at vehicle, round 2 (CON-339)](engine_created_at_2026_11_13/round2/README.md)
- [Class inventory, round 2 (CON-339, restore-created-at)](engine_created_at_2026_11_13/round2/class_inventory.md)
- [Follow-up register, round 2 (drafts of tracked items)](engine_created_at_2026_11_13/round2/follow_up_register.md)

## `engine_created_at_2026_11_13/round3/`

- [**`engine_created_at_2026_11_13/round3/`** — Engine created_at vehicle, round 3 (CON-339)](engine_created_at_2026_11_13/round3/README.md)

## `engine_created_at_2026_11_13/round4/`

- [**`engine_created_at_2026_11_13/round4/`** — Engine created_at vehicle, round 4 (CON-339)](engine_created_at_2026_11_13/round4/README.md)

## `engine_idgrammar_2026_11_16/`

- [**`engine_idgrammar_2026_11_16/`** — Evidence: workable-items id grammar (CON-456), 2026-11-16](engine_idgrammar_2026_11_16/README.md)

## `engine_idgrammar_2026_11_17/`

- [**`engine_idgrammar_2026_11_17/`** — Evidence: workable-items whole-item round trip (CON-456, round 2), 2026-11-17](engine_idgrammar_2026_11_17/README.md)
- [`newly_refused_d3fa_heading_raw_after_move_Issues_lines_5836_5850.md` (no H1)](engine_idgrammar_2026_11_17/newly_refused_d3fa_heading_raw_after_move_Issues_lines_5836_5850.md)

## `engine_idgrammar_2026_11_17/landing_main_68af5edb/`

- [**`engine_idgrammar_2026_11_17/landing_main_68af5edb/`** — CON-456 round 6 (PR #18, head 41f7fa0a) landing on main 68af5edb (lander, 2026-11-17; PROVISIONAL)](engine_idgrammar_2026_11_17/landing_main_68af5edb/README.md)

## `engine_idgrammar_2026_11_17/r3/`

- [**`engine_idgrammar_2026_11_17/r3/`** — CON-456 round 3: evidence](engine_idgrammar_2026_11_17/r3/README.md)

## `engine_idgrammar_2026_11_17/r4/`

- [**`engine_idgrammar_2026_11_17/r4/`** — CON-456 round 4: evidence](engine_idgrammar_2026_11_17/r4/README.md)

## `engine_idgrammar_2026_11_17/r5/`

- [**`engine_idgrammar_2026_11_17/r5/`** — CON-456 round 5: evidence](engine_idgrammar_2026_11_17/r5/README.md)

## `engine_idgrammar_2026_11_17/r6/`

- [**`engine_idgrammar_2026_11_17/r6/`** — CON-456 round 6: evidence](engine_idgrammar_2026_11_17/r6/README.md)

## `env-read-census-2026-12-03/`

- [Verification evidence — CON-631 (env-read census) and CON-630 (discovery-channel ledger row)](env-read-census-2026-12-03/VERIFICATION.md)

## `fastcycle-audit-2026-12-03/`

- [Verification evidence — eight fastcycle items audited in the 2026-12-03 overnight cycle](fastcycle-audit-2026-12-03/VERIFICATION.md)

## `fixu_review/`

- [resolve1 excluded-set change: corrected proposal (fixu round 2, review P-1 and P-2)](fixu_review/resolve1_lock_PROPOSAL_r2.md)
- [Independent review: fixu vehicle (bdc3ac43..270e4867, 12 commits)](fixu_review/review_fixu_r1.md)
- [Independent review of fixu fix round 2 (§11.4.209 / §11.4.142)](fixu_review/review_fixu_r2.md)
- [Review: fixu round 3, CON-099 slice only (§11.4.209 independent re-review)](fixu_review/review_fixu_r3.md)

## `fixu_review/landing/`

- [Independent review: fixu landing follow-ups 65383536 (CON-186..CON-188) on main 9cd7cacd](fixu_review/landing/review_fixu_fu.md)
- [Independent review: fixu landing (3bd34494, e6b16598, 2e8cfb90)](fixu_review/landing/review_fixu_landing.md)

## `gitenv_class_2026_11_14/`

- [**`gitenv_class_2026_11_14/`** — Ambient git variables write into a foreign repository: the whole class (2026-11-14)](gitenv_class_2026_11_14/README.md)

## `gitenv_class_r2_2026_11_14/`

- [gitenv-class round 2: follow-up drafts (F5)](gitenv_class_r2_2026_11_14/FOLLOW_UPS.md)
- [**`gitenv_class_r2_2026_11_14/`** — Ambient git variables, round 2: keep the caller's discovery limit; census sees heredocs, wrappers and no-op scrubs (2026-11-14)](gitenv_class_r2_2026_11_14/README.md)

## `gitenv_class_r3_2026_11_15/`

- [gitenv-class round 3: follow-up drafts](gitenv_class_r3_2026_11_15/FOLLOW_UPS.md)
- [**`gitenv_class_r3_2026_11_15/`** — Ambient git variables, round 3: a closed-world census over scripts/ and tests/ (2026-11-15)](gitenv_class_r3_2026_11_15/README.md)

## `gitenv_class_r4_2026_11_15/`

- [Follow-ups (round 4, gitenv class)](gitenv_class_r4_2026_11_15/FOLLOW_UPS.md)
- [**`gitenv_class_r4_2026_11_15/`** — Git environment class, round 4 (2026-11-15)](gitenv_class_r4_2026_11_15/README.md)

## `gitenv_class_r4_2026_11_15/landing/`

- [**`gitenv_class_r4_2026_11_15/landing/`** — Git environment class: landing on main e90d4aea (2026-11-15)](gitenv_class_r4_2026_11_15/landing/README.md)
- [Independent review: gitenv-class vehicle, round 4 merged onto main (whole vehicle)](gitenv_class_r4_2026_11_15/landing/review_gitenv_r4.md)
- [Independent review: landing commit e389b069 (CON-402 gitenv vehicle onto main e90d4aea)](gitenv_class_r4_2026_11_15/landing/review_landing_e389b069.md)

## `gitenv_class_r4_2026_11_15/merge_main/`

- [**`gitenv_class_r4_2026_11_15/merge_main/`** — Git environment class, round 4: merge of origin/main (2026-11-15)](gitenv_class_r4_2026_11_15/merge_main/README.md)

## `gitleaks_attributes_2026_11_16/`

- [**`gitleaks_attributes_2026_11_16/`** — CON-453 evidence: git attributes and other read-time rewrites hid secrets from both history scanners (2026-11-16)](gitleaks_attributes_2026_11_16/README.md)
- [Class census: read-time hiding of git history from secret scanners (2026-11-16)](gitleaks_attributes_2026_11_16/class_census.md)

## `gitleaks_attributes_2026_11_16/landing/`

- [**`gitleaks_attributes_2026_11_16/landing/`** — `gitleaks_attributes_2026_11_16/landing/`](gitleaks_attributes_2026_11_16/landing/README.md)

## `gitleaks_replace_2026_11_16/`

- [**`gitleaks_replace_2026_11_16/`** — CON-435 evidence: replace refs hid a secret from gitleaks_run_scan.sh (2026-11-16)](gitleaks_replace_2026_11_16/README.md)
- [CON-435 class census (§11.4.276(C)): scripts that run a secret scanner or scan git history](gitleaks_replace_2026_11_16/class_census.md)

## `gitverse_tag_peel_20261116/`

- [**`gitverse_tag_peel_20261116/`** — GitVerse annotated-tag commit: live read-only reproduction and fix evidence (2026-11-16)](gitverse_tag_peel_20261116/README.md)

## `installer_followups_2026_11_14/`

- [**`installer_followups_2026_11_14/`** — Installer follow-ups (2026-11-14): evidence](installer_followups_2026_11_14/README.md)

## `installer_followups_r2_2026_11_14/`

- [**`installer_followups_r2_2026_11_14/`** — Installer follow-ups, round 2 (2026-11-14): evidence](installer_followups_r2_2026_11_14/README.md)
- [Follow-up drafts (not filed; for the conductor to file through the workable-items engine)](installer_followups_r2_2026_11_14/followup_drafts.md)

## `installer_sigpipe_2026_11_13/`

- [**`installer_sigpipe_2026_11_13/`** — Installer SIGPIPE under pipefail (CON-PENDING-INSTALLER-SIGPIPE)](installer_sigpipe_2026_11_13/README.md)

## `installer_sigpipe_2026_11_13/round2/`

- [**`installer_sigpipe_2026_11_13/round2/`** — Installer SIGPIPE, review round 2 (CON-PENDING-INSTALLER-SIGPIPE)](installer_sigpipe_2026_11_13/round2/README.md)

## `installer_sigpipe_2026_11_13/round2/inventory/`

- [`inventory_counts.md` (no H1)](installer_sigpipe_2026_11_13/round2/inventory/inventory_counts.md)

## `jev_s3s4_20261112/`

- [**`jev_s3s4_20261112/`** — Jev S3/S4 live runs, 2026-11-12](jev_s3s4_20261112/README.md)

## `jev_s3s4_20261112/round10/`

- [**`jev_s3s4_20261112/round10/`** — Jev S3/S4 round 10: fixes for the independent review of `911c5b9a` (NO-GO: R9-1 to R9-9)](jev_s3s4_20261112/round10/README.md)
- [Round 10 census: every lease-set write that records the result of a long operation (R9-1)](jev_s3s4_20261112/round10/census.md)
- [Round 10 mutants](jev_s3s4_20261112/round10/mutants.md)

## `jev_s3s4_20261112/round10/landing/`

- [**`jev_s3s4_20261112/round10/landing/`** — Round 10 landing merge: checks on the merged tree](jev_s3s4_20261112/round10/landing/README.md)

## `jev_s3s4_20261112/round11/`

- [**`jev_s3s4_20261112/round11/`** — Jev S3/S4 round 11: fixes for the independent review of `aaa2b3b0` (NO-GO: R10-1 to R10-4, N-1 to N-3)](jev_s3s4_20261112/round11/README.md)
- [Round-11 mutants](jev_s3s4_20261112/round11/mutants.md)

## `jev_s3s4_20261112/round11/landing/`

- [**`jev_s3s4_20261112/round11/landing/`** — Round-11 landing: merges of `main` and re-mint of the five Jev items](jev_s3s4_20261112/round11/landing/README.md)

## `jev_s3s4_20261112/round12/`

- [**`jev_s3s4_20261112/round12/`** — Jev S3/S4 round 12: fixes for the review of a1eeb0d7](jev_s3s4_20261112/round12/README.md)
- [Lock-timeout sweep census, jev-place.sh, round 12](jev_s3s4_20261112/round12/lock_timeout_census.md)
- [Round 12 mutants, jev-place.sh](jev_s3s4_20261112/round12/mutants.md)

## `jev_s3s4_20261112/round13/`

- [**`jev_s3s4_20261112/round13/`** — Jev S3/S4 round 13: fixes for the review of c0455825](jev_s3s4_20261112/round13/README.md)
- [Round 13 mutants](jev_s3s4_20261112/round13/mutants.md)

## `jev_s3s4_20261112/round14/`

- [**`jev_s3s4_20261112/round14/`** — Jev S3/S4 round 14: fixes for the review of 9442791d](jev_s3s4_20261112/round14/README.md)
- [Round 14 mutants](jev_s3s4_20261112/round14/mutants.md)
- [Start sequence of an acquire with the gated start process (diagram source)](jev_s3s4_20261112/round14/start_intent.md)

## `jev_s3s4_20261112/round14/landing/`

- [For the lander: after the six vehicle items are re-minted](jev_s3s4_20261112/round14/landing/after_mint.md)
- [The six Jev vehicle items as rendered by the engine at the vehicle head 9442791d, before the merge with main](jev_s3s4_20261112/round14/landing/vehicle_items_before_merge.md)

## `jev_s3s4_20261112/round3/`

- [**`jev_s3s4_20261112/round3/`** — Jev S3/S4 round 3 (CON-299): fixes for the independent review of `c2489197`](jev_s3s4_20261112/round3/README.md)

## `jev_s3s4_20261112/round4/`

- [**`jev_s3s4_20261112/round4/`** — Jev S3/S4 round 4 (CON-299): fixes for the independent review of `1c9277b9` (NO-GO, R3-1 to R3-4, surviving mutants Y2, Y7, Y11)](jev_s3s4_20261112/round4/README.md)

## `jev_s3s4_20261112/round5/`

- [**`jev_s3s4_20261112/round5/`** — Jev S3/S4 round 5 (CON-299): structural fixes for the independent review of `da7d97da` (NO-GO, R4-1 to R4-5, nits N1 and N2, surviving mutants R4M2 and R4M12)](jev_s3s4_20261112/round5/README.md)
- [Round 5 ground truth: the `llmctl capacity --json` answer (§11.4.276(B))](jev_s3s4_20261112/round5/ground_truth.md)

## `jev_s3s4_20261112/round6/`

- [**`jev_s3s4_20261112/round6/`** — Jev S3/S4 round 6 (CON-299): structural fixes for the independent review of `5a9e72be` (NO-GO, R5-1 to R5-14, nits N5-2 and N5-3, surviving reviewer mutant RM13)](jev_s3s4_20261112/round6/README.md)
- [CON-299 S3/S4 round 6 — class inventory (§11.4.276(C))](jev_s3s4_20261112/round6/inventory.md)

## `jev_s3s4_20261112/round6/mutants/`

- [`table.md` (no H1)](jev_s3s4_20261112/round6/mutants/table.md)

## `jev_s3s4_20261112/round7/`

- [**`jev_s3s4_20261112/round7/`** — Jev S3/S4 round 7 (CON-299): structural round for the independent review of `eb29803b` (NO-GO: NF-1 to NF-3, T6-1, T6-2, observation O6-1, nits N6-a to N6-e)](jev_s3s4_20261112/round7/README.md)
- [CON-299 S3/S4 round 7 — class inventory (§11.4.276(C))](jev_s3s4_20261112/round7/inventory.md)
- [CON-299 S3/S4 round 7 — mutants](jev_s3s4_20261112/round7/mutants.md)

## `jev_s3s4_20261112/round8/`

- [**`jev_s3s4_20261112/round8/`** — Jev S3/S4 round 8 (CON-PENDING-JEV): fixes for the independent review of `c811d0cd` (NO-GO: R7-A, R7-B, R7-C, R7-D, R7-G)](jev_s3s4_20261112/round8/README.md)
- [Census: a time or age field stamped from a stale clock (round 8, 2026-11-14)](jev_s3s4_20261112/round8/census_stale_clock.md)
- [Tracked item draft: CON-PENDING-O6-1 (no id minted; the lander assigns one)](jev_s3s4_20261112/round8/item_draft_O6-1.md)
- [Tracked item draft: CON-PENDING-CLOCK-BOOTSTRAP (no id minted)](jev_s3s4_20261112/round8/item_draft_clock_bootstrap.md)
- [Jev S3/S4 round 8 — mutants](jev_s3s4_20261112/round8/mutants.md)
- [Separate note (review R7-G, outside this vehicle; nothing changed here)](jev_s3s4_20261112/round8/note_R7-G.md)

## `jev_s3s4_20261112/round9/`

- [**`jev_s3s4_20261112/round9/`** — Jev S3/S4 round 9 (CON-PENDING-JEV): structural fixes for the independent review of `3bd53782` (NO-GO: R8-1 to R8-8)](jev_s3s4_20261112/round9/README.md)
- [Round 9 census: "a mark, lease or stamp held across several bounded calls, or a clock read before a wait"](jev_s3s4_20261112/round9/census.md)
- [Draft tracked item: ages on wall time where no monotonic source exists (round 9, R8-6 residue)](jev_s3s4_20261112/round9/item_draft_mono_fallback.md)
- [Round 9 mutants of `scripts/jev/jev-place.sh`](jev_s3s4_20261112/round9/mutants.md)

## `land_vehicle_r4_2026_11_13/`

- [**`land_vehicle_r4_2026_11_13/`** — land_vehicle.sh round 4: evidence](land_vehicle_r4_2026_11_13/README.md)
- [`mutant_table.md` (no H1)](land_vehicle_r4_2026_11_13/mutant_table.md)

## `land_vehicle_r5_2026_11_13/`

- [**`land_vehicle_r5_2026_11_13/`** — land_vehicle.sh round 5: evidence](land_vehicle_r5_2026_11_13/README.md)
- [land_vehicle.sh round 5: class inventory](land_vehicle_r5_2026_11_13/class_inventory.md)
- [`mutant_table.md` (no H1)](land_vehicle_r5_2026_11_13/mutant_table.md)

## `land_vehicle_r6_2026_11_14/`

- [**`land_vehicle_r6_2026_11_14/`** — land_vehicle.sh review round 6 (structural, §11.4.276(E))](land_vehicle_r6_2026_11_14/README.md)
- [land_vehicle.sh round 6: shell startup and option channels (class C, R5-C)](land_vehicle_r6_2026_11_14/env_census.md)
- [land_vehicle.sh round 6: own mutants](land_vehicle_r6_2026_11_14/mutant_table.md)
- [land_vehicle.sh round 6: tracker-id newness (class B, R5-B, R5-A2, R5-A1)](land_vehicle_r6_2026_11_14/newness_census.md)

## `live_power_v74.0/`

- [**`live_power_v74.0/`** — Live power-feature validation against a real consumer (CON-694)](live_power_v74.0/README.md)
- [Step 1 — the post-install git hooks actually run](live_power_v74.0/01_git_hooks.md)
- [Step 2 — the tracker works in the consumer](live_power_v74.0/02_tracker.md)
- [Step 3 — the gate suite runs in the consumer](live_power_v74.0/03_gate_suite.md)
- [Step 4 — the release engine refuses safely](live_power_v74.0/04_release_dry_run.md)
- [Step 5 — the destructive-path guard still protects](live_power_v74.0/05_destructive_path_guard.md)
- [Step 6 — CodeGraph / Lumen reachability in the consumer](live_power_v74.0/06_codegraph_lumen.md)
- [Step 7 — `update_constitution.sh --check` in the consumer](live_power_v74.0/07_update_check.md)

## `logo-2026-12-04/`

- [README seal — deterministic visual verification](logo-2026-12-04/report.md)

## `manifest_sonarqube_2026_11_13/`

- [**`manifest_sonarqube_2026_11_13/`** — Full-suite manifest: missing SonarQube test rows (2026-11-13)](manifest_sonarqube_2026_11_13/README.md)

## `manifest_triage_review/`

- [Review: manifest-triage vehicle, round 1 of 5 (§11.4.209 / §11.4.142 / §11.4.276(G))](manifest_triage_review/review_manifest_triage_r1.md)
- [Review round 2: manifest-triage vehicle, fix round 2](manifest_triage_review/review_manifest_triage_r2.md)

## `pr_delivery_decision_20261116/r3/`

- [**`pr_delivery_decision_20261116/r3/`** — Round 3 evidence: pull-request delivery vehicle (CON-496, CON-497, CON-498)](pr_delivery_decision_20261116/r3/README.md)

## `pr_path_drift_2026_11_16/`

- [**`pr_path_drift_2026_11_16/`** — Pull-request landing path runs the derived-file drift checks (CON-443, CON-444) — 2026-11-16](pr_path_drift_2026_11_16/README.md)
- [Landing-path class inventory (CON-443, §11.4.276(C)) — 2026-11-16](pr_path_drift_2026_11_16/class_inventory.md)
- [Follow-ups found while fixing CON-443 / CON-444 (2026-11-16)](pr_path_drift_2026_11_16/followups.md)

## `ready-for-testing-2026-12-03/`

- [Verification evidence — two "Ready for testing" items verified on the current tree](ready-for-testing-2026-12-03/VERIFICATION.md)

## `redpin_review/`

- [redpin vehicle report (class: default-tier test builds its RED artifact from `git show HEAD:`)](redpin_review/redpin_author_report_r1.md)
- [Independent review: vehicle/redpin, round 1 of 5](redpin_review/review_redpin_r1.md)
- [Independent review: vehicle/redpin, round 2 of 5](redpin_review/review_redpin_r2.md)

## `rehearsal_v73_4_fix/`

- [**`rehearsal_v73_4_fix/`** — Evidence: CON-423, v73.4 rehearsal tooling fixes](rehearsal_v73_4_fix/README.md)

## `rehearsal_v73_4_fix/r10/`

- [**`rehearsal_v73_4_fix/r10/`** — Round 10 of the provisional verification line checker (CON-521, review r9)](rehearsal_v73_4_fix/r10/README.md)

## `rehearsal_v73_4_fix/r2/`

- [**`rehearsal_v73_4_fix/r2/`** — CON-423 review r1 remediation (r2) — evidence](rehearsal_v73_4_fix/r2/README.md)

## `rehearsal_v73_4_fix/r2/tracker/`

- [`con423_before_r2.md` (no H1)](rehearsal_v73_4_fix/r2/tracker/con423_before_r2.md)

## `rehearsal_v73_4_fix/r3/`

- [**`rehearsal_v73_4_fix/r3/`** — CON-423 r3: structural fix of review r2 B2 (evidence)](rehearsal_v73_4_fix/r3/README.md)
- [CON-423 r3: class definition and member inventory (written before the code change)](rehearsal_v73_4_fix/r3/class_inventory.md)
- [CON-423 r3: erratum to r2 (review r2 nit N4)](rehearsal_v73_4_fix/r3/erratum_n4.md)
- [CON-423 r3: follow-ups and operator questions (nothing here is filed; section 11.4.214 dedupe first)](rehearsal_v73_4_fix/r3/followups.md)

## `rehearsal_v73_4_fix/r3/mutants/`

- [CON-423 r3 mutant table (gate-logic, PROVISIONAL)](rehearsal_v73_4_fix/r3/mutants/mutants_r3.md)

## `rehearsal_v73_4_fix/r4/`

- [**`rehearsal_v73_4_fix/r4/`** — CON-423 r4: structural fix of review r3 B1, B2, B3 (evidence)](rehearsal_v73_4_fix/r4/README.md)
- [CON-423 r4: class definition and member inventory, revision 2](rehearsal_v73_4_fix/r4/class_inventory.md)
- [CON-423 r4: evidence table](rehearsal_v73_4_fix/r4/evidence.md)
- [CON-423 r4: proposed follow-ups (not filed)](rehearsal_v73_4_fix/r4/followups.md)

## `rehearsal_v73_4_fix/r4/logs/run2/engine/export/`

- [`Fixed.md` (no H1)](rehearsal_v73_4_fix/r4/logs/run2/engine/export/Fixed.md)
- [Fixed_Summary](rehearsal_v73_4_fix/r4/logs/run2/engine/export/Fixed_Summary.md)

## `rehearsal_v73_4_fix/r4/logs/run3/engine/export/`

- [`Fixed.md` (no H1)](rehearsal_v73_4_fix/r4/logs/run3/engine/export/Fixed.md)
- [Fixed_Summary](rehearsal_v73_4_fix/r4/logs/run3/engine/export/Fixed_Summary.md)

## `rehearsal_v73_4_fix/r5/`

- [**`rehearsal_v73_4_fix/r5/`** — CON-423 r5: structural fix of review r4 (evidence)](rehearsal_v73_4_fix/r5/README.md)
- [CON-423 r5: class definition, the closed grammar, and the member inventory](rehearsal_v73_4_fix/r5/class_inventory.md)
- [CON-423 r5: evidence table](rehearsal_v73_4_fix/r5/evidence.md)

## `rehearsal_v73_4_fix/r6/`

- [**`rehearsal_v73_4_fix/r6/`** — CON-423 round 6: fixes for the r5 review (NO-GO), evidence](rehearsal_v73_4_fix/r6/README.md)
- [CON-423 round 6: follow-up items (proposed, not filed)](rehearsal_v73_4_fix/r6/follow_up.md)

## `rehearsal_v73_4_fix/r7/`

- [**`rehearsal_v73_4_fix/r7/`** — CON-423 round 7: the verification-line checker reads a real CommonMark parse](rehearsal_v73_4_fix/r7/README.md)
- [Dependency-existence verdict: markdown-it-py (CON-423 r7, section 11.4.270)](rehearsal_v73_4_fix/r7/dependency_verdict.md)

## `rehearsal_v73_4_fix/r8/`

- [**`rehearsal_v73_4_fix/r8/`** — CON-PENDINGpvl8 round 8: the checker reads characters and comments as a person and a browser read them](rehearsal_v73_4_fix/r8/README.md)
- [CON-PENDINGpvl8 round 8: class inventory of "what the checker reads differs from what a reader shows"](rehearsal_v73_4_fix/r8/class_inventory.md)
- [Dependency-existence verdicts: markdown-it-py and ICU (CON-PENDINGpvl8 r8, section 11.4.270)](rehearsal_v73_4_fix/r8/dependency_verdict.md)

## `rehearsal_v73_4_fix/r9/`

- [**`rehearsal_v73_4_fix/r9/`** — CON-PENDINGpvl8 round 9: an allowlist of shapes no reader can hide, confirmed by five readings](rehearsal_v73_4_fix/r9/README.md)

## `release_tooling_glpre_reltpl_2026_11_15/`

- [**`release_tooling_glpre_reltpl_2026_11_15/`** — Release tooling: GitLab pre-release marking (glpre) and retest statement key (reltpl), 2026-11-15](release_tooling_glpre_reltpl_2026_11_15/README.md)
- [DRAFT COPY (evidence only, CON-417, 2026-11-15) — operator override in the §11.4.271 waiver shape for helixconstitution-v73.4](release_tooling_glpre_reltpl_2026_11_15/waiver_v734.draft.corrected_copy.md)

## `releases/`

- [Release helixconstitution-v73.5](releases/helixconstitution-v73.5.md)
- [Release helixconstitution-v73.6](releases/helixconstitution-v73.6.md)
- [Release helixconstitution-v73.7](releases/helixconstitution-v73.7.md)
- [Release helixconstitution-v73.8](releases/helixconstitution-v73.8.md)

## `reviews-2026-12-04/`

- [`A1-update-sh.md` (no H1)](reviews-2026-12-04/A1-update-sh.md)
- [`A2-setup-sh.md` (no H1)](reviews-2026-12-04/A2-setup-sh.md)
- [Claims Audit — helixconstitution-v73.5 preparation](reviews-2026-12-04/C-claims-audit.md)

## `secscan_deadlock_2026_11_16/`

- [**`secscan_deadlock_2026_11_16/`** — CON-423 evidence: exact-match pass deadlock in history_secret_scan.sh (2026-11-16)](secscan_deadlock_2026_11_16/README.md)
- [Class census: a process feeds a child's stdin in full before draining its stdout](secscan_deadlock_2026_11_16/class_census.md)

## `secscan_replace_2026_11_16/`

- [**`secscan_replace_2026_11_16/`** — CON-425 evidence: replace refs hid a secret from history_secret_scan.sh (2026-11-16)](secscan_replace_2026_11_16/README.md)
- [CON-425 class census: git calls that could follow replace refs (§11.4.276(C))](secscan_replace_2026_11_16/class_census.md)

## `setup-rev4/`

- [Verification evidence — `scripts/setup.sh` + `scripts/install.sh` (CON-614)](setup-rev4/VERIFICATION.md)

## `sync_upstreams_2026_11_13_r4/`

- [**`sync_upstreams_2026_11_13_r4/`** — Sync upstreams, review round 4: evidence](sync_upstreams_2026_11_13_r4/README.md)
- [Sync upstreams, review round 4: class inventory](sync_upstreams_2026_11_13_r4/class_inventory.md)

## `sync_upstreams_2026_11_13_r5/`

- [**`sync_upstreams_2026_11_13_r5/`** — Sync-all-upstreams — round-5 evidence (CON-PENDING-SYNC-UPSTREAMS)](sync_upstreams_2026_11_13_r5/README.md)
- [Round 5 class inventory — sync-all-upstreams engine](sync_upstreams_2026_11_13_r5/class_inventory.md)

## `sync_upstreams_2026_11_14_r6/`

- [**`sync_upstreams_2026_11_14_r6/`** — Sync-all-upstreams — round-6 evidence (CON-PENDING-SYNC-UPSTREAMS)](sync_upstreams_2026_11_14_r6/README.md)
- [Class inventory, round 6 (CON-PENDING-SYNC-UPSTREAMS)](sync_upstreams_2026_11_14_r6/class_inventory.md)

## `sync_upstreams_2026_11_15_r10/`

- [**`sync_upstreams_2026_11_15_r10/`** — Sync-all-upstreams, review round 10 fixes (RV9-1 to RV9-6) — evidence](sync_upstreams_2026_11_15_r10/README.md)

## `sync_upstreams_2026_11_15_r7/`

- [**`sync_upstreams_2026_11_15_r7/`** — Sync-all-upstreams, review round 7 fixes (RV6-1 to RV6-6) — evidence](sync_upstreams_2026_11_15_r7/README.md)

## `sync_upstreams_2026_11_15_r8/`

- [**`sync_upstreams_2026_11_15_r8/`** — Sync-all-upstreams, review round 8 fixes (RV7-1 to RV7-6) — evidence](sync_upstreams_2026_11_15_r8/README.md)

## `sync_upstreams_2026_11_15_r9/`

- [**`sync_upstreams_2026_11_15_r9/`** — Sync-all-upstreams, review round 9 fixes (RV8-1 to RV8-4) — evidence](sync_upstreams_2026_11_15_r9/README.md)

## `sync_upstreams_2026_11_16_r11/`

- [**`sync_upstreams_2026_11_16_r11/`** — Sync-all-upstreams — review round 11 evidence](sync_upstreams_2026_11_16_r11/README.md)

## `sync_upstreams_2026_11_16_r12/`

- [**`sync_upstreams_2026_11_16_r12/`** — Sync-all-upstreams, review round 12 — evidence pack](sync_upstreams_2026_11_16_r12/README.md)

## `sync_upstreams_2026_11_17_r13/`

- [**`sync_upstreams_2026_11_17_r13/`** — Sync-all-upstreams, review round 13 (structural fixer)](sync_upstreams_2026_11_17_r13/README.md)

## `sync_upstreams_r3_2026_11_13/`

- [Sync upstreams, review round 3: class inventory](sync_upstreams_r3_2026_11_13/class_inventory.md)

## `tracker_intake_2026_11_12/sources/`

- [Independent review: fix227 round 8 (CON-234), head 4c80482c](tracker_intake_2026_11_12/sources/review_fix227_r8.md)
- [Independent review: GitLab pre-release leg of scripts/release/tag_and_release.sh (bundle head ed50c71e)](tracker_intake_2026_11_12/sources/review_gitlab_prerelease.md)
- [Multiforge round 4: independent spot-check review](tracker_intake_2026_11_12/sources/review_multiforge_r4.md)
- [Independent review: retest-failure-items vehicle (NEW-1..NEW-4)](tracker_intake_2026_11_12/sources/review_retest_items.md)
- [Independent review: tracker-intake vehicle (head 1a307322 on base 02c10935)](tracker_intake_2026_11_12/sources/review_tracker_intake.md)
- [Candidate tracker items found while fixing NEW-1..NEW-5 (PREPARED, NOT REGISTERED)](tracker_intake_2026_11_12/sources/rtfix_lander_items.md)

## `tracker_intake_2026_11_12_v2/`

- [**`tracker_intake_2026_11_12_v2/`** — Tracker intake 2026-11-12, round 2 (fixer report)](tracker_intake_2026_11_12_v2/README.md)

## `tracker_intake_2026_11_12_v3/`

- [**`tracker_intake_2026_11_12_v3/`** — Tracker-intake vehicle, round 3: fixes for the round-2 review](tracker_intake_2026_11_12_v3/README.md)

## `tracker_intake_2026_11_12_v3/sources/`

- [Independent review, round 2: tracker-intake vehicle (head 63f80e52 on 1a307322, base 02c10935)](tracker_intake_2026_11_12_v3/sources/review_tracker_intake_v2.md)

## `tracker_intake_2026_11_12_v4/`

- [**`tracker_intake_2026_11_12_v4/`** — Tracker-intake vehicle, round 4: structural fix for the round-3 review](tracker_intake_2026_11_12_v4/README.md)
- [Tracker-intake vehicle, round 4: class inventory](tracker_intake_2026_11_12_v4/class_inventory.md)

## `tracker_intake_2026_11_12_v4/remint/fix227/`

- [`tdiff3.md` (no H1)](tracker_intake_2026_11_12_v4/remint/fix227/tdiff3.md)

## `tracker_intake_2026_11_12_v4/remint/main/`

- [`tdiff3.md` (no H1)](tracker_intake_2026_11_12_v4/remint/main/tdiff3.md)

## `tracker_intake_2026_11_12_v4/remint/main-replay/`

- [`tdiff3.md` (no H1)](tracker_intake_2026_11_12_v4/remint/main-replay/tdiff3.md)

## `tracker_intake_2026_11_12_v4/sources/`

- [Independent review: tracker-intake vehicle, round 3](tracker_intake_2026_11_12_v4/sources/review_tracker_intake_v3.md)

## `tracker_intake_2026_11_12_v5/`

- [**`tracker_intake_2026_11_12_v5/`** — Tracker-intake vehicle, round 5: structural fix for the round-4 review](tracker_intake_2026_11_12_v5/README.md)
- [Tracker-intake vehicle, round 5: class inventory](tracker_intake_2026_11_12_v5/class_inventory.md)

## `tracker_intake_2026_11_12_v5/remint/fix227/`

- [`tdiff3.md` (no H1)](tracker_intake_2026_11_12_v5/remint/fix227/tdiff3.md)

## `tracker_intake_2026_11_12_v5/remint/main/`

- [`tdiff3.md` (no H1)](tracker_intake_2026_11_12_v5/remint/main/tdiff3.md)

## `tracker_intake_2026_11_12_v5/remint/main-replay/`

- [`tdiff3.md` (no H1)](tracker_intake_2026_11_12_v5/remint/main-replay/tdiff3.md)

## `tracker_intake_2026_11_12_v5/sources/`

- [Independent review: tracker-intake vehicle, round 4](tracker_intake_2026_11_12_v5/sources/review_tracker_intake_r4.md)

## `tracker_intake_2026_11_14_v6/`

- [**`tracker_intake_2026_11_14_v6/`** — Tracker-intake vehicle, round 6: answer to the round-5 review](tracker_intake_2026_11_14_v6/README.md)
- [Tracker-intake vehicle, round 6: class inventory](tracker_intake_2026_11_14_v6/class_inventory.md)

## `tracker_intake_2026_11_14_v6/remint/fix227/`

- [`tdiff3.md` (no H1)](tracker_intake_2026_11_14_v6/remint/fix227/tdiff3.md)

## `tracker_intake_2026_11_14_v6/remint/main/`

- [`tdiff3.md` (no H1)](tracker_intake_2026_11_14_v6/remint/main/tdiff3.md)

## `tracker_intake_2026_11_14_v6/remint/main-replay/`

- [`tdiff3.md` (no H1)](tracker_intake_2026_11_14_v6/remint/main-replay/tdiff3.md)

## `tracker_intake_2026_11_14_v7/`

- [**`tracker_intake_2026_11_14_v7/`** — Tracker-intake vehicle, round 7: answer to the round-6 review](tracker_intake_2026_11_14_v7/README.md)
- [Tracker-intake vehicle, round 7: class inventory](tracker_intake_2026_11_14_v7/class_inventory.md)

## `tracker_intake_2026_11_14_v7/remint/fix227/`

- [`tdiff3.md` (no H1)](tracker_intake_2026_11_14_v7/remint/fix227/tdiff3.md)

## `tracker_intake_2026_11_14_v7/remint/main/`

- [`tdiff3.md` (no H1)](tracker_intake_2026_11_14_v7/remint/main/tdiff3.md)

## `tracker_intake_2026_11_14_v7/remint/main-replay/`

- [`tdiff3.md` (no H1)](tracker_intake_2026_11_14_v7/remint/main-replay/tdiff3.md)

## `tracker_intake_2026_11_15_v8/`

- [**`tracker_intake_2026_11_15_v8/`** — Tracker-intake vehicle, round 8: evidence pack](tracker_intake_2026_11_15_v8/README.md)
- [Tracker-intake vehicle, round 8: class inventory](tracker_intake_2026_11_15_v8/class_inventory.md)

## `tracker_intake_2026_11_15_v8/remint/main763/`

- [`tdiff3.md` (no H1)](tracker_intake_2026_11_15_v8/remint/main763/tdiff3.md)

## `tracker_intake_2026_11_15_v9/`

- [**`tracker_intake_2026_11_15_v9/`** — Tracker-intake vehicle, round 9: evidence pack](tracker_intake_2026_11_15_v9/README.md)
- [Tracker-intake vehicle, round 9: class inventory](tracker_intake_2026_11_15_v9/class_inventory.md)

## `tracker_intake_2026_11_15_v9/remint/main_2031bc05/`

- [`tdiff3.md` (no H1)](tracker_intake_2026_11_15_v9/remint/main_2031bc05/tdiff3.md)

## `tracker_intake_2026_11_15_v9/remint/main_584c287e/`

- [`tdiff3.md` (no H1)](tracker_intake_2026_11_15_v9/remint/main_584c287e/tdiff3.md)

## `tracker_intake_2026_11_15_v9/remint/main_bcac0882/`

- [`tdiff3.md` (no H1)](tracker_intake_2026_11_15_v9/remint/main_bcac0882/tdiff3.md)

## `tracker_intake_2026_11_16_v10/`

- [**`tracker_intake_2026_11_16_v10/`** — Tracker-intake vehicle, round 10: evidence pack](tracker_intake_2026_11_16_v10/README.md)
- [Tracker-intake vehicle, round 10: class inventory](tracker_intake_2026_11_16_v10/class_inventory.md)

## `tracker_intake_2026_11_16_v10/remint/main_f67d926c/`

- [`tdiff3.md` (no H1)](tracker_intake_2026_11_16_v10/remint/main_f67d926c/tdiff3.md)

## `tracker_intake_2026_11_16_v11/`

- [**`tracker_intake_2026_11_16_v11/`** — Tracker-intake vehicle, round 11: evidence pack](tracker_intake_2026_11_16_v11/README.md)
- [Tracker-intake vehicle, round 11: class inventory](tracker_intake_2026_11_16_v11/class_inventory.md)

## `tracker_intake_2026_11_16_v11/landing_main_d6b1b5d7/`

- [**`tracker_intake_2026_11_16_v11/landing_main_d6b1b5d7/`** — Tracker-intake vehicle (PR #21) landing on main d6b1b5d7 (lander, 2026-11-17; PROVISIONAL)](tracker_intake_2026_11_16_v11/landing_main_d6b1b5d7/README.md)

## `tracker_intake_2026_11_16_v11/remint/main_3e5e7e7d/`

- [`tdiff3.md` (no H1)](tracker_intake_2026_11_16_v11/remint/main_3e5e7e7d/tdiff3.md)

## `tracker_intake_2026_11_16_v11/remint/main_cb7008c4/`

- [`tdiff3.md` (no H1)](tracker_intake_2026_11_16_v11/remint/main_cb7008c4/tdiff3.md)

## `tracker_intake_2026_11_16_v11/remint/main_ebd8818c/`

- [`tdiff3.md` (no H1)](tracker_intake_2026_11_16_v11/remint/main_ebd8818c/tdiff3.md)

## `update-rev3/`

- [Verification evidence — `scripts/update.sh` (CON-612 data-safety, CON-613 signal/interrupt)](update-rev3/VERIFICATION.md)

## `verification_jobs_2026_11_16/landing_main_03e6645e/`

- [**`verification_jobs_2026_11_16/landing_main_03e6645e/`** — PR #23 landing on main 03e6645e (lander, 2026-11-17; PROVISIONAL)](verification_jobs_2026_11_16/landing_main_03e6645e/README.md)
- [TOON evaluation — prompt-payload token savings (CON-645)](toon_evaluation_2026-12-04/README.md)

## `jev_live_2026-12-04/`

- [Jev decision layer — live proof](jev_live_2026-12-04/README.md)

## Jev wiring audit

- [Per-platform decision-layer wiring audit](jev_wiring_audit_2026_12_04.md)


## `jev_token_proof_20261204/`

- [Decision-layer token-reduction proof (§11.4.283)](jev_token_proof_20261204/README.md)

## `jev_calibration_2026_12_05/`

- [Calibration loop proof — contract and results](jev_calibration_2026_12_05/RESULTS.md)
- [Calibration contract detail](jev_calibration_2026_12_05/09-contract.md)

## `proxy_eval_2026_12_05/`

- [Compression-proxy evaluation: Tokan immature, Tailspin does not exist](proxy_eval_2026_12_05/README.md)
- [Integration guidance](proxy_eval_2026_12_05/INTEGRATION.md)
- [Manifest](proxy_eval_2026_12_05/MANIFEST.md)

## `http3_brotli_2026-12-04/`

- [Measured HTTP/3 + Brotli + Zstandard capability matrix](http3_brotli_2026-12-04/README.md)

## `codegraph_lumen_2026-12-05/`

- [CodeGraph/Lumen wiring audit and measurements](codegraph_lumen_2026-12-05/README.md)
- [Apply steps](codegraph_lumen_2026-12-05/APPLY.md)
- [Measurements](codegraph_lumen_2026-12-05/MEASUREMENTS.md)

## Doc-links vehicle follow-ups

- [Doc-links vehicle: follow-ups to file (review rounds 1 to 4)](doclinks_followups_2026_12_09.md)

## Documents not reached from this index before 2026-12-09

Each of these was unreachable from this index (no link path from it). The link text is the document's own H1.

- [Claude live matrix: D20 threat boundary](claude_live/THREAT_BOUNDARY.md)
- [CON-312 verification — RED on the pre-fix artifact, GREEN at HEAD, host-only](con-312/VERIFICATION.md)
- [CON-314 verification — RED then GREEN captured in-session](con-314/VERIFICATION.md)
- [CON-379 verification — superseded by work that landed](con-379/VERIFICATION.md)
- [CON-599 verification — superseded by work that landed](con-599/VERIFICATION.md)
- [CON-450 — the safepath census could never PASS (evidence)](con450_census_fstring_fix/README.md)
- [CON-653 / CON-654 — re-measured, both REPRODUCE, neither fixed in this pass](con653_654_remeasured/README.md)
- [CON-653 scoping — git-env unscrubbed members](con653_scope_2026_12_07/README.md)
- [CON-669 re-measurement — can the §11.4.40 retest be produced on this tree?](con669_retest_producibility_2026_12_07/MEASUREMENTS.md)
- [Kimi Code live matrix: structural re-scope, round 1](kimi_live/STRUCTURAL_R1.md)
- [Kimi Code live matrix: structural re-scope, round 2](kimi_live/STRUCTURAL_R2.md)
- [Kimi Code live matrix: structural round 3](kimi_live/STRUCTURAL_R3.md)
- [Kimi Code live matrix: structural round 4](kimi_live/STRUCTURAL_R4.md)
- [Lumen MCP writer wait — round 4 evidence](lumen_mcp_writer_wait_r4/README.md)
- [OpenCode live matrix: round-5 structural re-scope](opencode_live/ROUND5_RESCOPE.md)
- [Pi live matrix evidence](pi_live/README.md)
- [`docs/qa/release-evidence/` — what the FULL release gate reads](release-evidence/README.md)
- [Revert evidence — CON-423, CON-425, CON-453 (secret scanners)](secret_scanner_reverts_2026_12_07/README.md)
- [Evidence: third-party upstream fork register (CON-2012, rounds 1 to 5 and the structural replacement)](third_party_register_2026_12_07/README.md)

## Related indexes

- [Reports (generated analysis, not evidence packs)](../reports/README.md)
- [con313_engine_created_at_2026_12_06](con313_engine_created_at_2026_12_06/README.md) — CON-313 created_at rewrite: live RED/GREEN + paired mutation
- [con411_manifest_verify_2026_12_06](con411_manifest_verify_2026_12_06/README.md) — CON-411 manifest completeness: gate + mutation evidence
- [gitenv_census_drift_2026_12_06](gitenv_census_drift_2026_12_06/README.md) — ambient git-env leak census drift: RED + paired mutation evidence
- [con034_con036_deferred_2026_12_06](con034_con036_deferred_2026_12_06/NOTES.md) — CON-034/CON-036 deferred: exact commands and what was seen
- [con035_census_shell_child](con035_census_shell_child/REPORT.md) — CON-035 census shell-child coverage: 11 tests, RED 5/5 goldens
- [con037_con038_con041_closure_2026_12_07](con037_con038_con041_closure_2026_12_07/README.md) — CON-037/038/041 closure: reproduction + §1.1 mutations
- [con046_repro_2026_12_06](con046_repro_2026_12_06/README.md) — CON-046 pin-downgrade mechanism reproduced; guard refuses a pin change without an explicit waiver
- [con100_skip_2026_12_06](con100_skip_2026_12_06/README.md) — CON-100 btrfs-absent now SKIPs with a closed reason instead of FAILing
- [con034_con036_con047_con066_2026_12_06/CON-034.md](con034_con036_con047_con066_2026_12_06/CON-034.md) — census shape: reproduction + golden pair
- [con034_con036_con047_con066_2026_12_06/CON-036.md](con034_con036_con047_con066_2026_12_06/CON-036.md) — census shape: reproduction + golden pair
- [con034_con036_con047_con066_2026_12_06/CON-047.md](con034_con036_con047_con066_2026_12_06/CON-047.md) — census shape: reproduction + golden pair
- [con034_con036_con047_con066_2026_12_06/CON-066.md](con034_con036_con047_con066_2026_12_06/CON-066.md) — census shape: reproduction + golden pair
| [release-readiness-v74.0](release-readiness-v74.0.md) | The v74.0 release readiness checklist: every precondition, in order, with the exact command that checks it — open PRs merged, full-suite retest green on a quiescent tree, badges matching, lint ratchet passing, all upstreams at one sha. |
| [release_gate_hosted_static_2026_12_01/convergence_assessment](release_gate_hosted_static_2026_12_01/convergence_assessment.md) | PR #50 convergence assessment for §11.4.298 clause (H): the hosted-static release gate, what it replaces, and what it gives up. |
- [con009_con011_census_2026_12_06/CON-009_CON-011.md](con009_con011_census_2026_12_06/CON-009_CON-011.md) — atm1220 mutant rows replayed out of tree: CON-009 (A/C/G/H/I) and CON-011 (N8) proved KILLED; CON-013 RW6 recorded as SURVIVED
- [custody/CUSTODY_4ITEM_HANDOFF.md](custody/CUSTODY_4ITEM_HANDOFF.md) — custody runtime-class closure: 4-item handoff (measured, not closed)
- [custody/CUSTODY_runtime_batch_CON436.md](custody/CUSTODY_runtime_batch_CON436.md) — custody runtime batch: CON-436 (measured, NOT closed)
- [custody/CON-env-reads-blind-backlog/root_cause.md](custody/CON-env-reads-blind-backlog/root_cause.md) — root cause: `cm_gate_env_reads_allowlisted.sh` was BLIND 2026-12-05 .. 2026-12-07
- [con653_round3/README.md](con653_round3/README.md) — CON-653 round 3 evidence: wrapper, hook, migrator and class-suite runs (hermetic)
