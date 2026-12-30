# Mission Records

**Revision:** 29
**Last modified:** 2026-12-30T12:00:00Z

Mission tracking. Every phase artefact is indexed here so none is an orphan (§11.4.212).

| Document | Purpose |
| --- | --- |
| [MISSION.md](v74/MISSION.md) | v74 mission artefact |
| [P1_items_census.md](v74/P1_items_census.md) | v74 mission artefact |
| [P1_prompt_archaeology.md](v74/P1_prompt_archaeology.md) | v74 mission artefact |
| [P2_anchor_enforcement_gap.md](v74/P2_anchor_enforcement_gap.md) | v74 mission artefact |
| [P2_danger_zones.md](v74/P2_danger_zones.md) | v74 mission artefact |
| [P2_test_type_coverage.md](v74/P2_test_type_coverage.md) | v74 mission artefact |
| [P3_bridge_repair.md](v74/P3_bridge_repair.md) | v74 mission artefact |
| [P3_speckit_lifecycle.md](v74/P3_speckit_lifecycle.md) | v74 mission artefact |
| [P4_danger_zones_remediation.md](v74/P4_danger_zones_remediation.md) | v74 mission artefact |
| [P4_doc_obligations.md](v74/P4_doc_obligations.md) | v74 mission artefact |
| [P4_guard_custody.md](v74/P4_guard_custody.md) | v74 mission artefact |
| [P4_done_claims_proposal.md](v74/P4_done_claims_proposal.md) | decision record: the 36 unguarded done-claims are listed as owed in the V74 changelog; post-tag options |
| [P4_jev_calibration.md](v74/P4_jev_calibration.md) | v74 mission artefact |
| [P4_silent_debt_anchors.md](v74/P4_silent_debt_anchors.md) | v74 mission artefact |
| [P5_doc_materials_audit.md](v74/P5_doc_materials_audit.md) | v74 mission artefact |
| [P5_docs_sync_final.md](v74/P5_docs_sync_final.md) | P5 closing sync record: twins/export/badges in sync; 6 material items still out of sync |
| [P5_docs_sync_r2.md](v74/P5_docs_sync_r2.md) | P5 round 2: doc-links/export/trackers re-synced; 4 §11.4.18 guides written (ratchet gate FAIL→PASS); the tracker table-form revision regression located in `export_revision.go`; 5 items still out of sync |
| [P7_llm_catalog_integration_plan.md](v74/P7_llm_catalog_integration_plan.md) | v74 mission artefact |
| [P7_llm_catalog_live_test.md](v74/P7_llm_catalog_live_test.md) | P7 live integration test against LLM Catalog (§11.4.212 reachability) |
| [P4_codegraph_lumen_efficiency.md](v74/P4_codegraph_lumen_efficiency.md) | doc |
| [P4_e2e_false_failure.md](v74/P4_e2e_false_failure.md) | doc |
| [P4_helixqa_gap.md](v74/P4_helixqa_gap.md) | doc |
| [P4_custody_progress.md](v74/P4_custody_progress.md) | custody chain adoption progress |
| [P4_lumen_zero_files.md](v74/P4_lumen_zero_files.md) | Lumen '0 files' root cause (reporting false-null, not a coverage limit) |
| [P4_submodule_state.md](v74/P4_submodule_state.md) | 27 of 29 submodules orphaned (no .git); manifest gate BLIND |
| [P4_test_type_final.md](v74/P4_test_type_final.md) | 12 of 15 test types with a real executed PASS |
| [P6_release_readiness.md](v74/P6_release_readiness.md) | release dry-run blockers and tag convention |
| [P6_release_evidence_prep.md](v74/P6_release_evidence_prep.md) | the FULL-gate evidence schema quoted from `release_all.sh`, the two `docs/qa/release-evidence/` templates, and what stays UNCONFIRMED |
| [P8_pr_merge_survey.md](v74/P8_pr_merge_survey.md) | per-branch merge survey for both repos (survey only, nothing merged) |
| [triage_b11_unguarded_done_claims.md](v74/triage_b11_unguarded_done_claims.md) | proposal table for the 36 unguarded done-claims (no tracker change) |
| [P4_custody_evidence_floor.md](v74/P4_custody_evidence_floor.md) | why CON-411 cannot close on artifact evidence and CON-313 has no executable guard |
| [P2_gate_crash_scan.md](v74/P2_gate_crash_scan.md) | 5 dead gates (sh vs bash-only lib), 8 suspects cleared, 254 unbound rules |
| [P2_astgrep_rule_scope.md](v74/P2_astgrep_rule_scope.md) | why 66 unchecked-throwing-call findings are not defects (3 proofs) |
| [UNFINISHED_CODE.md](v76/UNFINISHED_CODE.md) | v76 unfinished-code inventory (markers, stubs, empty bodies, hardcoded returns) — 19 class-(a), 16 class-(b), 5 class-(c), 15 class-(d); nothing fixed |
| [unfinished_code.tsv](v76/unfinished_code.tsv) | machine-readable companion: `path<TAB>line<TAB>pattern<TAB>class<TAB>what_is_missing` (55 rows) |
| [TEST_TYPE_AUDIT.md](v76/TEST_TYPE_AUDIT.md) | v76 §11.4.27/§11.4.169 test-type audit: gate PASS (13 COVERED / 2 PARTIAL / 0 ABSENT), 13 types with fresh executed PASS, performance+benchmarking have no default-tier row, HelixQA banks (202) unexecuted, 127 unlisted files all accounted for, quarantine gate latent |
| [PARTIAL_CLOSURE_STATUS.md](v76/PARTIAL_CLOSURE_STATUS.md) | v76 status + closure plan for the two §11.4.27 types that stay PARTIAL (full-automation, HelixQA): the quoted coverage line, the 5 failing self-test assertions traced to ONE test-instrument env leak (CON-678), the second blocker (61 of 198 mutant anchors no longer anchor), the 6 of 8 HelixQA replace targets missing plus the unrun banks, and the tracked items — CON-668 / CON-678 |
| [RISK_AUDIT.md](v76/RISK_AUDIT.md) | v76 exhaustive risk audit (weak spots, danger zones, gaps no gate catches): 14 findings (2 CRITICAL / 4 HIGH / 6 MEDIUM / 2 LOW), each with file:line, why it is dangerous, and a concrete fix; §4 records the axes measured and found clean |
| [risk.tsv](v76/risk.tsv) | machine-readable companion: `severity<TAB>file<TAB>line<TAB>class<TAB>issue<TAB>fix` (14 rows) |
| [DOC_AUDIT.md](v76/DOC_AUDIT.md) | v76 documentation completeness and sync audit |
| [PROMPT_RECOVERY.md](v76/PROMPT_RECOVERY.md) | v76 operator-prompt recovery: every requirement ever stated, and whether it was actually done |
| [SPECKIT_STATE.md](v76/SPECKIT_STATE.md) | v76 SPECKIT STATE — the exact current state of the SpecKit / Superpowers / Superspec machinery |
| [WORK_INVENTORY.md](v76/WORK_INVENTORY.md) | v76 work inventory — every open workable item, classified |
| [TRIAGE.md](v76/TRIAGE.md) | v76 triage of the 546 open workable items |
| [MISSION.md](v75/MISSION.md) | Mission v75 — Full Corpus Completion |
| [PHASE2_FINDINGS.md](v75/PHASE2_FINDINGS.md) | v75 phase 2 — consolidated discovery findings (5 of 9 lanes returned) |
| [P4_custody_blockers_round2.md](v74/P4_custody_blockers_round2.md) | P4 custody round 2: what closed, and the MEASURED blockers on the rest |
| [LLM_CATALOG_LOOP.md](v74/LLM_CATALOG_LOOP.md) | LLM Catalog verification loop runbook: re-measured pin states (22 behind `main`), `--check` re-confirmed lying (I1 still open), exact v74 `--ref` command sequence, and a measured 8-stage `ci-local` assessment (I5 fixed) |
- [P1_prompt_archaeology_r2.md](v74/P1_prompt_archaeology_r2.md) — round-2 archaeology: 15 NEW operator requirements, 13 missing

- [v74 manual QA catalogue](../qa/v74_manual_qa_catalogue.md) — ordered operator QA steps and the result form for the v74 tag
- [v74 bar reconciliation](v74/BAR_RECONCILE_PROPOSAL.md) — APPROVED 2026-12-20 (D1-D4 and D8 decided, D5-D7 open): reduced blocking set of the 98-item bar (16 open blockers inside it, all decided, plus CON-459 outside the bar: 17); row data in [bar_reconcile_proposal.tsv](v74/bar_reconcile_proposal.tsv)
- [v74 manual release-notes step](../qa/v74_manual_release_notes_step.md) — DRAFT manual step replacing CON-641 (HLBA-2) for the v74 tag

## Mission records not indexed here before 2026-12-09

The purpose column is each document's own H1.

| Document | Purpose |
| --- | --- |
| [OPERATOR_ACTIONS.md](v74/OPERATOR_ACTIONS.md) | v74 — Operator actions required: the four tag-bar items that no agent may complete |
| [RELEASE_PRECONDITIONS.md](v74/RELEASE_PRECONDITIONS.md) | v74 — §11.4.40 Release Preconditions Assessment |
| [SCOPE_DECISION.md](v74/SCOPE_DECISION.md) | v74 Scope Decision — the bar for the tag |
| [T006_secret_canon_590_591.md](v74/evidence/T006_secret_canon_590_591.md) | T006 — CON-590 and CON-591: the shared credential primitive's false negatives |
| [ANCHOR_GAPS.md](v77/ANCHOR_GAPS.md) | v77 Phase 1 — per-anchor enforcement inventory (which anchors lack implementation) |
| [FORGOTTEN.md](v77/FORGOTTEN.md) | FORGOTTEN — commitments written down but absent from code or tracker (v77 phase 1) |
| [ISSUES_LEDGER.md](v77/ISSUES_LEDGER.md) | Consolidated issue ledger — phase 1 discovery (v77) |
| [LLM_CATALOG_STATE.md](v77/LLM_CATALOG_STATE.md) | LLM Catalog — consumer state for the v77 LIVE-testing loop (Phase 1 discovery) |
| [MATERIALS.md](v77/MATERIALS.md) | v77 Phase 1 — Documentation and materials completeness |
| [REQUIREMENTS.md](v77/REQUIREMENTS.md) | v77 Phase 1 — Requirement recovery: every operator requirement ever stated, and whether it was actually done |
| [RISKS_NEW.md](v77/RISKS_NEW.md) | RISKS_NEW — Phase 1 discovery: unnamed risk in the code that runs on every commit, release and gate execution |
| [SESSION_KNOWLEDGE.md](v77/SESSION_KNOWLEDGE.md) | Session knowledge — v77 (the entry point for a switching agent) |
| [SPEC002_READY.md](v77/SPEC002_READY.md) | Spec 002 is ready — the blocker is fixed, the spec is landed, plan and tasks are the next two commands |
| [SPECKIT_STATE.md](v77/SPECKIT_STATE.md) | v77 SPECKIT STATE — the exact SpecKit / Superspec state on which the v77 plan must be built |
| [TEST_COVERAGE.md](v77/TEST_COVERAGE.md) | v77 Phase 1 — test-type coverage, smallest detail (§11.4.27 / §11.4.169 / §11.4.289) |
| [UNBUILT_PROMISES.md](v77/UNBUILT_PROMISES.md) | v77 Phase 1 — Unbuilt promises: features and changes described in this project's own writing but never built |
| [UNFINISHED.md](v77/UNFINISHED.md) | v77 Phase 1 — Unfinished-code discovery (exhaustive scan) |
| [WORK_INVENTORY.md](v77/WORK_INVENTORY.md) | Mission v77 - Phase 1 Discovery: Trustworthy Open-Work Inventory |
