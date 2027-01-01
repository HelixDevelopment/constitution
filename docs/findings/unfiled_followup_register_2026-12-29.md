# Unfiled follow-up register (CON-PENDING placeholders, 2026-12-29)

**Revision:** 3
**Last modified:** 2026-12-29T17:48:30Z

Register of every `CON-PENDING-*` follow-up placeholder that the Markdown documents under `docs/` (excluding `docs/qa/`,
the tracker exports and the changelogs) name, read on `github/main` ab7f7d49 (merged into this branch). Each row gives the
placeholder and the documents that cite it. This file is generated from the documents themselves; it invents nothing (§11.4.6).

**Boundary, stated plainly.** A placeholder is a name for work that was reported in a review or a hand-back and had no
tracker id at the time. This register does NOT say whether a real id was later minted for a placeholder. Measured against
`docs/Issues.md` and `docs/Fixed.md`: 1 heading (`CON-PENDING-TERMINATOR-DEPENDABOT`, in the heading of CON-324) and 3 names in total
appear there (`CON-PENDING-CON446-CHECK-ROBUSTNESS`, `CON-PENDING-SCANNER-TRIAGE`, `CON-PENDING-TERMINATOR-DEPENDABOT`). Only `CON-PENDING-TERMINATOR-DEPENDABOT` is a tracker item (the CON-324 heading); for it "unfiled" is false. The other two names appear only inside other items' verification notes, so they are still **UNCONFIRMED**, like every other row: the tracker may hold an item under a `CON-NNN` id without the placeholder text. Citing an existing id is not minting. No new `CON-NNN` id is minted or proposed here, and no next-id
candidate is written: ids come only from the engine allocator (§11.4.54). Test fixtures, scripts and `config/` rows also
use placeholder spellings; they are not listed (the register reads documents only). Example spellings used in documents
to show the grammar (`CON-PENDING-x2`, `CON-PENDING-X`) and one truncated token (`CON-PENDING-TERMINATOR-DEPE`, a prefix
of `CON-PENDING-TERMINATOR-DEPENDABOT`) are left out.

**Count: 206 placeholders.**

| Placeholder | Cited by |
| --- | --- |
| `CON-PENDING-AUDIT-10X-MEASUREMENT` | `audit/prompt_history_gaps_2026_12_27.md` |
| `CON-PENDING-AUDIT-1216-CLEANUP` | `audit/prompt_history_gaps_2026_12_27.md` |
| `CON-PENDING-AUDIT-153-FOLLOWUPS` | `CONTINUATION.md` |
| `CON-PENDING-AUDIT-ALLCAPS-NOTICE` | `audit/prompt_history_gaps_2026_12_27.md` |
| `CON-PENDING-AUDIT-ANCHOR-MECHANISM-GATES` | `audit/prompt_history_gaps_2026_12_27.md` |
| `CON-PENDING-AUDIT-CREDENTIAL-ROTATION` | `CONTINUATION.md`, `audit/prompt_history_gaps_2026_12_27.md` |
| `CON-PENDING-AUDIT-CTX-REMAINING-WPS` | `audit/prompt_history_gaps_2026_12_27.md` |
| `CON-PENDING-AUDIT-DOCS` | `CONTINUATION.md`, `audit/prompt_history_gaps_2026_12_27.md`, `operator_decisions/2026-12-01_jev_activation_answers.md` (+9 more) |
| `CON-PENDING-AUDIT-FIREBASE-RELEASE` | `audit/prompt_history_gaps_2026_12_27.md` |
| `CON-PENDING-AUDIT-HELIX-TERMINATOR-LIVE` | `audit/prompt_history_gaps_2026_12_27.md` |
| `CON-PENDING-AUDIT-JEV-CALIBRATION-AUTO` | `audit/prompt_history_gaps_2026_12_27.md` |
| `CON-PENDING-AUDIT-JEV-TOKEN-PROOF` | `audit/prompt_history_gaps_2026_12_27.md` |
| `CON-PENDING-AUDIT-LLM-CATALOG-LOOP` | `audit/prompt_history_gaps_2026_12_27.md` |
| `CON-PENDING-AUDIT-NAKED-BUT-PLAN` | `audit/prompt_history_gaps_2026_12_27.md` |
| `CON-PENDING-AUDIT-OWED-LEDGER-TRACKING` | `audit/prompt_history_gaps_2026_12_27.md` |
| `CON-PENDING-AUDIT-P1-AGENT-CAP-RECORD` | `audit/prompt_history_gaps_2026_12_27.md` |
| `CON-PENDING-AUDIT-P1-CONTRIBUTOR-INVESTIGATION` | `audit/prompt_history_gaps_2026_12_27.md` |
| `CON-PENDING-AUDIT-P1-KEYSCAN-NAMES` | `audit/prompt_history_gaps_2026_12_27.md` |
| `CON-PENDING-AUDIT-P1-REMAINING-ROWS` | `audit/prompt_history_gaps_2026_12_27.md` |
| `CON-PENDING-AUDIT-P1-SYNC-DEFAULT-ON` | `audit/prompt_history_gaps_2026_12_27.md` |
| `CON-PENDING-AUDIT-PI-FALSE-ALARM` | `audit/prompt_history_gaps_2026_12_27.md` |
| `CON-PENDING-AUDIT-PICKUP-NOTICE` | `audit/prompt_history_gaps_2026_12_27.md` |
| `CON-PENDING-AUDIT-REQUEST-CAPTURE-HOOK` | `audit/prompt_history_gaps_2026_12_27.md` |
| `CON-PENDING-AUDIT-RESEARCH-UNITS` | `audit/prompt_history_gaps_2026_12_27.md` |
| `CON-PENDING-AUDIT-ROOT-REPO-SUBMODULES` | `audit/prompt_history_gaps_2026_12_27.md` |
| `CON-PENDING-AUDIT-SILENT-GATE-NAMES` | `audit/prompt_history_gaps_2026_12_27.md` |
| `CON-PENDING-AUDIT-TOON-HTTP3-BROTLI` | `audit/prompt_history_gaps_2026_12_27.md` |
| `CON-PENDING-AUDIT-TRACKER-EXPORT-STALE` | `audit/prompt_history_gaps_2026_12_27.md` |
| `CON-PENDING-AUDIT-UNDOCUMENTED-COMPONENTS` | `audit/prompt_history_gaps_2026_12_27.md` |
| `CON-PENDING-AUDIT-UNGUARDED-DONE-CLAIMS` | `audit/prompt_history_gaps_2026_12_27.md` |
| `CON-PENDING-AUDIT-V75-MATERIALS` | `audit/prompt_history_gaps_2026_12_27.md` |
| `CON-PENDING-AUDIT-WHY-MISTAKES-ANALYSIS` | `audit/prompt_history_gaps_2026_12_27.md` |
| `CON-PENDING-B11` | `mission/v74/triage_b11_unguarded_done_claims.md` |
| `CON-PENDING-CACHE-ADAPTER` | `guides/full_suite_verdict_cache_adapter.md` |
| `CON-PENDING-CACHE-SEAL-RESTORED-FILE` | `guides/full_suite_verdict_cache_adapter.md` |
| `CON-PENDING-CLEANUP-2026-12-16` | `audit/prompt_history_gaps_2026_12_27.md`, `findings/git_env_class_review_followups_2026-12-21.md` |
| `CON-PENDING-CON446-CHECK-ROBUSTNESS` | `findings/con446_516_517_structural_2026-12-21.md`, `operator_decisions/2026-12-21_decisions.md` |
| `CON-PENDING-CON446-FIX2` | `scripts/ldc_judge.md` |
| `CON-PENDING-CON446-N1-BADGES` | `findings/con446_516_517_structural_2026-12-21.md` |
| `CON-PENDING-CON446-N1-CENSUS` | `findings/con446_516_517_structural_2026-12-21.md` |
| `CON-PENDING-CON446-N1-GATEENV` | `findings/con446_516_517_structural_2026-12-21.md` |
| `CON-PENDING-CON537-DR4A-HIDDEN-REALCHAIN-PREFIX` | `findings/con537_sync_engine_forward_fix_2026-12-18.md` |
| `CON-PENDING-CON537-DR4B-REALCHAIN-AGED-RACE` | `findings/con537_sync_engine_forward_fix_2026-12-18.md` |
| `CON-PENDING-CON537-R31-REMOVAL-OLDBACK-FALSE-DONE` | `findings/con537_sync_engine_forward_fix_2026-12-18.md` |
| `CON-PENDING-CON537-S2B-F4` | `findings/con537_sync_engine_forward_fix_2026-12-18.md` |
| `CON-PENDING-CON537-S2B-PREEXISTING-BLOCKED-CHAIN` | `findings/con537_sync_engine_forward_fix_2026-12-18.md` |
| `CON-PENDING-CON537-S2B-SNAPSHOT-NONE` | `findings/con537_sync_engine_forward_fix_2026-12-18.md`, `manuals/sync_upstreams_manual.md` |
| `CON-PENDING-CON537-STAGEPIN-UNRESOLVED-PARENT` | `findings/con537_sync_engine_forward_fix_2026-12-18.md` |
| `CON-PENDING-CON537-STRICT-AUTOCRLF-FALSE-REFUSAL` | `findings/con537_sync_engine_forward_fix_2026-12-18.md` |
| `CON-PENDING-CON654` | `findings/README.md`, `findings/con654_oracle_review_followups_2026-12-21.md` |
| `CON-PENDING-CON654-F1` | `findings/con654_oracle_review_followups_2026-12-21.md` |
| `CON-PENDING-CON654-F2` | `findings/con654_oracle_review_followups_2026-12-21.md` |
| `CON-PENDING-CON654-F3` | `findings/con654_oracle_review_followups_2026-12-21.md` |
| `CON-PENDING-CON654-F4` | `findings/con654_oracle_review_followups_2026-12-21.md` |
| `CON-PENDING-CON654-F5` | `findings/con654_oracle_review_followups_2026-12-21.md` |
| `CON-PENDING-CON654-F6` | `findings/con654_oracle_review_followups_2026-12-21.md` |
| `CON-PENDING-CON654-F7` | `findings/con654_oracle_review_followups_2026-12-21.md` |
| `CON-PENDING-CON654-P1` | `findings/con654_oracle_review_followups_2026-12-21.md` |
| `CON-PENDING-CON654-P2` | `findings/con654_oracle_review_followups_2026-12-21.md` |
| `CON-PENDING-CON654-P3` | `findings/con654_oracle_review_followups_2026-12-21.md` |
| `CON-PENDING-CON654-P4` | `findings/con654_oracle_review_followups_2026-12-21.md` |
| `CON-PENDING-CON654-P5` | `findings/con654_oracle_review_followups_2026-12-21.md` |
| `CON-PENDING-CTXOPT` | `superpowers/plans/2026-12-24-context-efficiency.md` |
| `CON-PENDING-CTXOPT-WP12-FU` | `scripts/consumer_mode.md`, `scripts/test_consumer_mode_safety.md` |
| `CON-PENDING-CTXOPT-WP12-STRUCT` | `scripts/consumer_mode.md`, `scripts/test_consumer_mode_mutation.md`, `scripts/test_consumer_mode_shapes.md` |
| `CON-PENDING-CTXOPT-WP12-STRUCT-FU` | `scripts/consumer_mode.md` |
| `CON-PENDING-CTXOPT-WP7-SEAM` | `owed_gate_implementations.md` |
| `CON-PENDING-CTXOPT-WP8` | `scripts/cm_live_ab_harness.md`, `scripts/cm_live_ab_harness_mutation_test.md`, `scripts/live_ab.md` (+4 more) |
| `CON-PENDING-CYCLE-TIME` | `scripts/run_full_suite.md` |
| `CON-PENDING-CYCLE-TIME-CACHE` | `findings/README.md`, `findings/cycle_time_cache_parked_2026-12-21.md` |
| `CON-PENDING-CYCLE-TIME-REDBASE` | `findings/README.md`, `findings/covenant_suite_mutation_tests_red_on_base_2026-12-21.md` |
| `CON-PENDING-DYNAMIC-LIMITS` | `host_limits/merge_plan_r2.md` |
| `CON-PENDING-FULLSUITE-HANG-GUARD` | `findings/agent_type_label_gate_hang.md`, `scripts/gate_timing_store.md` |
| `CON-PENDING-G6-GATE-ENV-TEST-MODE-CHECKER` | `findings/g6_review_round3.md` |
| `CON-PENDING-G6-N6` | `findings/g6_review_round3.md` |
| `CON-PENDING-G6-N7` | `findings/g6_review_round3.md` |
| `CON-PENDING-G6-N8` | `findings/g6_review_round3.md` |
| `CON-PENDING-G6-N9-F12` | `findings/g6_review_round3.md` |
| `CON-PENDING-G6-R1-10-GATE-WORDING` | `findings/g6_review_round5.md` |
| `CON-PENDING-G6-R1-13-PROBE-TEXT` | `findings/g6_review_round5.md` |
| `CON-PENDING-G6-R1-7-LINK-IN-H1` | `findings/g6_review_round5.md`, `scripts/cm_exported_doc_visually_validated.md` |
| `CON-PENDING-G6-R1-8-HTML-COMMENT` | `findings/g6_review_round5.md` |
| `CON-PENDING-G6-R4-C7` | `findings/g6_review_round5.md` |
| `CON-PENDING-G6-R4-C8` | `findings/g6_review_round5.md` |
| `CON-PENDING-G6-R4-C9` | `findings/g6_review_round5.md` |
| `CON-PENDING-G6-R4-NEEDS-PER-FIXTURE` | `findings/g6_review_round5.md` |
| `CON-PENDING-G6-R5-10-STEM-CONTAINMENT` | `findings/g6_review_round5.md` |
| `CON-PENDING-G6-R5-C7` | `findings/g6_review_round5.md` |
| `CON-PENDING-G6-R5-D3` | `findings/g6_review_round5.md` |
| `CON-PENDING-G6-R5-D6` | `findings/g6_review_round5.md` |
| `CON-PENDING-G6-R6-E3` | `findings/g6_review_round5.md` |
| `CON-PENDING-G6-R6-E4` | `findings/g6_review_round5.md` |
| `CON-PENDING-G6-SHARED-PDF-PROBE` | `findings/g6_review_round3.md`, `findings/g6_review_round5.md`, `guides/setup_script.md` |
| `CON-PENDING-G6-SOURCE-H1-VIA-PANDOC` | `findings/g6_review_round5.md`, `scripts/cm_exported_doc_visually_validated.md` |
| `CON-PENDING-G6-V2-PDF-MATCHER-NEEDLE` | `findings/g6_review_round5.md`, `scripts/cm_exported_doc_visually_validated.md` |
| `CON-PENDING-GATE-TIMING-STORE` | `findings/agent_type_label_gate_hang.md`, `scripts/gate_timing_store.md` |
| `CON-PENDING-GIT-ENV-B4-TMPDIR` | `findings/git_env_class_review_followups_2026-12-21.md` |
| `CON-PENDING-GIT-ENV-CENSUS-SEAM` | `findings/git_env_class_review_followups_2026-12-21.md` |
| `CON-PENDING-GIT-ENV-CLASS` | `host_limits/evidence/r8_2026-12-16/README.md` |
| `CON-PENDING-GIT-ENV-R2-4` | `findings/git_env_class_review_followups_2026-12-21.md` |
| `CON-PENDING-GIT-ENV-R2-5` | `findings/git_env_class_review_followups_2026-12-21.md` |
| `CON-PENDING-GIT-ENV-SOURCED-DATA` | `findings/README.md`, `findings/git_env_class_review_followups_2026-12-21.md` |
| `CON-PENDING-GIT-ENV-STRAY-NORM` | `findings/git_env_class_review_followups_2026-12-21.md` |
| `CON-PENDING-GIT-ENV-TS-FORM` | `findings/git_env_class_review_followups_2026-12-21.md` |
| `CON-PENDING-HDR-MANIFEST` | `findings/header_manifest_gates_followups_2026-12-18.md`, `findings/scratch_root_decision_inventory_2026-12-18.md` |
| `CON-PENDING-INSTALLSH-DOCS-STALE` | `scripts/install.md` |
| `CON-PENDING-INSTALLSH-NEIGHBOUR` | `scripts/install.md` |
| `CON-PENDING-INSTALLSH-R3-2` | `scripts/install.md` |
| `CON-PENDING-INSTALLSH-R3-3` | `scripts/install.md` |
| `CON-PENDING-INSTALLSH-R3-4` | `scripts/install.md` |
| `CON-PENDING-INSTALLSH-R3-5` | `scripts/install.md` |
| `CON-PENDING-INSTALLSH-R3-6` | `scripts/install.md` |
| `CON-PENDING-INSTALLSH-R3-7` | `scripts/install.md` |
| `CON-PENDING-INSTALLSH-R3-8` | `scripts/install.md` |
| `CON-PENDING-INSTALLSH-R3-9` | `scripts/install.md` |
| `CON-PENDING-INSTALLSH-RELEASE-PIN` | `guides/setup_script.md`, `scripts/install.md`, `security/SLSA_LEVEL.md` |
| `CON-PENDING-INTAKE-LINT-ANCHORS` | `guides/intake_lint_guide.md` |
| `CON-PENDING-KILLPG-GUARD-MAIN-TESTS` | `findings/con537_sync_engine_forward_fix_2026-12-18.md` |
| `CON-PENDING-LDC-BASE-IS-CALLER-CLAIM` | `findings/con446_516_517_round3_followups_2026-12-20.md` |
| `CON-PENDING-LDC-CALLER-IN-BAND` | `findings/con446_516_517_round3_followups_2026-12-20.md` |
| `CON-PENDING-LDC-CHECK-CHANGE-REVIEW` | `findings/con446_516_517_round3_followups_2026-12-20.md` |
| `CON-PENDING-LDC-CHECK-SOURCED-LIBS` | `findings/con446_516_517_round3_followups_2026-12-20.md` |
| `CON-PENDING-LDC-CLEANUP-NO-TRAP` | `findings/con446_516_517_round3_followups_2026-12-20.md` |
| `CON-PENDING-MAIN-GATES-F3-TOKEN-FORM` | `host_limits/pending_main_gates.md` |
| `CON-PENDING-MAIN-GATES-F4-F5` | `host_limits/pending_main_gates.md` |
| `CON-PENDING-MAIN-GATES-F4-STALE-RANGE` | `host_limits/pending_main_gates.md` |
| `CON-PENDING-MAIN-GATES-F6-F9-NITS` | `host_limits/pending_main_gates.md` |
| `CON-PENDING-MAIN-GATES-M1-M2` | `host_limits/pending_main_gates.md` |
| `CON-PENDING-MAIN-GATES-M2-MUTANT` | `host_limits/pending_main_gates.md` |
| `CON-PENDING-MAIN-GATES-MUTANT-RB1` | `host_limits/pending_main_gates.md` |
| `CON-PENDING-MAIN-GATES-MUTANT-RB6` | `host_limits/pending_main_gates.md` |
| `CON-PENDING-MAIN-GATES-ORIG-HEAD` | `host_limits/pending_main_gates.md` |
| `CON-PENDING-MAIN-GATES-R2-4-UNFILED-IDS` | `host_limits/pending_main_gates.md` |
| `CON-PENDING-MAIN-M1` | `findings/g6_review_round3.md` |
| `CON-PENDING-MAIN-M2` | `findings/g6_review_round3.md` |
| `CON-PENDING-MAIN-M3` | `findings/g6_review_round3.md` |
| `CON-PENDING-MAIN-README-BADGES-F3` | `findings/readme_badges_followups_2026-12-21.md` |
| `CON-PENDING-MAIN-README-BADGES-F4` | `findings/readme_badges_followups_2026-12-21.md` |
| `CON-PENDING-MAIN-README-BADGES-F5` | `findings/readme_badges_followups_2026-12-21.md` |
| `CON-PENDING-MAIN-README-BADGES-GAP` | `findings/readme_badges_followups_2026-12-21.md` |
| `CON-PENDING-MAIN-README-BADGES-N2` | `findings/readme_badges_followups_2026-12-21.md` |
| `CON-PENDING-MAIN-README-BADGES-N3` | `findings/readme_badges_followups_2026-12-21.md` |
| `CON-PENDING-MAIN-README-BADGES-R3-1` | `findings/readme_badges_followups_2026-12-21.md` |
| `CON-PENDING-MAIN-README-BADGES-R3-2` | `findings/readme_badges_followups_2026-12-21.md` |
| `CON-PENDING-MAIN-README-BADGES-R3-3` | `findings/readme_badges_followups_2026-12-21.md` |
| `CON-PENDING-MAINFIX-R3-1` | `findings/README.md`, `findings/mainfix_review_followups_2026-12-21.md`, `scripts/cm_dependency_adoption_admitted.md` |
| `CON-PENDING-MAINFIX-R3-2` | `findings/mainfix_review_followups_2026-12-21.md` |
| `CON-PENDING-MAINFIX-R3-6` | `findings/mainfix_review_followups_2026-12-21.md` |
| `CON-PENDING-MANIFEST-PER-ROW-TIMEOUT` | `guides/full_suite_runner_guide.md` |
| `CON-PENDING-MANUAL-QA` | `scripts/release_all.md` |
| `CON-PENDING-MD-TO-DB-DESCRIPTION-OVERWRITE` | `guides/intake_lint_guide.md` |
| `CON-PENDING-OPERATOR-DECISIONS-1223` | `guides/full_suite_runner_guide.md` |
| `CON-PENDING-PARALLEL-RETEST` | `guides/full_suite_runner_guide.md` |
| `CON-PENDING-POPPLER-SETUP-DEP` | `guides/setup_script.md` |
| `CON-PENDING-PRE-N-CANON-AMENDMENT` | `findings/release_tag_readers_unfiled_2026-12-15.md`, `guides/release_publishing_guide.md` |
| `CON-PENDING-PRE-N-HANDOVER-FOREIGN-TAG` | `findings/release_tag_readers_unfiled_2026-12-15.md` |
| `CON-PENDING-PRE-N-NOTES-END-FALLBACK` | `findings/release_tag_readers_unfiled_2026-12-15.md` |
| `CON-PENDING-PRE-N-PLACEHOLDER-MEANING` | `findings/release_tag_readers_unfiled_2026-12-15.md` |
| `CON-PENDING-PRE-N-RESTART` | `findings/release_tag_readers_unfiled_2026-12-15.md`, `guides/release_publishing_guide.md`, `scripts/release_all.md` (+1 more) |
| `CON-PENDING-PRE-N-RM1A-RM1B` | `findings/release_tag_readers_unfiled_2026-12-15.md` |
| `CON-PENDING-PRE-N-RM2` | `findings/release_tag_readers_unfiled_2026-12-15.md` |
| `CON-PENDING-PRE-N-RM3` | `findings/release_tag_readers_unfiled_2026-12-15.md` |
| `CON-PENDING-PRE-N-TO-FINAL` | `findings/release_tag_readers_unfiled_2026-12-15.md`, `guides/release_publishing_guide.md`, `scripts/release_all.md` (+1 more) |
| `CON-PENDING-R2RUNNER-ITEM` | `scripts/created_at_r2_mutation_runner.md` |
| `CON-PENDING-README-BADGE-DRIFT` | `findings/README.md`, `findings/con446_516_517_round2_followups_2026-12-20.md`, `findings/con446_516_517_round3_followups_2026-12-20.md` |
| `CON-PENDING-RELEASE-TAG-BEFORE-QA` | `superpowers/plans/2026-12-20-release-tag-before-qa.md` |
| `CON-PENDING-RUNALL-BUDGET` | `scripts/recent_work_validate.md` |
| `CON-PENDING-SCANNER` | `findings/scanner_structural_owed_2026-12-21.md` |
| `CON-PENDING-SCANNER-BUDGETS` | `findings/scanner_structural_owed_2026-12-21.md` |
| `CON-PENDING-SCANNER-CUSTODY` | `findings/scanner_structural_owed_2026-12-21.md` |
| `CON-PENDING-SCANNER-FIXTURES` | `findings/scanner_structural_owed_2026-12-21.md` |
| `CON-PENDING-SCANNER-INVENTORY` | `findings/scanner_structural_owed_2026-12-21.md` |
| `CON-PENDING-SCANNER-NEEDLES` | `findings/scanner_structural_owed_2026-12-21.md` |
| `CON-PENDING-SCANNER-PREFLIGHT-MANIFEST` | `findings/scanner_structural_owed_2026-12-21.md` |
| `CON-PENDING-SCANNER-PROVENANCE` | `findings/scanner_structural_owed_2026-12-21.md` |
| `CON-PENDING-SCANNER-REASONS` | `findings/scanner_structural_owed_2026-12-21.md` |
| `CON-PENDING-SCANNER-T22-NOTRUN` | `findings/scanner_structural_owed_2026-12-21.md` |
| `CON-PENDING-SCANNER-TESTID` | `findings/scanner_structural_owed_2026-12-21.md` |
| `CON-PENDING-SCANNER-TRIAGE` | `findings/scanner_structural_owed_2026-12-21.md` |
| `CON-PENDING-SCANNER-UNPINNED` | `findings/scanner_structural_owed_2026-12-21.md` |
| `CON-PENDING-SCANNER-WAIVER-AMBIENT` | `findings/scanner_structural_owed_2026-12-21.md`, `scripts/scan_engine.md` |
| `CON-PENDING-SPEED-FRAGMENT-FILES` | `guides/review_speed_process.md` |
| `CON-PENDING-SPEED-J12-GATES` | `guides/review_speed_process.md` |
| `CON-PENDING-SPEED-PRECHECK-SEAM` | `guides/review_speed_process.md` |
| `CON-PENDING-SPEED-QUOTA-DISPATCH` | `guides/review_speed_process.md` |
| `CON-PENDING-SPEED-S3-FU-JOURNAL` | `scripts/precheck.md` |
| `CON-PENDING-SPEED-S3-FU-RULES` | `scripts/precheck.md` |
| `CON-PENDING-SPEED-S3-FU-SHEBANG` | `scripts/precheck.md` |
| `CON-PENDING-SPEED-VERDICT-CACHE` | `guides/review_speed_process.md` |
| `CON-PENDING-T119-T116-IMPL` | `scripts/test_skip_t119_t116_mutation.md`, `scripts/test_token_stability_red.md`, `scripts/test_tool_deferral_red.md` |
| `CON-PENDING-TAGQA-R3-3` | `superpowers/plans/2026-12-20-release-tag-before-qa.md` |
| `CON-PENDING-TAGQA-R4-1` | `superpowers/plans/2026-12-20-release-tag-before-qa.md` |
| `CON-PENDING-TAGQA-R5-F2` | `superpowers/plans/2026-12-20-release-tag-before-qa.md` |
| `CON-PENDING-TAGQA-STRUCTURAL-1A` | `superpowers/plans/2026-12-20-release-tag-before-qa.md` |
| `CON-PENDING-TAR-DRY-VS-REAL-ASYMMETRY` | `findings/con446_516_517_round3_followups_2026-12-20.md` |
| `CON-PENDING-TAR-PUSHURL-PER-REMOTE-CONFIG` | `findings/con446_516_517_round3_followups_2026-12-20.md` |
| `CON-PENDING-TERMINATOR-DEPENDABOT` | `mission/v74/P1_items_census.md` |
| `CON-PENDING-TOPOLOGY` | `guides/full_suite_runner_guide.md` |
| `CON-PENDING-TRIAGE-B1` | `guides/full_suite_runner_guide.md` |
| `CON-PENDING-TRIAGE-B2` | `scripts/test_token_stability_red.md`, `scripts/test_tool_deferral_red.md` |
| `CON-PENDING-TRIAGE-B5` | `scripts/submodule_pin_not_downgraded_mutation_shard_1of6.md`, `scripts/submodule_pin_not_downgraded_mutation_shard_2of6.md`, `scripts/submodule_pin_not_downgraded_mutation_shard_3of6.md` (+3 more) |
| `CON-PENDING-TRIAGE-G6` | `findings/g6_review_round3.md`, `findings/g6_review_round4.md`, `findings/g6_review_round5.md` |
| `CON-PENDING-TRIAGE-G6-N3` | `findings/g6_review_round3.md` |
| `CON-PENDING-TRIAGE-G6-N4` | `findings/g6_review_round3.md` |
| `CON-PENDING-V74-PRE-N` | `findings/release_tag_readers_unfiled_2026-12-15.md`, `scripts/release_all.md`, `scripts/release_changelog.md` |
| `CON-PENDING-V74-SCANNER-CLUSTER` | `findings/scanner_structural_owed_2026-12-21.md` |
