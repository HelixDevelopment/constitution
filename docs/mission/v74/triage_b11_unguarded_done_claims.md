# Triage b11: 36 unguarded done-claims (CM-STATUS-CUSTODY RATCHET-GROWTH)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-24 |
| Last modified | 2026-12-24T11:00:00Z |
| Status | proposal, no tracker or ratchet change |
| Roadmap item | CON-PENDING-B11 |

Base github/main 65585fce. Sweep result on that base: done=131 complete=50 incomplete=81 ratchet=45 new=36, VERDICT FAIL (re-measured in this change).

## Why nothing was registered or demoted in this PR

A registration is not a data row. The sanctioned path (scripts/custody/record_custody_pairs.sh) needs, per item, a live guard wrapper under scripts/custody/guards/, a verified prefix_ref (the fix commit whose parent holds the pre-fix artifact), a control needle, and a harness run that observes RED on the pre-fix blob and GREEN x3 on distinct fingerprints. That is about 260 lines of guard plus probe DATA per item. The tracker column commit_ref is empty for all 666 rows, so it says nothing either way; several records do name fix commits in their text (CON-674 fixed in 1aabae51, CON-652 red command 1ea5e59c^, CON-373 green at dba74433, CON-443 695de4d9) and CON-436 is already declared in the harness with prefix_ref ff5f6e16. Those are candidates for a later registration batch; this change did not verify that any of them works as a prefix_ref in the harness. Measured blockers for CON-009, 096, 271, 313, 399 and 436 are already recorded in P4_custody_evidence_floor.md (see its table). Writing rows by hand or from a green run on the current tree alone is the fabricated pair that 11.4.115(F) forbids, and widening the ratchet is excluded by the standing decision. Demotion needs the engine and evidence not readable here, so it is left to the operator.

Counts: registered 0, demoted 0, left for operator 36.

Legend: A = an executable guard exists and looks plausible, registration work needed; A? = a guard exists but only SKIPs or was not run here, so it is not evidence; B = the candidate guard fails on current main (see CON-423/CON-436 below); C = no guard found by searching tests/, scripts/ and docs/qa/ for the item id. Guards named in a row were run once (env -i, fake HOME, nice 15, timeout 240) only where the row says so; rows saying exists (not run) were not run. A timeout means not finished, not failed. SKIP is never counted as evidence. CON-423 and CON-436 fail because their fake gitleaks is rejected by the scanner sha256 pin since 2cb0bc13 (fix proposed in PR task/v74-triage-b12), not because the fixes regressed.

| Item | Type/Status | Evidence found | Class | Proposed action |
| --- | --- | --- | --- | --- |
| CON-008 | Task/Completed | documented limit; no guard | C: evidence-only candidate (known-limit-recorded) | operator: evidence-only closure via engine |
| CON-009 | Task/Completed | scripts/fastcycle/tests/test_fc_supervisor_v4r5_findings.sh exists; P4 doc: SUMMARY pass=112 fail=1, exit 1, 3m03s | A?: guard red at HEAD per P4 | operator (blocker recorded in P4_custody_evidence_floor.md) |
| CON-046 | Bug/Fixed | cm_submodule_pin_not_downgraded(+_mutation_test); mutation test timed out 240s (slow, not failed) | A: guard exists, unregistered; needs live RED guard + prefix_ref | register via record_custody_pairs.sh (new declaration + guard wrapper) |
| CON-096 | Bug/Fixed | scripts/multitrack/test_multitrack_sessions_pid_status.sh rc 77 SKIP; record names scripts/multitrack/test_multitrack_supervisor_wiring.sh (exit 77 per P4 doc: mock claude not reachable) | A?: SKIPs | operator: topology needed (P4_custody_evidence_floor.md) |
| CON-158 | Bug/RFT | validation/test_meta_test_verification_r1_regression.sh exists (not run) | A: guard exists | register after RED on pre-fix blob |
| CON-171 | Bug/Fixed | codegraph/tests/test_patch_machinery_mutations.sh exists (not run) | A | register |
| CON-176 | Task/Completed | named in scripts/codegraph/tests/test_patch_machinery_mutations.sh (reviewer mutant RP3) | A? | operator |
| CON-252 | Bug/Fixed | docs/qa/docs_lane_2026_12_06/check.sh (PASS per review) | A: guard exists | register after RED on pre-fix state |
| CON-271 | Task/Completed | commit-trailer fix; prose/ledger | C: evidence-only candidate | operator |
| CON-313 | Bug/Fixed | Go test scripts/workable-items/cmd/workable-items/created_at_preservation_test.go; blocker: guard_path must be executable (P4_custody_evidence_floor.md) | C: guard is not executable, schema gap | operator: schema extension or wrapper script; not a demotion |
| CON-373 | Bug/Fixed | record: green at dba74433 and later; destructive-path guard suite (test_guard_destructive_paths.sh / test_guard_bypasses.py) is the likely guard, not named | C/A?: guard not named | operator: name guard, then register |
| CON-399 | Task/Completed | documented limit in script header | C: evidence-only candidate (known-limit-recorded) | operator |
| CON-402 | Bug/RFT | tests/test_git_env_class.sh and tests/test_full_suite_manifest_gate_git_env.sh; test_git_env_class timed out 240s | A | register (slow guard) |
| CON-423 | Bug/Fixed | tests/security/test_history_secret_scan_deadlock.sh 14/19: fake gitleaks rejected by scanner sha256 pin since 2cb0bc13 | B: guard red for a test-harness reason, not a product regression | PR task/v74-triage-b12 fixes the test |
| CON-436 | Bug/Fixed | tests/security/test_history_secret_scan_ref_collision.sh 2/9: same pin cause; harness already declares CON-436 (prefix_ref ff5f6e16, con436_fetched_ref_collision_live.sh) which exits 2 SKIPPED-INSTRUMENT-BLIND per P4 doc | B | PR task/v74-triage-b12; then registration |
| CON-443 | Task/Completed | tests/release/test_pr_landing_check.sh exists; record names commit 695de4d9 | A? | operator |
| CON-446 | Bug/RFT | tests/release/test_con446_516_517.sh PASS 128/0; repro UNREPRODUCED | A: guard passes; no RED-on-pre-fix, UNREPRODUCED | register as PROVISIONAL only after RED; do not call verified |
| CON-450 | Bug/Fixed | scripts/fastcycle/tests/test_fc_safepath_v4r12.sh, tests/test_git_env_census_differential.sh | A | register |
| CON-453 | Bug/Fixed | tests/security/test_history_read_time_hiding.sh SKIP (needs real gitleaks) - not evidence | A?: only SKIP here | operator: provide pinned gitleaks host or leave |
| CON-496 | Task/Completed | declaration of PR delivery (config/data) | C: evidence-only candidate (config-data) | operator |
| CON-516 | Bug/RFT | same as CON-446 | same | same |
| CON-517 | Bug/RFT | same as CON-446 | same | same |
| CON-539 | Bug/Fixed | tests/security/test_security_scripts_mutations.sh exists (not run) | A | register |
| CON-585 | Bug/RFT | tests/security/test_gitleaks_run_scan_replace.sh SKIP (needs real gitleaks); tests/security/test_scanner_cluster.sh FAILS 151/288 here (125 scanner-missing); repro UNREPRODUCED | A?: SKIP/fail for missing scanner | operator: host with pinned gitleaks |
| CON-586 | Bug/RFT | tests/security/test_gitleaks_run_scan_replace.sh SKIP (needs real gitleaks); tests/security/test_scanner_cluster.sh FAILS 151/288 here (125 scanner-missing); repro UNREPRODUCED | A?: SKIP/fail for missing scanner | operator: host with pinned gitleaks |
| CON-589 | Bug/RFT | tests/security/test_gitleaks_run_scan_replace.sh SKIP (needs real gitleaks); tests/security/test_scanner_cluster.sh FAILS 151/288 here (125 scanner-missing); repro UNREPRODUCED | A?: SKIP/fail for missing scanner | operator: host with pinned gitleaks |
| CON-590 | Bug/Fixed | tests/workable_items/test_secret_canon.py PASS 50/0 | A: clear candidate | register (needs prefix_ref of fix commit) |
| CON-591 | Bug/Fixed | same as CON-590 | A | register |
| CON-624 | Task/Completed | PR bookkeeping; anchor gates PASS | C: evidence-only candidate (ledger-bookkeeping) | operator |
| CON-638 | Feature/Implemented | no guard named | C | operator |
| CON-647 | Task/Completed | scripts/gates/cm_production_readiness_tracker_present.sh exists | A? | operator |
| CON-652 | Bug/Fixed | tests/test_full_suite_tree_ident_submodules.sh (7/0 per review); record names commit 1ea5e59c^ as red | A: guard exists | register (candidate prefix_ref 1ea5e59c, unverified) |
| CON-653 | Bug/RFT | tests/test_git_env_class.sh (timed out 240s here) | A | register; item also says census not PASS on main - confirm |
| CON-673 | Bug/Fixed | scripts/gates/cm_gate_env_reads_allowlisted.sh PASS (359 gates) | A: clear candidate | register |
| CON-674 | Bug/Fixed | scripts/hooks/test_guard_destructive_paths.sh named in record; fixed in 1aabae51 per record | A: guard exists | register (candidate prefix_ref 1aabae51, unverified) |
| CON-675 | Bug/Fixed | destructive-path guard suite likely (not named in record) | C/A?: guard not named | operator: name guard, then register |
