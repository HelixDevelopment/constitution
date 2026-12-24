# Triage b11: 36 unguarded done-claims (CM-STATUS-CUSTODY RATCHET-GROWTH)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-24 |
| Status | proposal, no tracker or ratchet change |
| Roadmap item | CON-PENDING-B11 |

Base github/main 65585fce. Sweep result on that base: done=131 complete=50 incomplete=81 ratchet=45 new=36, VERDICT FAIL (re-measured in this change).

## Why nothing was registered or demoted in this PR

A registration is not a data row. The sanctioned path (scripts/custody/record_custody_pairs.sh) needs, per item, a live guard wrapper under scripts/custody/guards/, a verified prefix_ref (the fix commit whose parent holds the pre-fix artifact), a control needle, and a harness run that observes RED on the pre-fix blob and GREEN x3 on distinct fingerprints. Existing registrations (e.g. CON-425) are about 260 lines of guard plus probe DATA each. No item below has a recorded fix commit (commit_ref is empty for all 36), so no prefix_ref can be taken from the record. Writing the rows by hand or from a green run on the current tree alone is the fabricated pair that 11.4.115(F) forbids, and widening the ratchet is excluded by the standing decision. Demotion needs the engine and a reading of each item's evidence; the evidence for most items is not in the record, so demotion is left to the operator.

Counts: registered 0, demoted 0, left for operator 36.

Legend: A = an executable guard exists and is plausible, needs registration work; B = the candidate guard FAILS on current main under env -i fake HOME (cause UNCONFIRMED); C = no guard identified in the record. Guards were run once with timeout 240, env -i, fake HOME, nice 15; a timeout means not finished, not failed. SKIP is never counted as evidence.

| Item | Type/Status | Evidence found | Class | Proposed action |
| --- | --- | --- | --- | --- |
| CON-008 | Task/Completed | documented limit; no guard | C: evidence-only candidate (known-limit-recorded) | operator: evidence-only closure via engine |
| CON-009 | Task/Completed | reviewer-mutant task; no guard named | C | operator |
| CON-046 | Bug/Fixed | cm_submodule_pin_not_downgraded(+_mutation_test); mutation test timed out 240s (slow, not failed) | A: guard exists, unregistered; needs live RED guard + prefix_ref | register via record_custody_pairs.sh (new declaration + guard wrapper) |
| CON-096 | Bug/Fixed | multitrack tests/test_multitrack_sessions_pid_status.sh -> rc 77 SKIP topology_unsupported | A?: SKIPs on this host | operator: register on a host with the topology, or leave |
| CON-158 | Bug/RFT | validation/test_meta_test_verification_r1_regression.sh exists (not run) | A: guard exists | register after RED on pre-fix blob |
| CON-171 | Bug/Fixed | codegraph/tests/test_patch_machinery_mutations.sh exists (not run) | A | register |
| CON-176 | Task/Completed | reviewer-mutant task; no guard named | C | operator |
| CON-252 | Bug/Fixed | no guard named (diagram images missing) | C | operator: needs a file-presence guard or evidence-only is NOT allowed for Bug |
| CON-271 | Task/Completed | commit-trailer fix; prose/ledger | C: evidence-only candidate | operator |
| CON-313 | Bug/Fixed | no test path named in the record | C: no guard identified | operator: find guard or demote to Reopened |
| CON-373 | Bug/Fixed | no test path named (destructive-path guard suite exists but record does not name it) | C | operator: name guard (likely scripts/hooks/test_guard_bypasses.py) then register |
| CON-399 | Task/Completed | documented limit in script header | C: evidence-only candidate (known-limit-recorded) | operator |
| CON-402 | Bug/RFT | tests/test_git_env_class.sh and tests/test_full_suite_manifest_gate_git_env.sh; test_git_env_class timed out 240s | A | register (slow guard) |
| CON-423 | Bug/Fixed | tests/security/test_history_secret_scan_deadlock.sh: 14/19 FAIL under env -i fake HOME | B: guard FAILS on current main (env cause UNCONFIRMED) | operator: investigate; if real, Reopened |
| CON-436 | Bug/Fixed | tests/security/test_history_secret_scan_ref_collision.sh: 2/9 FAIL under env -i fake HOME | B: as CON-423 | operator: investigate; if real, Reopened |
| CON-443 | Task/Completed | PR landing drift seam; tests/release/test_pr_landing_check.sh exists | A? | operator |
| CON-446 | Bug/RFT | tests/release/test_con446_516_517.sh PASS 128/0; repro UNREPRODUCED | A: guard passes; no RED-on-pre-fix, UNREPRODUCED | register as PROVISIONAL only after RED; do not call verified |
| CON-450 | Bug/Fixed | scripts/fastcycle/tests/test_fc_safepath_v4r12.sh, tests/test_git_env_census_differential.sh | A | register |
| CON-453 | Bug/Fixed | tests/security/test_history_read_time_hiding.sh SKIP (needs real gitleaks) - not evidence | A?: only SKIP here | operator: provide pinned gitleaks host or leave |
| CON-496 | Task/Completed | declaration of PR delivery (config/data) | C: evidence-only candidate (config-data) | operator |
| CON-516 | Bug/RFT | same as CON-446 | same | same |
| CON-517 | Bug/RFT | same as CON-446 | same | same |
| CON-539 | Bug/Fixed | tests/security/test_security_scripts_mutations.sh exists (not run) | A | register |
| CON-585 | Bug/RFT | tests/security/test_gitleaks_run_scan_replace.sh SKIP (needs real gitleaks); repro UNREPRODUCED | A?: only SKIP; UNREPRODUCED caps at PROVISIONAL (11.4.292) | operator |
| CON-586 | Bug/RFT | as CON-585 | as CON-585 | operator |
| CON-589 | Bug/RFT | as CON-585 | as CON-585 | operator |
| CON-590 | Bug/Fixed | tests/workable_items/test_secret_canon.py PASS 50/0 | A: clear candidate | register (needs prefix_ref of fix commit) |
| CON-591 | Bug/Fixed | same as CON-590 | A | register |
| CON-624 | Task/Completed | PR bookkeeping; anchor gates PASS | C: evidence-only candidate (ledger-bookkeeping) | operator |
| CON-638 | Feature/Implemented | no guard named | C | operator |
| CON-647 | Task/Completed | scripts/gates/cm_production_readiness_tracker_present.sh exists | A? | operator |
| CON-652 | Bug/Fixed | no guard named (full-suite tree_ident) | C | operator |
| CON-653 | Bug/RFT | tests/test_git_env_class.sh (timed out 240s here) | A | register; item also says census not PASS on main - confirm |
| CON-673 | Bug/Fixed | scripts/gates/cm_gate_env_reads_allowlisted.sh PASS (359 gates) | A: clear candidate | register |
| CON-674 | Bug/Fixed | same as CON-373 | C | as CON-373 |
| CON-675 | Bug/Fixed | same as CON-373 | C | as CON-373 |
