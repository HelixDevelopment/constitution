# Release log — helixconstitution-v69

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T16:22:02Z |
| Status | active |

## Table of contents

- [Changes by type](#changes-by-type)
  - [Features (91)](#features-91)
  - [Fixes (174)](#fixes-174)
  - [Documentation (16)](#documentation-16)
  - [Tests (11)](#tests-11)
  - [Chores and maintenance (21)](#chores-and-maintenance-21)
  - [Style (1)](#style-1)
  - [Other changes (68)](#other-changes-68)
- [Full commit list (382 commits, newest first)](#full-commit-list-382-commits-newest-first)
- [Verification](#verification)

> Generated from git history by `scripts/release/release_changelog.py` — never typed by hand.

| Field | Value |
| --- | --- |
| Version | `helixconstitution-v69` |
| Commit | `4d0172cbf95d8f42a440151cc9ffeb84209d70af` |
| Date | 2026-10-05T16:22:14+05:00 |
| Previous release | `helixconstitution-v68` |
| Commits in range | 382 |
| Footprint | 2196 files changed, 400452 insertions(+), 33332 deletions(-) |

## Changes by type

### Features (91)

- **governance**: add §11.4.276 review-round budget (5-7 max, root-cause-driven) (`b0cff4775f`)
- **§11.4.209/§11.4.211**: add genuine-unavailability Sonnet review fallback; fix carrier-strip #28/#29 false-positive test fixtures (`52da4194b6`)
- **governance**: §11.4.230 extended with clause (D) INCREMENTAL DELIVERY GRANULARITY + DECLARED QA-BUILD CADENCE (`5fd59fa374`)
- **review_record**: add optional finding_layer field per §11.4.235(D) (`f41a83f7f9`)
- **governance**: §11.4.235 extended with clause (D) FINDING-LAYER CLASSIFIER (`e44f22fc54`)
- **fastcycle/T081**: wire render_keys.py into sync_all_markdown_exports.sh's freshness gate (US2) (`b209fd9700`)
- **fastcycle/review**: git-history "patch-tower" (S11.4.250) detector -- new standalone, zero-overlap tooling (`f662b4d9b2`)
- **fastcycle**: T179 CT-5 -- triple subcommand (ATM-1109) (`d21134beb6`)
- **fastcycle**: T159 landing/rule-diff + T179 research/plan -- GO after 6+4 review rounds each (`5c4698caa7`)
- **fastcycle**: T160 gate_determinism_sweep.py -- GREEN against T155's RED test (`0e31391084`)
- **speckit-004**: US8 T166-T172,T174,T176 GREEN -- consumer enumerate/audit/migrate (`27f43a7342`)
- **fastcycle**: SpecKit-004 US2 T070-T074,T076-T078,T080 -- 8 fast-lane gate tools, all TDD GREEN with real mutation-flip proof (`a925a8dabf`)
- **speckit-004**: T141-T151 -- host resource attribution/cleanup/limits/floor (US6) (`2615c07efd`)
- **speckit-004**: T154+T158 -- recursive clean+push verifier + RED/GREEN suite (`b92b725c7f`)
- **speckit-004**: T138 -- SC-006 exercise: sc006_exercise.sh + sc006_agent_worker.sh, run twice live GREEN (`e4dbfbb1af`)
- **speckit-004**: T132 -- heartbeat.sh (emit+classify), T124 flipped GREEN (`3926509592`)
- **speckit-004**: T134 -- handoff.py resume/resume-check implemented, T126's RED test flipped GREEN (3x deterministic) (`64daa96f99`)
- **speckit-004**: T136 -- limit_class.py place implemented, T128's RED test flipped GREEN (3x deterministic) (`53fa37cd0e`)
- **speckit-004**: T137 -- custody_sweep.py implemented, T129's RED test flipped GREEN (3x deterministic) (`d9e696442a`)
- **speckit-004**: T133 -- handoff.py write/validate implemented, T125's RED test flipped GREEN (3x deterministic) (`f2a11dec9f`)
- **speckit-004**: T135 -- limit_class.py implemented, T127's RED test flipped GREEN (3x deterministic) (`9980822851`)
- **speckit-004**: T125 -- RED test test_handoff_red.sh + fixtures/handoff/ (`13b1bd5034`)
- **speckit-004**: T124 -- heartbeat-liveness RED test built + run, real TaskStop kill attempt genuinely failed (captured), closest real-evidence-backed approximation used (`b002a7ef7c`)
- **fastcycle**: T126 -- resume-revalidate RED test + fixtures (5 Safe-to-Resume classes + CT-5) (`3bbb45a395`)
- **fastcycle**: T129 -- custody_sweep RED test + fixtures, task-text stale-state correction (`337f1afc57`)
- **fastcycle**: T122 -- completion_probe.sh, real dispatch, R-04 confirmed (`c6a2cf98c1`)
- **speckit-004**: T113 -- core_ondemand_manifest.json (empty on_demand_files) (`2433a6cbe9`)
- **speckit-004**: T113 -- constitution-layer core-vs-on-demand restructure (`ef20dae707`)
- **fastcycle**: T115 -- dispatch_prefix.py implemented, T106 RED->GREEN (`10d3821778`)
- **fastcycle**: T118 -- tier_route.py implemented, T109 RED->GREEN (`ddef94b60b`)
- **speckit-004**: T112 -- implement governance_subset.py, T104 RED->GREEN (`6384751c90`)
- **speckit-004**: T117 -- implement evidence_ref.py (DEC-29 reference create/consume/reverify) (`3d8ffd6c11`)
- **fastcycle**: T111 -- author T110's missing "tolerance read after the runs" mutation (`be9efde5bd`)
- **fastcycle**: T106 RED test + fixtures for dispatch_prefix.py (US4) (`430ebe920c`)
- **speckit-004**: T107 -- RED test for T116's tool/skill deferral manifest (US4) (`545aad42c3`)
- **speckit-004**: T104 -- RED test + fixtures for governance_subset.py (US4) (`5ada5ab433`)
- **speckit-004**: T097 done -- wire sibling_search_check.sh into closure_seam.go (CR-004) (`99ed59f28e`)
- **speckit-004**: T098 done -- intake_match.go: SOL-07 intake-dedup matcher (§11.4.214), wired into report_item.sh (`2aca741dc9`)
- **speckit-004**: T095 done -- closure_seam.go: CR-001/CR-002 evidence- class-at-closure floor + E4 (CR-005 slice) guard-freshness, until T087 GREEN (`f7d980b53c`)
- **speckit-004**: T089 RED test -- Go test for recurrence-linking (SOL-07/§11.4.214) (`e78e506714`)
- **speckit-004**: T092 RED test -- test_2nd_display_triage_red.sh (US3, T-D07) (`0838c997a8`)
- **speckit-004**: T087 done -- RED Go test for closure evidence-class refusal (CR-001/CR-002/CR-005 gap) (`dd87dfc31e`)
- **speckit-004**: T094 -- add --determinism-check to escape_classify.py (`528c76cbe7`)
- **fastcycle**: T099 done -- implement churn_rank.py, T090 RED-\>GREEN (`17989fe5cc`)
- **speckit-004**: T096 done -- sibling_search_check.sh until T088 shell-half GREEN (`84a8177b38`)
- **speckit-004**: T100 done -- implement closure/reopen_rate.py until T091 GREEN (`ea6c98d224`)
- **speckit-004**: T094 done -- escape_classify.py implementation, RED->GREEN (`d1418f09ae`)
- **fastcycle**: T045 -- collect_baseline.py orchestrator + live gate-cmd bug fix (`30beb9a802`)
- **speckit-004**: T088 RED tests -- sibling-search artefact + closure-seam refusal per CR-004 (`133ef34ba8`)
- **speckit-004**: T086 RED test -- escape_classify.py per contract closure-refusal (`5db442daad`)
- **speckit-004**: T090 RED test -- churn_rank.py per-component age/churn ranking (`92e51d99e0`)
- **workable-items**: T044 -- fix pandoc/YAML export + permanent status-desync guard (`cfb07cb1c7`)
- **fastcycle**: T064 -- catchset_compare.py + gate_audit.py transfer-proof (`bc0e21fa0d`)
- **fastcycle**: T069 -- affected_set.py sound affected-gate selection (`02ee959dbb`)
- **fastcycle**: T068 -- verdict_cache.py content-addressed cache (`9ff79bac0a`)
- **fastcycle**: T066 -- io_trace.sh observed-I/O capture + gate->inputs map (`54510c9505`)
- **fastcycle**: T062 -- render_keys RED test completing the T-C01..T-C12 batch (`56736d7e4e`)
- **fastcycle**: T040 -- build_deploy_qa_events.py validate+join core (`acb21df3da`)
- **workable-items**: T035 -- item_history.occurred_at + occurred_at_source (`1266cd22df`)
- **fastcycle**: T060 -- backstop RED test with DEC-17 drift + freshness-queue reference implementations (`44c7d99308`)
- **fastcycle**: T058 gate_audit + T059 flake_ledger RED tests, T057 isolation hardening (`8c64599f43`)
- **fastcycle**: T052 -- io_trace RED test with strace-mechanism self-validation (`84e2ed69c1`)
- **fastcycle**: T031 tracker-writer timing instrumentation (db.go) (`5cada1d714`)
- **fastcycle**: T038 transcript_ingest.py + T020 RED test complete (credential-safe, GO) (`2ed3489fb9`)
- **fastcycle**: T036 dispatch_stamp.sh landed + GO after 2-round review (`ba51e21bd0`)
- **fastcycle**: land SpecKit-004 Foundational batch (T014 GO after 3 rounds) (`b72361bfe3`)
- **multitrack**: survive cron/session-scope teardown for backgrounded daemons (ATM-1041) (`a7d6a7adde`)
- **constitution-yaml**: T027 live reorganization output — 283 anchors, 12 groups + generated YAML index (`2d8661414d`)
- **constitution-yaml**: US4 link-checker (T021+T022) + FR-010 docstring (T028) — a genuine over-broad-regex defect found and fixed (`490618575f`)
- **constitution-yaml**: US4 wiring-gap checker — T018+T019 with a genuine performance-architecture redesign (`7e86b55452`)
- **constitution-yaml**: US2 queryable metadata fields — classification/gate/refs (T016-T017) (`c1ffb227a6`)
- **constitution-yaml**: US3 check subcommand — determinism + fail-loud + drift detection (T013-T015) (`1807ca7195`)
- **constitution-yaml**: US1 generate subcommand — locate-a-rule (T011b+T012) (`b9451e2d72`)
- **anchors**: constitution_generate.py generate subcommand (T010+T011) — byte-identical regrouping proven across the full 283-anchor corpus, not just the plan's 10-sample (`5d15d881f8`)
- **anchors**: wire the __main__ runner to invoke all 20 test functions, including the 4 assign_group-family tests T006/T007 left defined but never invoked (closes T009 — the Phase 2 foundational-phase completeness gap) (`bef8f96f05`)
- **anchors**: assign_group — complete 12-group taxonomy classifying all real anchor ids with zero unclassified (T006/T007, taxonomy from foundational-phase research pass + any widening needed for the 4th-regression-fix's 26 newly-recognized ids) (`79e467b88d`)
- **anchors**: extract_anchors — three-opener-form parser (T004-T005, TDD RED→GREEN) (`c2afcd8856`)
- **constitution-yaml**: Phase 1 setup — tool+test skeleton, PyYAML preflight, test harness (T001-T003) (`a5727671c5`)
- **codegraph**: fix watcher cold-start race + scope false-positive allowlist (`6d4c2fde67`)
- **skill-activation**: land the host-CLI wrapper + its auto-install seam (§11.4.272 clause G) (`10aa984c22`)
- **11.4.184**: extend with HawkScan + OWASP ZAP + gitleaks + Trivy tooling (`4698c6f317`)
- **mechanical**: extract the hand-run mechanical loops into tested tools (§11.4.274) (`1f672725c8`)
- **constitution**: §11.4.274 — mechanical work belongs in a script, not an agent's context (`2db64ee819`)
- **constitution**: §11.4.273 — control-needle a census before believing it (`0bfe885d2d`)
- **skills**: §11.4.272 — dynamic on-demand skill activation, prune by default (`b1b4de92d3`)
- **gates**: git-aware ledger + canonical-root-clarity gate + §1.1 pairings (`c5c0b52706`)
- **gates**: US2 anti-slop gate set + mutation engine + escape ratchet (`a5734a30a4`)
- **gates**: FR-010/011/012/018/019/022 — hooks-installed, rule-to-seam binding, first-refusal (`9f91284dc8`)
- **gates**: four chain/anchor integrity gates + shared control-needle helper (`86d500bfa4`)
- **gates**: CM-HEALTHCHECK-COVERS-SERVED-PORTS — a health check must cover every port its service serves (`f6cf86ed4b`)
- **gates**: upstream killpg + mock-pid detection rules so consumers delegate instead of forking (§11.4.177/§11.4.74) (`1e30673d4b`)

### Fixes (174)

- **governance**: close §11.4.157 lockstep gap — §11.4.272-274 missing from all 4 mirrors (`190123339e`)
- **release_prefix**: S8/S9 round-7 fix -- I-1 FULL remediation: table-driven near-miss basename sweep closes mC (PREFIX) + mD (CASE-FOLD) gaps, replaces D10+D11, fixes M1 temp-file leak + M2 dead generator code + M3 comment-enumeration drift (`e971a01a83`)
- **governance**: §11.4.230(D) round-3 precision fix -- coalescing failed/refused-build handling + per-branch multi-coexistence clause + ledger row 107/108 parity (`00697b564b`)
- **release_prefix**: S8/S9 round-6 fix -- I-1 residual (D11 line-preserving basename-insert mutation coverage) + M-1 residual (defaulted count in diagnostic message) + M-4a residual (F3 ingest-failure also leaves ATM_STILL_WORKS unset) (`2da2ed437e`)
- **governance**: §11.4.230(D) round-2 fix-forward on Opus-xhigh review NO-GO (2 Important, 6 Minor) (`567581b0a3`)
- **release_prefix**: S8/S9 round-5 fix -- I-1 (D10 basename-substring mutation coverage) + M-1 (grep -c doubled-output footgun) + M-4 (4 comment-accuracy corrections) (`b1959812f2`)
- **release_prefix**: S8/S9 round-4 -- I-A (4 reviewer mutations) + M-a..M-d closed (`0c1c588f82`)
- **cycle_report**: S12 round-6 GO -- REVIEW_SPAN_INVERTED/REVIEW_ELAPSED_NEGATIVE data-quality flags, proof-of-correctness gaps closed (`be0638491e`)
- **release_prefix**: S8/S9 round-3 -- B1/I1/I2/I3/M1 fixed, source build-eligible per S11.4.235(D) (`3e9389a41c`)
- **independence_tier**: T048 round-37 review B3 -- absolute-path stat/id (`e1c6c3a182`)
- **cycle_report**: S12 F5/F6/F13 follow-ups, round 3 GO -- summed_review_duration_ms, --review-records-dir refusal, inverted-span exclusion (`03c73c6cc3`)
- **execution_record**: T048 round-36 review R36-I1 -- absolute-path grep in exec_record_lookup() (`49006bffa6`)
- **cycle_report**: ATM-1055 status-desync false positive + composition defects (T048 S12) (`72f5d61fa0`)
- **transcript_ingest**: decouple hardcoded ATM- item-tag prefix (T048 S9) (`97fd7779e9`)
- **release_prefix**: CWD-independent + standalone/embedded dual-layout project-root resolution (T048 S8) (`54010ed475`)
- **fastcycle/T177-r30**: close independent-review Important -- a present-but-CORRUPT (not merely missing) base-commit object in an attacker-writable destination made rev-list --objects --missing=print fail outright, and Round 29's own exit-status capture around that call was correctly built but WRONGLY claimed to close no reachable gap (`4bd12c678f`)
- **fastcycle/T177-r29**: close R28 NO-GO -- fc_is_partial_clone() missed every promisor boolean spelling but 'true' plus partialclonefilter-only configs (Important-A), and the destination-side cat-file -e probe fired before the detector ever ran (Important-B) (`eb790cec2e`)
- **fastcycle/CA-026-round2**: close independent-review BLOCKING-1 -- git-dir isolation alone does not stop argv option injection via a dash-leading repo-local URL, re-enabling local RCE (ATM-1112) (`07beadef61`)
- **fastcycle/CA-026**: isolate remote-contact git-dir in verify_remote/_remote_head_tip -- untrusted repo-local core.sshCommand/credential.helper/remote.uploadpack fired arbitrary attacker code (`38f8c3f8c9`)
- **fastcycle/T177-r28**: close R27 NO-GO -- a thin-pack destination without a partial-clone check could lazy-fetch an attacker promisor remote (Important-1), the sync hop's own bound was untested (Important-2), the disk-safety framing overstated what was actually fixed (Important-3); DISCLOSES a separate, OUT-OF-SCOPE finding in repo_verify.py's own remote-reachability check (`9d5068a9eb`)
- **fastcycle/T177-r27**: close R26 NO-GO -- unbounded object transfer could write ~71GiB per migration (I-1), `=` in a .gitmodules section name silently bypassed the R25-I1 submodule-pin fix (I-2), stderr suppression hid real diagnostics (M-a), partial-clone lazy-fetch hardening added (`660d2f3a02`)
- **fastcycle/T177-r26**: close R25 NO-GO -- push-into-untrusted-repo spawned receive-side hooks (B1), submodule config pins keyed by path not section name (I1), vacuous C4j + unanchored regex from the push-shape refactor (I2/M1), undisclosed protocol-allowlist scope narrowing (M2), header still describing the superseded push mechanism (M4) (`fae49d84fb`)
- **fastcycle/T177-r25**: close R24 NO-GO -- protocol.allow=never was blocking ssh/https (B1), insteadOf still redirected hop-2/sync-fetch (B2), submodule.<name>.url bypassed the trusted URL on first-init (I1), stale wording (M2), repo_verify.py divergence documented (M1) (`afe8fe56c1`)
- **fastcycle/T177-r24**: close R23 NO-GO -- full-scope filter neutralisation (git-lfs gateway), transport-executable closures, header correction, I23-1 dead-code removal, 2 minor wording fixes (`dc972ea3db`)
- **fastcycle/T085-r6**: close R5-B1 BLOCKING D-Bus/systemd-run + USB-umount escapes, R5-I1 immediate-detach race, R5-I2 sibling-search field-presence bluff (`7b573e2922`)
- **fastcycle/T177-r23**: close R22 NO-GO -- process-wide, full-effective-config filter-driver neutralisation; withdraw the Round 22 "CLOSED" overclaim (`07db39b5dd`)
- **fastcycle/review**: tower_detector Round 3 independent review -- verdict GO; close the 1 new MINOR + 2 cosmetic notes; 102 -> 103 assertions (`36d2a9a3b9`)
- **fastcycle/review**: tower_detector Round 2 independent review -- verdict GO; remediate 5 new MINOR findings (unpinned MINOR-5/NEW-5 fixes, stale docs, selective T177 row, inaccurate ordering-rationale claim); 88 -> 102 assertions (`1dc5872df6`)
- **fastcycle/review**: tower_detector Round 1 independent review remediation -- 2 IMPORTANT (symbol-attribution false-positives, untested headline output), 5 MINOR; 56 -> 88 assertions, all 5 reviewer mutations now caught (`071f325c6f`)
- **fastcycle/T177-r22**: close R21-I1 filter-driver RCE + J19/J28 disposition-record misattribution (`90732778df`)
- **hooks/test_credential_scan_lib**: remediate 2 minor review notes, comment-only (`204aa7d498`)
- **fastcycle/review**: tower_detector test suite -- shellcheck SC2016 hygiene (info-level), zero behavior change (`b48b2c28de`)
- **hooks/test_credential_scan_lib**: shellcheck cleanup, zero behavior change (`1edb7c5ed6`)
- **hooks/test_credential_scan_lib**: restructure GOLDEN-BAD fixtures so this test's own source bytes never trip precheck_pack_run.py's check_secret_scan() (`1dea38dec8`)
- **fastcycle/T085-r5**: shellcheck hygiene -- SC2181+SC2329, zero behavior change (`68ddb807ae`)
- **fastcycle/T085-r5**: 4 shared architectural primitives closing Round 4 NO-GO (R4-B1 BLOCKING, R4-I1/R4-I2 IMPORTANT, 6 Minor) (`10b7a06c4a`)
- **fastcycle/T048-r22**: shellcheck SC2016 hygiene on test_fc_timer_golden_output_r22_regression.sh -- zero behavior change (`0a1ec70c43`)
- **fastcycle/T177-r21-precheck**: shellcheck cleanup on migrate.sh + its test, zero behavior change (`ceeb3c7fc9`)
- **fastcycle/T048-r22**: dedicated R22-I1 SKIP-rule regression suite + M2 comment-honesty fix + M3 dead-registry removal (`7f033475f0`)
- **hooks**: credential_scan_lib.sh false-positive on a shell variable reference adjacent to a git identity email (carrier-strip #27) (`cc25c1707d`)
- **fastcycle**: T177 Round 21 -- rebuild migrate.sh's publish step in an isolated tool-owned bare repo, closing R20-B1 + Gap 1 + a self-found submodule analogue (`16a8d7176c`)
- **fastcycle/T085-r3**: review_record.py gate closes BOTH halves of the original I-R2-8 finding -- deterministic evidence resolution + precheck_used (R3-I4 IMPORTANT) (`473efd033f`)
- **fastcycle/T085-r3**: test_render_keys_red.sh never discards concurrent uncommitted edits during cleanup (R3-I3 IMPORTANT) (`3a616931e1`)
- **fastcycle/T085-r3**: catchset_compare.py seed_conflict now genuinely flips the superset verdict (R3-I2 IMPORTANT) (`b50e685c60`)
- **fastcycle/T085-r3**: io_trace_build_map.py device-reaching-binary sandbox (PRIMARY defense) + classifier widening + normal-return killpg (R3-B1 BLOCKING, R3-I1) (`a4e35eb5ec`)
- **fastcycle/T085-r3**: batch_bisect.py run_gate_on_tree normal-return killpg + wip-caps shared backup + m1/m5 path containment (R3-I1, R3-B3 sibling, m1, m5) (`89dcdbbd16`)
- **fastcycle/T085-r3**: backstop_compare.py apply_force_full() no longer destroys its own backup (R3-B3 BLOCKING) (`c6f1651214`)
- **fastcycle/T085-r3**: add shared safe_killpg() + atomic_backup_and_replace() primitives (R3-B3, R3-I1 foundation) (`00b236151b`)
- **fastcycle/T048-r21**: trim r7/r10/r14 regression suites to their still-relevant coverage (S11.4.124) (`ff3148acb7`)
- **fastcycle/T048-r21**: replace the S11.4.250 heuristic-tower FR-002 cascade with the round-20 reviewer's strict 3-rule comparison (`b348b4056b`)
- **fastcycle/T048-r21**: empty known_flaky_gates.tsv -- both registered gates genuinely fixed (`1f693d78ef`)
- **fastcycle/review**: RB-002 precheck sibling-search/blast-radius honest verdict (`9313143950`)
- **fastcycle/review**: RB-002 precheck-pack scoping fix + one-shot build wrapper (`03f911e056`)
- **fastcycle/T048**: round 19 -- remediate independent round-18 review (0 Blocking, 2 Important, 4 Minor) (`c48356b4b3`)
- **fastcycle/consumers**: T177 Round 19 -- data-integrity hardening: verify every git object this tool reads for a security decision genuinely hashes to the id it claims (R18-B1) + 4 minors (`7322d08b89`)
- **fastcycle/T048**: round 17 follow-up -- A2/A2mirror/A2b/A2mix fixtures were stale, not pre-existing (round 17's own diagnosis was wrong) (`e6d86aaa4f`)
- **fastcycle/T048**: round 17 -- remediate independent round-16 review (0 Blocking, 2 Important, 3 Minor) (`a16778f07c`)
- **fastcycle/T048**: round 15 -- remediate independent round-14 review (0 Blocking, 2 Important, 5 Minor, 2 nits) (`ff833bbb09`)
- **fastcycle/consumers**: T177 Round 17 -- remediate independent round-16 review (1 Blocking, 1 Important, 3 Minor) (`2645dc8fa9`)
- **fastcycle/consumers**: T177 Round 15 -- remediate independent round-14 review (1 Blocking, 1 Important, 1 Minor) (`432f417d6a`)
- **fastcycle/T048**: round 13 -- remediate independent round-12 review (0 Blocking, 1 Important, 3 Minor) (`df091b68dc`)
- **fastcycle/consumers**: T177 Round 13 -- remediate independent round-12 review (1 Blocking, 1 Important, 1 Minor) (`09d7aae6c9`)
- **fastcycle/T048**: round 11 -- remediate independent round-10 review (1 Blocking, 2 Important, 5 Minor) (`e2c92dd401`)
- **fastcycle/consumers**: T177 Round 11 -- remediate independent round-10 review (1 Blocking, 2 Important, 3 Minor) (`0891f78a35`)
- **fastcycle/T048**: round 9 -- remediate independent round-8 review (1 Blocking, 3 Important, 3 Minor) (`6b384e4942`)
- **fastcycle/consumers**: T177 Round 9 -- remediate independent round-8 review (0 Blocking, 3 Important, 6 Minor) (`7546a3721a`)
- **fastcycle/consumers**: T177 Round 7 -- remediate independent round-6 review (1 Blocking, 6 Important, 5 Minor) (`aaf314bb40`)
- **fastcycle/T048**: round 7 -- root-cause R6-B1 (shared TMPDIR collision), fix R6-I1/I2/I3 + R6-M1..M4 (`c512992545`)
- **fastcycle/consumers**: T177 Round 5 -- remediate independent Opus round-4 review (1 Blocking, 6 Important, 5 Minor) (`4e9b39f398`)
- **speckit-004**: T140 round 21 -- top-level pseudo-ref FIFO fail-closed + deterministic CLI zombie test (`ceb0ff6c8f`)
- **speckit-004**: T140 round 19 -- fail-closed admin-dir symlink/FIFO walk + zombie-exclusion for bounded drain + B3 test confound (`bd3fd377fd`)
- **fastcycle/consumers**: T177 Round 3 -- remediate independent Opus round-2 review (4 Blocking, 6 Important, 4 Minor) (`05b623996b`)
- **speckit-004**: T140 round 17 -- reflog old-oid test coverage + bounded post-kill drain + fail-closed admin-dir walk (`99d772d51f`)
- **speckit-004**: T048 round 6 -- golden test requires a same-run triplet (R5-I1/I2/I3 + m1-m9) (`eaa464fb91`)
- **fastcycle/migrate**: T177 Round 2 R2-B2/I1/I3/I4/I5/I6 remediation -- transient-file scratch isolation, data_change honesty, required MIGRATED fields, verification-required guard-viability (`292f2ec9b1`)
- **speckit-004**: T140 round 15 -- custody_sweep refuses git state destroyed OUTSIDE the files (`a588d9434b`)
- **speckit-004**: T140 round 13 -- custody_sweep positive restorability oracle (B-1) + I-1/I-2/M-1/M-2/M-3 (`cf0f330cac`)
- **speckit-004**: T140 round 11 -- custody_sweep data-safety (B1/B2) + I1-I6, I7 tracked gap (`10ea16ae58`)
- **speckit-004**: T158 round-6 review NO-GO -- conductor-adjudicated fix (I6-1/I6-2) (`cc19302e58`)
- **speckit-004**: T158 round-5 (FINAL scheduled round) remediation -- I5-1/I5-2/I5-3 + inherited-env write defect (`e14efd0f5b`)
- **speckit-004**: T158 round-4 remediation -- structural fail-closed redact_url + I4-3 index-write pin (`111aef7864`)
- **speckit-004**: T158 round-3 lint fix -- SC2034 + a self-introduced test bug (`d2f088fdc2`)
- **speckit-004**: T158 Round 3 NO-GO remediation -- I-N1/I-N2/I-N3 fixed+test-proven (`1270caa27e`)
- **speckit-004**: T158 Round 2 NO-GO remediation -- B1/I1/I2/I3 fixed+test-proven, redact_url query-string leak closed (`adfd2c8e3c`)
- **speckit-004**: T158 Round 1 NO-GO remediation -- 9/9 BLOCKING+IMPORTANT fixed+test-proven, 3/3 unvalidated mutations closed, redact_url credential leak fixed (`e76d693402`)
- **speckit-004**: T085 Round 2 remediation -- 5 Blocking + 9 Important + 1 Minor, all mutation-proven (`501d397c2d`)
- **speckit-004**: T140 Round 10 NO-GO -- root-cause fix: shared fc_entry.py CLI-entry primitive (emit_result/diag split, FcArgumentParser, run_cli_main+os._exit) + lstat-based tree hasher, closing B1/I1/I2 for good (`7146ddabfe`)
- **speckit-004**: T048 Round 4 NO-GO -- R4-I1/I2/I3/I4 regression coverage + minors (`c715cfba1f`)
- **fastcycle/migrate**: T177 Round 1 B2+B3+I1+I2+I3+I4+I5+I6 -- hook runs against the consumer not the caller, CA-026 genuinely implemented, honest data_change, all remotes attempted, no-force-push bypass closed, already-at-target converges, consumer gates discovered, review bound to this migration (`cac956f32d`)
- **fastcycle/audit**: T177 Round 1 B4+I7+I8+I9 -- coverage dedup by id, honest ESTIMATE labelling, non-tautological CA-010, all local checkouts audited (`46ccde2603`)
- **fastcycle/enumerate**: T177 Round 1 B1 -- gh/glab auth-or-rate-limit failures no longer read as confirmed-zero-hits (`c16935cd5a`)
- **speckit-004**: T140 Round 9/9b NO-GO -- close the whole class: pre-invalidate stale --out, guard every print, fix -OO doc crash, resolve symlink escapes (`448375ebd5`)
- **speckit-004**: T085 Round 1 m1 -- affected_set.py WORKTREE mode now sees untracked files and rename-hidden paths (`78c7a34187`)
- **speckit-004**: T085 Round 1 m2 -- flake_ledger.py read-modify-write races fixed with flock (`0010551c40`)
- **speckit-004**: T085 Round 1 I7/I8 -- backstop UNVERIFIED state + change_id check, destructive-test fixes (`b1ca7d7ef8`)
- **fastcycle**: T048 R3-I6 -- wire real golden-output with/without-timers comparison (`07d8c59cb5`)
- **speckit-004**: T085 Round 1 B1/B2/I1-I4 -- catchset_compare per-defect proof, io_trace_build_map.py, verdict/mutation cache integrity, shard read-set union (`76cd79ac88`)
- **fastcycle**: T048 round-3 R3-I4/R3-I5/R3-M1/R3-M2 remediation (`b34cc429d6`)
- **fastcycle/migrate**: worktree-blind backup + .gitmodules section-name assumption (T175 follow-up) (`bb88781ae1`)
- **speckit-004**: T140 Round 8 NO-GO -- except Exception dispatch boundary + scratch-repo GIT_DIR isolation (`414d9764d0`)
- **speckit-004**: T140 Round 7 NO-GO -- one top-level fc_common.SAFE_EXCEPTIONS dispatch boundary per tool + all R7-I1..I6 + M1-M3 fixed (`09470a5111`)
- **speckit-004**: T153 Round 2 NO-GO B1+B4 -- host_report.py symlink-tree-backup guard + permission-denied-vs-absent probe (`898051ce13`)
- **speckit-004**: T048 round-2 NO-GO remediation -- N1 driver-path assertion, F9 root-cause+reference fix, N2/N3/F13/F7/F4 already-landed verified, F14/F15/F17/N6 in parent repo (`cbad517ef2`)
- **fastcycle**: T153 Round-1 NO-GO B3+B4 -- limits-probe isolation + absent-root evidence (`449de8f130`)
- **fastcycle**: T140 Round 6 NO-GO R6-I1/R6-I2/R6-I3/N1/N2 -- fail-closed OSError/OverflowError/write-guard + parse-time non-finite rejection + typed-id dedup fix + 3 new regression-test files (`bfacf30de2`)
- **fastcycle**: T153 Round-1 NO-GO B1+B2 -- guarded delete + needle-scratch safety (`68b44471ad`)
- **speckit-004**: T140 Round 5 NO-GO R5-I1/R5-I2/R5-I3/R5-N1 -- handoff.py up-front shape-validation primitive + limit_class.py cmd_place shape check (`80ef88cb47`)
- **speckit-004**: T140 Round 4 NO-GO finding R4-I1 -- handoff.py resume-check wrong-type-field fail-closed fixes (`862be3782a`)
- **speckit-004**: T140 Round 3 NO-GO finding R3-I1 -- handoff.py resume-check malformed-entry + id-collision fail-closed fixes (`8ea5b2ff3f`)
- **speckit-004**: T126 fixtures -- add ground_truth_effects.json sidecars, restore single-issue isolation (`aa6b0a8bdc`)
- **speckit-004**: T140 Round 2 NO-GO findings I2 + I3 -- handoff.py resume-check fail-closed corrections + regression-guard re-pin (`8412c56f25`)
- **speckit-004**: T140 Round 1 NO-GO finding B1 -- sc006 exercise models cap-kill as real crashed, adds blocked + still-running roles (`048bb8b8ab`)
- **speckit-004**: T140 Round 1 NO-GO findings I3 + I4 + I5(handoff.py half) (`cf0242a0b9`)
- **speckit-004**: T140 Round 1 NO-GO finding I5 (limit_class.py half) -- add --determinism-check (`d677f0c47d`)
- **fastcycle**: T121 review -- fail-closed tier routing + widening-only subset selection (`02cc83f883`)
- **speckit-004**: T108 -- correct a false-attribution citation (§11.4.6) (`85b7e85946`)
- **speckit-004**: T103 US3 review remediation -- shipped binary, seam hardening, reopen-rate state (`974f35da34`)
- §11.4.28(B) CM-OWNED-SUBMODULE-DECOUPLING violations in fastcycle SpecKit-004 files (`3371b60fdf`)
- **security**: baseline_replay.sh -- symlink-follow-write guard + submodule protocol hardening (`9db360ba93`)
- **baseline_replay**: T048 F9 -- root-cause exit_code=2 crash + fix (submodule init + resource_tool compile), signal-safety hardening, output-capture hardening (`460e9a4d5b`)
- **speckit-004**: T048 review round-1 remediation -- F7 (4 stale/misdirected RED assertions) + F8 (test-vs-implementation field disagreement) (`5703761123`)
- **gates**: ATM-1102 -- Capsule/MPV feature-control + gate-ledger fixes; T050/T051 fixtures (`8348856ae4`)
- **T043**: round-3 review findings F1 (bluff-gate-shape) + F2 (symbolic ref) + F3a/b/c (`205cd14ace`)
- **T038**: complete PART E redesign — full dynamic column allowlist closes round-3's 7 defeating mutations (`4e4abba595`)
- **T043**: round-2 review findings N1 (BLOCKING-class residual leak) + N2/N4/N5 (`a9a83e727a`)
- **T038**: guard PASS-bluff on encoded credential leaks (F1 BLOCKING) + F2/F3/F5 (`d77886dd12`)
- **T043**: orphan git-worktree leak on every early-return path in baseline_replay.sh (`bd9ff472e9`)
- **fastcycle**: T043 baseline_replay.sh determinism-check design fix (race-recovery) (`c33c1d455c`)
- **anchors**: constitution_generate N-1/N-2/N-5 deferred minors (`488d213cf9`)
- **constitution-yaml**: final whole-branch review fixes — C-1 CRITICAL + I-1..I-6 IMPORTANT (`c7590ead63`)
- **constitution-yaml**: T024 review remediation — wiring-gap checker CRITICAL fix + link-checker IMPORTANT fix + T026 gate script (`77de34a413`)
- **anchors**: T013/T014 review remediation — exit-4 reconciliation, field-naming, genuine no-partial-output test (`78d9a8646d`)
- **anchors**: T010/T011 review finding I-2 — exit codes now match generator-cli.md contract (`7f67a1126e`)
- **anchors**: assign_group — correct §11.4.186 (documentation-and-export, not multi-track-and-parallelism) and §11.4.189 (testing-and-tdd, not multi-track-and-parallelism) — a non-colliding but semantically-wrong classification the round-1 structural test cannot detect by construction; closed with explicit spot-check assertions instead (fix round 2 on T006/T007) (`f48884c84c`)
- **anchors**: assign_group — eliminate the multi-track/git-safety/governance/design-system range collisions for tails 176-191 (real corpus: §11.4.176/§11.4.191 were resolving to the wrong group via list-order accident, not real content) + a structural no-overlap regression test (fix round 1 on T006/T007) (`a423940372`)
- **anchors**: extract_anchors — recognize genuine 2-component anchor ids via the ### form only (real corpus: 13 anchors incl. §9.2/§12.6/§12.10/§11.4/§7.1), while deliberately keeping bold/bullet forms at their existing 3-component minimum to avoid a phantom anchor from the §1.1 mutation-testing-convention citation (Constitution.md:7305, 276 body citations, zero heading-form definition) (fix round 2 on the same-line-bold regression) (`a7c22ee65b`)
- **anchors**: extract_anchors — recognize the (LETTER+) parenthesized id-suffix form (real corpus: §11.4.184(I)) + prevent a bold-only id's self-citation from truncating a real ###-form anchor's body (real corpus: §11.4.214 was losing its own clauses 1-6 to a misattributed §11.4.202 citation) (fix round 1 on the same-line-bold regression) (`6572384989`)
- **mechanical**: recognize the ^- § bullet form in anchor_census.sh's default opener regex (T008) (`959c33a25a`)
- **anchors**: review fix-round 1 — restore minimal-diff scope for the bold-form gate (### §/- § branches unchanged, single shared id pattern), add missing evidence comment for the .LETTER sub-anchor suffix (review findings on c39635f..685edd4, both proven functionally neutral) (`87c424a5d1`)
- **anchors**: extract_anchors — a bullet/bold self-citation to an id already defined via ### stays body text, never opens a phantom duplicate anchor (regression, real corpus: 344->243, matches data-model.md's stated target) (`685edd4d09`)
- **anchors**: extract_anchors — bold-form opener check requires whole-line-bold shape, no longer false-matches inline §-citations in body prose (regression, real-corpus crash at Constitution.md:7949) (`94d8fe72da`)
- **anchors**: extract_anchors — recognize the real §11.4.10.A sub-anchor form (regression, real-corpus crash at Constitution.md:753) (`6c774fb34b`)
- **workable-items**: close BOB-175/240 — location-status override no longer collides with type-status mismatch guard; rebuild binary+fingerprint (`10c325848f`)
- **codegraph**: correct heap ceiling to real §12.6 bound + wire CodeGraph as a genuine MCP tool (operator mandate: no artificial caps, indexed space exposed and used by all agents) (`8d98f1e06f`)
- **gates**: CM-DANGEROUS-COMBINATION-FAIL-CLOSED grows an analyser registry so Go/Rust/Ruby/C report UNANALYSED, never a silent clean PASS (§11.4.252, BOB-191 step 1/2) (`265dcecb2b`)
- **codegraph**: heap-budget ceiling is real §12.6 60%-of-total-RAM, not a hardcoded 64 GiB (operator mandate) (`8a5f47ab2e`)
- **codegraph**: host-adaptive V8 heap budget for bulk index/sync (OOM fix) (`941841d3e7`)
- **gates**: CM-DANGEROUS-COMBINATION-FAIL-CLOSED stops flagging fail-CLOSED refuse-shaped guards (BOB-189) (`eba38e8938`)
- **gates**: CM-DANGEROUS-COMBINATION-FAIL-CLOSED closes 2 more coverage gaps (BOB-199/200) (`6f6fb555f4`)
- **gates**: CM-DANGEROUS-COMBINATION-FAIL-CLOSED closes 3 coverage gaps (BOB-213/214/216) (`27189667e3`)
- **gates**: resolve CM-GATE-LEDGER-RATCHET FAIL — cite the §11.4.209 gate rename, bump baseline 397->403 (`34e42f0e53`)
- **gates**: enable globstar so OD_VISREG_GLOBS's ** patterns recurse as documented (`e7ef51cecb`)
- **hooks**: close six force-push escape routes + one fail-open in the guard (`2bdc4d74e6`)
- **multitrack**: work on EVERY host — default single track rooted at the project root (`1c603a6bda`)
- **helix_code**: hc_status reported UP services as DOWN — wrong port + wrong scheme (`2887b42e93`)
- **gates**: parse each script under its OWN declared interpreter, not sh -n (`cf17788712`)
- **submodules**: remove orphan design-toolkit gitlink that broke recursive clone (`b9096acd98`)
- **gates**: cm_track_branch_label — read the alias field positionally and mutate the alias slot (`902979027a`)
- **BOB-188**: rebuild the shipped workable-items binaries, which had drifted six days behind their own source (`7a5e53ac3d`)
- **workable-items**: diff claimed "in sync" while 107 DB rows went uncompared (`5979128d45`)
- **workable-items**: refuse a terminal status that skips its own migration (`71589d5df6`)
- **workable-items,BOB-155**: `diff` reported "in sync" having opened ZERO Markdown files (`16b67b0a1d`)
- **gates,BOB-146**: §11.4.252 detector was measuring source TEXT for a parse-tree property (`445703b094`)
- **BOB-099**: scrub carrier tokens from emulator + force-push + no-verify + no-gpg-sign gates (`ee4d751641`)
- **workable-items,task-86,BOB-108**: wire reconcileRevisionHeader into sync db-to-md (sibling of the export fix) (`6ffdc9d426`)
- **credential-scan**: ellipsis-terminated placeholder must require a separator (`f2ab179e2c`)
- **workable-items,task-54**: scope unresolvableClosureEvidence to closure events only (`497c0b1f36`)
- **submodules,task-72**: re-point docs_chain to pushed 8ccf505 (was unpushable beade06) (`774ac57c59`)
- **workable-items,export**: stop `export` regressing §11.4.44 Revision counters below committed values (`4a178676a0`)
- **anchors**: record §11.4.140/141 collision RESOLVED 2026-08-15 in GEMINI.md Status summary (`d79755a178`)
- **anchors**: record §11.4.140/141 collision RESOLVED 2026-08-15 in QWEN.md Status summary (`9d9c983b24`)
- **anchors**: record §11.4.140/141 collision RESOLVED 2026-08-15 in AGENTS.md Status summary (`a3655faf92`)
- **anchors**: record §11.4.140/141 collision RESOLVED 2026-08-15 in CLAUDE.md Status summary (`80215c94b3`)
- **anchors**: record §11.4.140/141 collision RESOLVED 2026-08-15 in Constitution.md Status summary (`47744dade4`)

### Documentation (16)

- **constitution**: add helixconstitution-v69 CHANGELOG entry (`4d0172cbf9`)
- **constitution**: regenerate html/pdf/docx twins — §11.4.276 + §11.4.272-274 mirror-gap fix (`f9d1cde348`)
- pre-release currency pass — README Rev 5, 3 doc spot-checks (`8671bac214`)
- **fastcycle**: T048 Round 24 review M1 fix -- drop the hand-maintained line-number citation that drifted twice in two rounds (`36a351a6bd`)
- **fastcycle**: T048 Round 23 review M2/N1 fixes -- known_flaky_gates.tsv deletion comment + r22 regression line-citation drift (`9b1470f033`)
- **fastcycle/T085-r3**: honestly document the investigated-but-unreproduced fork-ordering cwd race (m4 MINOR) (`f5fb99b19b`)
- **fastcycle/T048-r21**: fix r14's stale cross-reference to the removed r12_regression.sh (`356fc48235`)
- **optimization**: SpecKit-004 + Superpowers analysis Revision 3 -- checkbox/reality gap, ATM-1097, BG-20260928-1956 fan-out case study (`8a46c2d80b`)
- **optimization**: SpecKit-004 + Superpowers analysis Revision 2 -- exhaustive delta since Revision 1 (`391c4ee09e`)
- **optimization**: add exhaustive SpecKit-004 + Superpowers development-cycle analysis (`c380a441ca`)
- **constitution-yaml**: regenerate non-deterministic .docx/.pdf sibling exports for constitution/groups/*.md (`0ff780dc4e`)
- **constitution-yaml**: §11.4.65/§11.4.74 sibling-parity exports for constitution/groups/*.md (`647f755353`)
- **§11.4.78/§11.4.275**: extend existing anchors with today's forensic evidence — no new anchor minted (`c7f38f4661`)
- capture real layer-4 Superpowers-TUI verification evidence for llmctl-small/vision/moe-fast (`454e331bb7`)
- **11.4.273**: propagate clauses (f) and (g) to the carriers, not just the count (`573c019055`)
- **11.4.273**: five more instrument failures, and two mandate clauses they expose (`bf181e2697`)

### Tests (11)

- **transcript_ingest**: track the extra_prefix_attribution fixture (T048 S8/S9 round-5 B-1) (`518d38dd9e`)
- **fastcycle/T085-r3**: close gate_runner_shard.py's zero-coverage tracker-DB/registry protection gap (R3-B2 BLOCKING) (`10c659e391`)
- **fastcycle**: T155/T156/T178 RED tests -- gate determinism + plan-struct landing/rule-diff/full-audit (`152e0663df`)
- **speckit-004**: T109 -- tier_route.py RED test + fixtures (US4) (`8875efcf30`)
- **fastcycle**: T110 -- RED test for T119 token-stability double-run tolerance (`74fb827a32`)
- **speckit-004**: T108 -- RED test + fixtures for evidence_ref.py (US4) (`38ce1534c1`)
- **speckit-004**: T105 -- RED test for T113 core/on-demand governance restructuring (`88fe546586`)
- **hooks**: stop the FUNCNEST fixtures passing for the wrong reason (`6589523e7e`)
- **hooks**: make the last three guard protections falsifiable (66 -> 70) (`f0424566c7`)
- **gates,BOB-195**: pin 18 unpinned quote-machine and AST predicates — 101 -> 144 assertions (`0b3300e9f1`)
- **workable-items,§11.4.209-round2-minor-obs-3**: per-terminal-event-type closure-evidence coverage — the reviewer's uncaught mutation (`fab23f07d1`)

### Chores and maintenance (21)

- bump 4 nested-submodule gitlinks + add stray TOWER_DETECTOR export siblings (`77db11f92e`)
- **fastcycle/T085-r3**: shellcheck hygiene -- 8 findings across 4 R3 remediation test files (zero behavior change) (`fb4e6f0733`)
- **fastcycle/T048-r21**: remove orphaned triplet() helper from r10 regression suite (SC2329, zero behavior change) (`3febb5167a`)
- **fastcycle/T048-r21**: remove obsolete digit-bound + nonzero-delta-clause regression suite (S11.4.124) (`e73ff73af5`)
- **fastcycle/T048-r21**: remove obsolete member-consistency + Failed:-count + FAIL_CLASS_RE regression suite (S11.4.124) (`42af075f0d`)
- **fastcycle/T048-r21**: remove obsolete registry-accounting + known-flaky-TSV-validation regression suite (S11.4.124) (`af4582bf2a`)
- **fastcycle/T048-r21**: remove obsolete noise-floor-classifier regression suite (S11.4.124) (`48a5ce5537`)
- **fastcycle/T085**: shellcheck hygiene -- remove 2 genuinely-dead SC2034 vars in R2 regression tests (zero behavior change) (`da248da33e`)
- **fastcycle/T048**: shellcheck hygiene -- suppress intentional pre-existing SC2015/SC2016/SC1091 in r7_regression.sh (zero behavior change) (`8fcdb7d93c`)
- **fastcycle/T177**: shellcheck hygiene -- suppress intentional SC2016 on scan_symlinks_raw's embedded python (zero behavior change) (`29885b3862`)
- **fastcycle**: shellcheck hygiene pass on T048/T177 files -- first real shellcheck run surfaced genuine pre-existing nits, zero behavior change (`4feb6abe6d`)
- **speckit-004**: T140 US5 shellcheck lint hygiene on 5 regression test files (`a1da02702c`)
- **docs**: §11.4.65/§11.4.73 four-format doc-export sync (stale companion docs regenerated) (`8a425209c6`)
- **codegraph**: retire codegraph_mcp_serve.sh — superseded by pre-existing codegraph_mcp.sh (`57326f3944`)
- update constitution submodule with nested submodule inheritance pointers committed and pushed (`6bf580511c`)
- commit CLAUDE.md/AGENTS.md inheritance pointers in all nested submodules (`c7064fa28b`)
- **codegraph**: append version-check event to the CodeGraph ledger (`f5876a3b70`)
- **ratchet**: advance gate-ledger baseline 419 -> 418 (§11.4.227(A)) (`7f16739a57`)
- **submodules**: bump docs_chain to 8e0abe0 — fix sync/verify disagreement (task #80) (`dd3b8884ea`)
- **docs_chain**: bump submodule pointer — untrack pre-existing binary (Task #44) (`f2342020e2`)
- **submodules**: pin docs_chain to helixcode-v1.1.0 (1bf67f9) + .gitignore build artifact + remove orphaned design-toolkit/ copy (`53853dd232`)

### Style (1)

- **speckit-004**: T158 -- SC2001 cleanup in redact_url assertion (pre-review) (`8316dbd2a7`)

### Other changes (68)

- Merge remote-tracking branch 'origin/main' (`00e01de544`)
- Auto-commit 1790964305090 (`c9ac78ef52`)
- cascade: docs(requests): BG-20260930-2222 -- resolve latest-btw paste error, map to in-flight SpecKit-004 fast-dev-cycles, record 10h merge-to-main directive (`80159cb5f2`)
- Merge branch 'main' of github.com:HelixDevelopment/HelixConstitution (`7259b7b6a3`)
- Auto-commit (`8fef19ed70`)
- cascade: feat(speckit-004): T033 apply hook patch -- expect_prebuild_baseline_tolerable wired into meta_test_false_positive_proof.sh baseline check (`310c065f7c`)
- cascade: feat(speckit-004): T035 done -- item_history.occurred_at schema migration (`74a1f6d49a`)
- cascade: feat(speckit-004): T058+T059 done, ATM-1104 decision brief finalized (`4d05c35284`)
- cascade: feat(speckit-004): T052 done -- io_trace RED test with strace-mechanism self-validation (`c46edbb7f9`)
- cascade: feat(speckit-004): T052 done -- io_trace RED test with strace-mechanism self-validation (`e41f3b27d2`)
- cascade: feat(speckit-004): T052 done -- io_trace RED test with strace-mechanism self-validation (`2c9e1cbe0c`)
- cascade: fix(capsule,mpv): ATM-1102 -- feature-overlay + web-api + MPV gate reconciliation (`04e3b1ae0a`)
- cascade: fix(fastcycle): T023 test_cycle_report_red.sh -- convert 4 prose stubs to real assertions (`acdcad4a9f`)
- cascade: fix(fastcycle): T020 test correctly exposes T036/T037 wiring gap (was bluffing green) (`fba49469db`)
- cascade: fix(fastcycle): T016/T017 reconciliation -- same T015-class structural defects (`81414959f9`)
- cascade: feat(fastcycle): T015/T024/T025 reconciliation + T029 residual N=12 fix (`aa61e79c7f`)
- cascade: chore(constitution): remove stray transcript_ingest.py.pre_mutation_backup scratch artifact (`c37a2edf87`)
- cascade: fix(T043): round-4 findings B1 (SIGHUP/SIGQUIT orphan-worktree leak) + B2 (substring item-match false-freeze) + B3 (relative --worktree-root dual-base-dir bug) (`ea173ed47c`)
- cascade: chore(constitution): bump submodule pointer for T036+T038+doc-export-sync (fastcycle US1) (`ae9184a796`)
- cascade: docs(fastcycle): T036 missing RED test authored (genuine spec gap closed) + implementation dispatched; T046 fix pass independently re-verified, round-2 review dispatched (`50f9ba8ef1`)
- cascade: feat(fastcycle): T039 anchor_citations.py + T034 review_record.py -- both GO after 2nd Opus-xhigh review (`0c4fbb745c`)
- cascade: feat(fastcycle): T028 fc_timer.sh + T041 cycle_report.py -- both independently re-verified GO (`7c2e1d5ccf`)
- cascade: feat(fastcycle): SpecKit-004 T023 RED test cycle_report.py (completes cycle_report fixture set; missing_record/empty_window fixtures landed incidentally in the prior commit due to concurrent subagent writes, harmless orphans until this commit, now referenced) (`7871f2c24f`)
- cascade: feat(fastcycle): SpecKit-004 Phase 3 US1 RED tests T016-T022, T024, T026 (T015/T023/T025 in flight) (`005c8a1f05`)
- cascade: chore(constitution): bump submodule pointer for SpecKit-004 Foundational batch (`7ce30dc175`)
- Auto-commit 1790522225222 (`317cf4352c`)
- Merge origin/main (BOB-175/240 workable-items fix, 10c3258) into T001-T003 anchors-tool setup scaffolding (a572767) — disjoint paths, no force-push (§11.4.113) (`c39635fc80`)
- cascade: docs(constitution): SpecKit constitution v2.1.0 -> v2.2.0 + CodeGraph MCP wrapper swap (`3a207983c1`)
- Merge origin/main (BOB-191 CM-DANGEROUS-COMBINATION-FAIL-CLOSED gate fix, 265dcec) into the CodeGraph MCP-wiring + heap-ceiling-correction work (8d98f1e) — both branch cleanly from the same 8a5f47a base, no force-push (§11.4.113). (`f8afb98ab0`)
- merge: fast-forward onto origin/main (8a5f47a) before pushing BOB-191 gate fix (`25980c1c53`)
- cascade: chore(constitution): bump submodule pointer to 6d4c2fde67b (codegraph watcher/scope fixes + upstream churn) (`b3a73cf5dc`)
- Merge origin/main: reconcile with upstream after §11.4.184(I) security-tooling extension (`61b0c69156`)
- Merge origin/main: reconcile with upstream (28 commits, incl. design-toolkit gitlink fix) after a locally-mislabeled but harmless pointer-bump commit (`8935d99434`)
- amend §11.4.209: Opus-xhigh default reviewer, Fable-xhigh for big/complex (supersedes 2026-07-15) (`f9e99be51e`)
- Add validation/verification submodules and inheritance wiring (`16af2338a5`)
- Auto-commit (`b7c8c23959`)
- Auto-commit (`f9f747acbe`)
- Auto-commit (`933a974e0a`)
- merge: integrate upstream design-toolkit pointer onto multitrack + skill-activation work (`71ac437300`)
- Auto-commit (`cbcf4eebdf`)
- Merge remote-tracking branch 'origin/main' (`3be10826f3`)
- Merge branch 'main' of github.com:HelixDevelopment/HelixConstitution (`6f24df90b5`)
- Auto-commit (`99d32c32fc`)
- Auto-commit (`f16ea779b8`)
- Auto-commit (`c45dffc539`)
- Auto-commit (`adcf660d43`)
- Merge remote-tracking branch 'origin/main' (`a09b1eac62`)
- cascade: merge(feature/mistiq-vader): integrate 342 commits into main (`9ca2a730a9`)
- cascade: merge(feature/mistiq-vader): integrate 342 commits into main (`e188f79350`)
- cascade: fix(anti-slop): resolve 6 discovered defect classes — anchors, credscan, stale binaries, dangling ids (`903a403372`)
- cascade: fix(anti-slop): resolve 6 discovered defect classes — anchors, credscan, stale binaries, dangling ids (`0dff6267e0`)
- cascade: feat(002): anti-slop-enforcement COMPLETE — 161/162, ratchet 418->397, 4 anchors + 21 gates (`3274506727`)
- cascade: feat(002): anti-slop-enforcement COMPLETE — 161/162, ratchet 418->397, 4 anchors + 21 gates (`baa702abf9`)
- cascade: feat(002): anti-slop spec — credential seam, harness self-repair, 7 findings (`4074fc8ed1`)
- cascade: feat(002): anti-slop spec — credential-seam sanitisation, 4 scanner findings, T402 false-[x] corrected (`78edaf8f7f`)
- Merge remote-tracking branch 'gitflic/main' (`16eb1b89d3`)
- cascade: feat(002): anti-slop spec — credential-seam sanitisation + 2 scanner findings (`956cde37e4`)
- cascade: feat(002): publish evidence-chain mechanism + 4 gates · 60/162 · F-002-04 filed (`eb97d39909`)
- Merge remote-tracking branch 'origin/main' (`997d48fe94`)
- cascade: AI-Curriculum enforcement: wire propagation suite, close 55->0 carrier debt, fix ledger ratchet + T5 fixture, purge fabricated F-n taxonomy (`8d017ddec4`)
- cascade: governance(§11.4.263): propagate anchor to 4 parent carriers + seed doc-coverage manifests (`1feef12121`)
- gates(§11.4.239-263): 19 mechanism gates + 19 paired §1.1 mutations + 2 libs (`07c44992ee`)
- §11.4.227(A): register the 3 gates §11.4.263 introduced (OWED-GATE-059..061) (`5d49f8cdbe`)
- Merge remote-tracking branch 'github/main' (`f797f93fe1`)
- §11.4.227(A) gate ledger: land 29 engine-driven propagation gates + deferral registry (`b08fd36f6b`)
- anchor(§11.4.263): NEW — process-group signal-safety mandate (BOB-126 forensic anchor) (`502586cdac`)
- Merge remote-tracking branch 'gitflic/main' (`3c91355178`)
- cascade: SpecKit Constitution v2.1.0 — bind AI-curriculum corpus + upstream anchors 11.4.239-262 (`2b66c7a8c8`)

## Full commit list (382 commits, newest first)

| Commit | Date | Subject |
| --- | --- | --- |
| `4d0172cbf9` | 2026-10-05 | docs(constitution): add helixconstitution-v69 CHANGELOG entry |
| `f9d1cde348` | 2026-10-05 | docs(constitution): regenerate html/pdf/docx twins — §11.4.276 + §11.4.272-274 mirror-gap fix |
| `190123339e` | 2026-10-05 | fix(governance): close §11.4.157 lockstep gap — §11.4.272-274 missing from all 4 mirrors |
| `8671bac214` | 2026-10-05 | docs: pre-release currency pass — README Rev 5, 3 doc spot-checks |
| `b0cff4775f` | 2026-10-05 | feat(governance): add §11.4.276 review-round budget (5-7 max, root-cause-driven) |
| `52da4194b6` | 2026-10-04 | feat(§11.4.209/§11.4.211): add genuine-unavailability Sonnet review fallback; fix carrier-strip #28/#29 false-positive test fixtures |
| `e971a01a83` | 2026-10-04 | fix(release_prefix): S8/S9 round-7 fix -- I-1 FULL remediation: table-driven near-miss basename sweep closes mC (PREFIX) + mD (CASE-FOLD) gaps, replaces D10+D11, fixes M1 temp-file leak + M2 dead generator code + M3 comment-enumeration drift |
| `00697b564b` | 2026-10-04 | fix(governance): §11.4.230(D) round-3 precision fix -- coalescing failed/refused-build handling + per-branch multi-coexistence clause + ledger row 107/108 parity |
| `2da2ed437e` | 2026-10-04 | fix(release_prefix): S8/S9 round-6 fix -- I-1 residual (D11 line-preserving basename-insert mutation coverage) + M-1 residual (defaulted count in diagnostic message) + M-4a residual (F3 ingest-failure also leaves ATM_STILL_WORKS unset) |
| `567581b0a3` | 2026-10-04 | fix(governance): §11.4.230(D) round-2 fix-forward on Opus-xhigh review NO-GO (2 Important, 6 Minor) |
| `5fd59fa374` | 2026-10-04 | feat(governance): §11.4.230 extended with clause (D) INCREMENTAL DELIVERY GRANULARITY + DECLARED QA-BUILD CADENCE |
| `b1959812f2` | 2026-10-04 | fix(release_prefix): S8/S9 round-5 fix -- I-1 (D10 basename-substring mutation coverage) + M-1 (grep -c doubled-output footgun) + M-4 (4 comment-accuracy corrections) |
| `518d38dd9e` | 2026-10-04 | test(transcript_ingest): track the extra_prefix_attribution fixture (T048 S8/S9 round-5 B-1) |
| `0c1c588f82` | 2026-10-04 | fix(release_prefix): S8/S9 round-4 -- I-A (4 reviewer mutations) + M-a..M-d closed |
| `be0638491e` | 2026-10-03 | fix(cycle_report): S12 round-6 GO -- REVIEW_SPAN_INVERTED/REVIEW_ELAPSED_NEGATIVE data-quality flags, proof-of-correctness gaps closed |
| `3e9389a41c` | 2026-10-03 | fix(release_prefix): S8/S9 round-3 -- B1/I1/I2/I3/M1 fixed, source build-eligible per S11.4.235(D) |
| `e1c6c3a182` | 2026-10-03 | fix(independence_tier): T048 round-37 review B3 -- absolute-path stat/id |
| `03c73c6cc3` | 2026-10-03 | fix(cycle_report): S12 F5/F6/F13 follow-ups, round 3 GO -- summed_review_duration_ms, --review-records-dir refusal, inverted-span exclusion |
| `49006bffa6` | 2026-10-03 | fix(execution_record): T048 round-36 review R36-I1 -- absolute-path grep in exec_record_lookup() |
| `72f5d61fa0` | 2026-10-03 | fix(cycle_report): ATM-1055 status-desync false positive + composition defects (T048 S12) |
| `97fd7779e9` | 2026-10-03 | fix(transcript_ingest): decouple hardcoded ATM- item-tag prefix (T048 S9) |
| `54010ed475` | 2026-10-03 | fix(release_prefix): CWD-independent + standalone/embedded dual-layout project-root resolution (T048 S8) |
| `77db11f92e` | 2026-10-03 | chore: bump 4 nested-submodule gitlinks + add stray TOWER_DETECTOR export siblings |
| `f41a83f7f9` | 2026-10-03 | feat(review_record): add optional finding_layer field per §11.4.235(D) |
| `e44f22fc54` | 2026-10-03 | feat(governance): §11.4.235 extended with clause (D) FINDING-LAYER CLASSIFIER |
| `4bd12c678f` | 2026-10-03 | fix(fastcycle/T177-r30): close independent-review Important -- a present-but-CORRUPT (not merely missing) base-commit object in an attacker-writable destination made rev-list --objects --missing=print fail outright, and Round 29's own exit-status capture around that call was correctly built but WRONGLY claimed to close no reachable gap |
| `eb790cec2e` | 2026-10-03 | fix(fastcycle/T177-r29): close R28 NO-GO -- fc_is_partial_clone() missed every promisor boolean spelling but 'true' plus partialclonefilter-only configs (Important-A), and the destination-side cat-file -e probe fired before the detector ever ran (Important-B) |
| `07beadef61` | 2026-10-03 | fix(fastcycle/CA-026-round2): close independent-review BLOCKING-1 -- git-dir isolation alone does not stop argv option injection via a dash-leading repo-local URL, re-enabling local RCE (ATM-1112) |
| `36a351a6bd` | 2026-10-03 | docs(fastcycle): T048 Round 24 review M1 fix -- drop the hand-maintained line-number citation that drifted twice in two rounds |
| `38f8c3f8c9` | 2026-10-03 | fix(fastcycle/CA-026): isolate remote-contact git-dir in verify_remote/_remote_head_tip -- untrusted repo-local core.sshCommand/credential.helper/remote.uploadpack fired arbitrary attacker code |
| `9d5068a9eb` | 2026-10-03 | fix(fastcycle/T177-r28): close R27 NO-GO -- a thin-pack destination without a partial-clone check could lazy-fetch an attacker promisor remote (Important-1), the sync hop's own bound was untested (Important-2), the disk-safety framing overstated what was actually fixed (Important-3); DISCLOSES a separate, OUT-OF-SCOPE finding in repo_verify.py's own remote-reachability check |
| `9b1470f033` | 2026-10-03 | docs(fastcycle): T048 Round 23 review M2/N1 fixes -- known_flaky_gates.tsv deletion comment + r22 regression line-citation drift |
| `660d2f3a02` | 2026-10-03 | fix(fastcycle/T177-r27): close R26 NO-GO -- unbounded object transfer could write ~71GiB per migration (I-1), `=` in a .gitmodules section name silently bypassed the R25-I1 submodule-pin fix (I-2), stderr suppression hid real diagnostics (M-a), partial-clone lazy-fetch hardening added |
| `fae49d84fb` | 2026-10-03 | fix(fastcycle/T177-r26): close R25 NO-GO -- push-into-untrusted-repo spawned receive-side hooks (B1), submodule config pins keyed by path not section name (I1), vacuous C4j + unanchored regex from the push-shape refactor (I2/M1), undisclosed protocol-allowlist scope narrowing (M2), header still describing the superseded push mechanism (M4) |
| `afe8fe56c1` | 2026-10-03 | fix(fastcycle/T177-r25): close R24 NO-GO -- protocol.allow=never was blocking ssh/https (B1), insteadOf still redirected hop-2/sync-fetch (B2), submodule.<name>.url bypassed the trusted URL on first-init (I1), stale wording (M2), repo_verify.py divergence documented (M1) |
| `b209fd9700` | 2026-10-03 | feat(fastcycle/T081): wire render_keys.py into sync_all_markdown_exports.sh's freshness gate (US2) |
| `dc972ea3db` | 2026-10-03 | fix(fastcycle/T177-r24): close R23 NO-GO -- full-scope filter neutralisation (git-lfs gateway), transport-executable closures, header correction, I23-1 dead-code removal, 2 minor wording fixes |
| `7b573e2922` | 2026-10-03 | fix(fastcycle/T085-r6): close R5-B1 BLOCKING D-Bus/systemd-run + USB-umount escapes, R5-I1 immediate-detach race, R5-I2 sibling-search field-presence bluff |
| `07db39b5dd` | 2026-10-03 | fix(fastcycle/T177-r23): close R22 NO-GO -- process-wide, full-effective-config filter-driver neutralisation; withdraw the Round 22 "CLOSED" overclaim |
| `36d2a9a3b9` | 2026-10-03 | fix(fastcycle/review): tower_detector Round 3 independent review -- verdict GO; close the 1 new MINOR + 2 cosmetic notes; 102 -> 103 assertions |
| `1dc5872df6` | 2026-10-03 | fix(fastcycle/review): tower_detector Round 2 independent review -- verdict GO; remediate 5 new MINOR findings (unpinned MINOR-5/NEW-5 fixes, stale docs, selective T177 row, inaccurate ordering-rationale claim); 88 -> 102 assertions |
| `071f325c6f` | 2026-10-03 | fix(fastcycle/review): tower_detector Round 1 independent review remediation -- 2 IMPORTANT (symbol-attribution false-positives, untested headline output), 5 MINOR; 56 -> 88 assertions, all 5 reviewer mutations now caught |
| `90732778df` | 2026-10-03 | fix(fastcycle/T177-r22): close R21-I1 filter-driver RCE + J19/J28 disposition-record misattribution |
| `204aa7d498` | 2026-10-03 | fix(hooks/test_credential_scan_lib): remediate 2 minor review notes, comment-only |
| `b48b2c28de` | 2026-10-03 | fix(fastcycle/review): tower_detector test suite -- shellcheck SC2016 hygiene (info-level), zero behavior change |
| `1edb7c5ed6` | 2026-10-03 | fix(hooks/test_credential_scan_lib): shellcheck cleanup, zero behavior change |
| `f662b4d9b2` | 2026-10-03 | feat(fastcycle/review): git-history "patch-tower" (S11.4.250) detector -- new standalone, zero-overlap tooling |
| `1dea38dec8` | 2026-10-03 | fix(hooks/test_credential_scan_lib): restructure GOLDEN-BAD fixtures so this test's own source bytes never trip precheck_pack_run.py's check_secret_scan() |
| `68ddb807ae` | 2026-10-03 | fix(fastcycle/T085-r5): shellcheck hygiene -- SC2181+SC2329, zero behavior change |
| `10b7a06c4a` | 2026-10-03 | fix(fastcycle/T085-r5): 4 shared architectural primitives closing Round 4 NO-GO (R4-B1 BLOCKING, R4-I1/R4-I2 IMPORTANT, 6 Minor) |
| `0a1ec70c43` | 2026-10-03 | fix(fastcycle/T048-r22): shellcheck SC2016 hygiene on test_fc_timer_golden_output_r22_regression.sh -- zero behavior change |
| `ceeb3c7fc9` | 2026-10-03 | fix(fastcycle/T177-r21-precheck): shellcheck cleanup on migrate.sh + its test, zero behavior change |
| `7f033475f0` | 2026-10-02 | fix(fastcycle/T048-r22): dedicated R22-I1 SKIP-rule regression suite + M2 comment-honesty fix + M3 dead-registry removal |
| `00e01de544` | 2026-10-02 | Merge remote-tracking branch 'origin/main' |
| `cc25c1707d` | 2026-10-02 | fix(hooks): credential_scan_lib.sh false-positive on a shell variable reference adjacent to a git identity email (carrier-strip #27) |
| `16a8d7176c` | 2026-10-02 | fix(fastcycle): T177 Round 21 -- rebuild migrate.sh's publish step in an isolated tool-owned bare repo, closing R20-B1 + Gap 1 + a self-found submodule analogue |
| `c9ac78ef52` | 2026-10-02 | Auto-commit 1790964305090 |
| `fb4e6f0733` | 2026-10-02 | chore(fastcycle/T085-r3): shellcheck hygiene -- 8 findings across 4 R3 remediation test files (zero behavior change) |
| `3febb5167a` | 2026-10-02 | chore(fastcycle/T048-r21): remove orphaned triplet() helper from r10 regression suite (SC2329, zero behavior change) |
| `f5fb99b19b` | 2026-10-02 | docs(fastcycle/T085-r3): honestly document the investigated-but-unreproduced fork-ordering cwd race (m4 MINOR) |
| `473efd033f` | 2026-10-02 | fix(fastcycle/T085-r3): review_record.py gate closes BOTH halves of the original I-R2-8 finding -- deterministic evidence resolution + precheck_used (R3-I4 IMPORTANT) |
| `3a616931e1` | 2026-10-02 | fix(fastcycle/T085-r3): test_render_keys_red.sh never discards concurrent uncommitted edits during cleanup (R3-I3 IMPORTANT) |
| `b50e685c60` | 2026-10-02 | fix(fastcycle/T085-r3): catchset_compare.py seed_conflict now genuinely flips the superset verdict (R3-I2 IMPORTANT) |
| `10c659e391` | 2026-10-02 | test(fastcycle/T085-r3): close gate_runner_shard.py's zero-coverage tracker-DB/registry protection gap (R3-B2 BLOCKING) |
| `a4e35eb5ec` | 2026-10-02 | fix(fastcycle/T085-r3): io_trace_build_map.py device-reaching-binary sandbox (PRIMARY defense) + classifier widening + normal-return killpg (R3-B1 BLOCKING, R3-I1) |
| `89dcdbbd16` | 2026-10-02 | fix(fastcycle/T085-r3): batch_bisect.py run_gate_on_tree normal-return killpg + wip-caps shared backup + m1/m5 path containment (R3-I1, R3-B3 sibling, m1, m5) |
| `c6f1651214` | 2026-10-02 | fix(fastcycle/T085-r3): backstop_compare.py apply_force_full() no longer destroys its own backup (R3-B3 BLOCKING) |
| `00b236151b` | 2026-10-02 | fix(fastcycle/T085-r3): add shared safe_killpg() + atomic_backup_and_replace() primitives (R3-B3, R3-I1 foundation) |
| `356fc48235` | 2026-10-02 | docs(fastcycle/T048-r21): fix r14's stale cross-reference to the removed r12_regression.sh |
| `ff3148acb7` | 2026-10-02 | fix(fastcycle/T048-r21): trim r7/r10/r14 regression suites to their still-relevant coverage (S11.4.124) |
| `b348b4056b` | 2026-10-02 | fix(fastcycle/T048-r21): replace the S11.4.250 heuristic-tower FR-002 cascade with the round-20 reviewer's strict 3-rule comparison |
| `1f693d78ef` | 2026-10-02 | fix(fastcycle/T048-r21): empty known_flaky_gates.tsv -- both registered gates genuinely fixed |
| `e73ff73af5` | 2026-10-02 | chore(fastcycle/T048-r21): remove obsolete digit-bound + nonzero-delta-clause regression suite (S11.4.124) |
| `42af075f0d` | 2026-10-02 | chore(fastcycle/T048-r21): remove obsolete member-consistency + Failed:-count + FAIL_CLASS_RE regression suite (S11.4.124) |
| `af4582bf2a` | 2026-10-02 | chore(fastcycle/T048-r21): remove obsolete registry-accounting + known-flaky-TSV-validation regression suite (S11.4.124) |
| `48a5ce5537` | 2026-10-02 | chore(fastcycle/T048-r21): remove obsolete noise-floor-classifier regression suite (S11.4.124) |
| `9313143950` | 2026-10-02 | fix(fastcycle/review): RB-002 precheck sibling-search/blast-radius honest verdict |
| `03f911e056` | 2026-10-02 | fix(fastcycle/review): RB-002 precheck-pack scoping fix + one-shot build wrapper |
| `da248da33e` | 2026-10-02 | chore(fastcycle/T085): shellcheck hygiene -- remove 2 genuinely-dead SC2034 vars in R2 regression tests (zero behavior change) |
| `8fcdb7d93c` | 2026-10-02 | chore(fastcycle/T048): shellcheck hygiene -- suppress intentional pre-existing SC2015/SC2016/SC1091 in r7_regression.sh (zero behavior change) |
| `29885b3862` | 2026-10-02 | chore(fastcycle/T177): shellcheck hygiene -- suppress intentional SC2016 on scan_symlinks_raw's embedded python (zero behavior change) |
| `c48356b4b3` | 2026-10-02 | fix(fastcycle/T048): round 19 -- remediate independent round-18 review (0 Blocking, 2 Important, 4 Minor) |
| `7322d08b89` | 2026-10-02 | fix(fastcycle/consumers): T177 Round 19 -- data-integrity hardening: verify every git object this tool reads for a security decision genuinely hashes to the id it claims (R18-B1) + 4 minors |
| `e6d86aaa4f` | 2026-10-02 | fix(fastcycle/T048): round 17 follow-up -- A2/A2mirror/A2b/A2mix fixtures were stale, not pre-existing (round 17's own diagnosis was wrong) |
| `a16778f07c` | 2026-10-02 | fix(fastcycle/T048): round 17 -- remediate independent round-16 review (0 Blocking, 2 Important, 3 Minor) |
| `ff833bbb09` | 2026-10-02 | fix(fastcycle/T048): round 15 -- remediate independent round-14 review (0 Blocking, 2 Important, 5 Minor, 2 nits) |
| `2645dc8fa9` | 2026-10-02 | fix(fastcycle/consumers): T177 Round 17 -- remediate independent round-16 review (1 Blocking, 1 Important, 3 Minor) |
| `4feb6abe6d` | 2026-10-02 | chore(fastcycle): shellcheck hygiene pass on T048/T177 files -- first real shellcheck run surfaced genuine pre-existing nits, zero behavior change |
| `432f417d6a` | 2026-10-02 | fix(fastcycle/consumers): T177 Round 15 -- remediate independent round-14 review (1 Blocking, 1 Important, 1 Minor) |
| `df091b68dc` | 2026-10-02 | fix(fastcycle/T048): round 13 -- remediate independent round-12 review (0 Blocking, 1 Important, 3 Minor) |
| `09d7aae6c9` | 2026-10-02 | fix(fastcycle/consumers): T177 Round 13 -- remediate independent round-12 review (1 Blocking, 1 Important, 1 Minor) |
| `e2c92dd401` | 2026-10-02 | fix(fastcycle/T048): round 11 -- remediate independent round-10 review (1 Blocking, 2 Important, 5 Minor) |
| `0891f78a35` | 2026-10-02 | fix(fastcycle/consumers): T177 Round 11 -- remediate independent round-10 review (1 Blocking, 2 Important, 3 Minor) |
| `6b384e4942` | 2026-10-02 | fix(fastcycle/T048): round 9 -- remediate independent round-8 review (1 Blocking, 3 Important, 3 Minor) |
| `7546a3721a` | 2026-10-02 | fix(fastcycle/consumers): T177 Round 9 -- remediate independent round-8 review (0 Blocking, 3 Important, 6 Minor) |
| `aaf314bb40` | 2026-10-02 | fix(fastcycle/consumers): T177 Round 7 -- remediate independent round-6 review (1 Blocking, 6 Important, 5 Minor) |
| `c512992545` | 2026-10-02 | fix(fastcycle/T048): round 7 -- root-cause R6-B1 (shared TMPDIR collision), fix R6-I1/I2/I3 + R6-M1..M4 |
| `4e9b39f398` | 2026-10-01 | fix(fastcycle/consumers): T177 Round 5 -- remediate independent Opus round-4 review (1 Blocking, 6 Important, 5 Minor) |
| `ceb0ff6c8f` | 2026-10-01 | fix(speckit-004): T140 round 21 -- top-level pseudo-ref FIFO fail-closed + deterministic CLI zombie test |
| `bd3fd377fd` | 2026-10-01 | fix(speckit-004): T140 round 19 -- fail-closed admin-dir symlink/FIFO walk + zombie-exclusion for bounded drain + B3 test confound |
| `05b623996b` | 2026-10-01 | fix(fastcycle/consumers): T177 Round 3 -- remediate independent Opus round-2 review (4 Blocking, 6 Important, 4 Minor) |
| `99d772d51f` | 2026-10-01 | fix(speckit-004): T140 round 17 -- reflog old-oid test coverage + bounded post-kill drain + fail-closed admin-dir walk |
| `eaa464fb91` | 2026-10-01 | fix(speckit-004): T048 round 6 -- golden test requires a same-run triplet (R5-I1/I2/I3 + m1-m9) |
| `292f2ec9b1` | 2026-10-01 | fix(fastcycle/migrate): T177 Round 2 R2-B2/I1/I3/I4/I5/I6 remediation -- transient-file scratch isolation, data_change honesty, required MIGRATED fields, verification-required guard-viability |
| `a588d9434b` | 2026-10-01 | fix(speckit-004): T140 round 15 -- custody_sweep refuses git state destroyed OUTSIDE the files |
| `cf0f330cac` | 2026-10-01 | fix(speckit-004): T140 round 13 -- custody_sweep positive restorability oracle (B-1) + I-1/I-2/M-1/M-2/M-3 |
| `d21134beb6` | 2026-10-01 | feat(fastcycle): T179 CT-5 -- triple subcommand (ATM-1109) |
| `10ea16ae58` | 2026-10-01 | fix(speckit-004): T140 round 11 -- custody_sweep data-safety (B1/B2) + I1-I6, I7 tracked gap |
| `cc19302e58` | 2026-10-01 | fix(speckit-004): T158 round-6 review NO-GO -- conductor-adjudicated fix (I6-1/I6-2) |
| `e14efd0f5b` | 2026-10-01 | fix(speckit-004): T158 round-5 (FINAL scheduled round) remediation -- I5-1/I5-2/I5-3 + inherited-env write defect |
| `111aef7864` | 2026-10-01 | fix(speckit-004): T158 round-4 remediation -- structural fail-closed redact_url + I4-3 index-write pin |
| `a1da02702c` | 2026-10-01 | chore(speckit-004): T140 US5 shellcheck lint hygiene on 5 regression test files |
| `d2f088fdc2` | 2026-10-01 | fix(speckit-004): T158 round-3 lint fix -- SC2034 + a self-introduced test bug |
| `1270caa27e` | 2026-10-01 | fix(speckit-004): T158 Round 3 NO-GO remediation -- I-N1/I-N2/I-N3 fixed+test-proven |
| `adfd2c8e3c` | 2026-10-01 | fix(speckit-004): T158 Round 2 NO-GO remediation -- B1/I1/I2/I3 fixed+test-proven, redact_url query-string leak closed |
| `8316dbd2a7` | 2026-10-01 | style(speckit-004): T158 -- SC2001 cleanup in redact_url assertion (pre-review) |
| `e76d693402` | 2026-10-01 | fix(speckit-004): T158 Round 1 NO-GO remediation -- 9/9 BLOCKING+IMPORTANT fixed+test-proven, 3/3 unvalidated mutations closed, redact_url credential leak fixed |
| `5c4698caa7` | 2026-10-01 | feat(fastcycle): T159 landing/rule-diff + T179 research/plan -- GO after 6+4 review rounds each |
| `0e31391084` | 2026-10-01 | feat(fastcycle): T160 gate_determinism_sweep.py -- GREEN against T155's RED test |
| `152e0663df` | 2026-09-30 | test(fastcycle): T155/T156/T178 RED tests -- gate determinism + plan-struct landing/rule-diff/full-audit |
| `501d397c2d` | 2026-09-30 | fix(speckit-004): T085 Round 2 remediation -- 5 Blocking + 9 Important + 1 Minor, all mutation-proven |
| `7146ddabfe` | 2026-09-30 | fix(speckit-004): T140 Round 10 NO-GO -- root-cause fix: shared fc_entry.py CLI-entry primitive (emit_result/diag split, FcArgumentParser, run_cli_main+os._exit) + lstat-based tree hasher, closing B1/I1/I2 for good |
| `80159cb5f2` | 2026-09-30 | cascade: docs(requests): BG-20260930-2222 -- resolve latest-btw paste error, map to in-flight SpecKit-004 fast-dev-cycles, record 10h merge-to-main directive |
| `c715cfba1f` | 2026-09-30 | fix(speckit-004): T048 Round 4 NO-GO -- R4-I1/I2/I3/I4 regression coverage + minors |
| `cac956f32d` | 2026-09-30 | fix(fastcycle/migrate): T177 Round 1 B2+B3+I1+I2+I3+I4+I5+I6 -- hook runs against the consumer not the caller, CA-026 genuinely implemented, honest data_change, all remotes attempted, no-force-push bypass closed, already-at-target converges, consumer gates discovered, review bound to this migration |
| `46ccde2603` | 2026-09-30 | fix(fastcycle/audit): T177 Round 1 B4+I7+I8+I9 -- coverage dedup by id, honest ESTIMATE labelling, non-tautological CA-010, all local checkouts audited |
| `c16935cd5a` | 2026-09-30 | fix(fastcycle/enumerate): T177 Round 1 B1 -- gh/glab auth-or-rate-limit failures no longer read as confirmed-zero-hits |
| `448375ebd5` | 2026-09-30 | fix(speckit-004): T140 Round 9/9b NO-GO -- close the whole class: pre-invalidate stale --out, guard every print, fix -OO doc crash, resolve symlink escapes |
| `78c7a34187` | 2026-09-30 | fix(speckit-004): T085 Round 1 m1 -- affected_set.py WORKTREE mode now sees untracked files and rename-hidden paths |
| `0010551c40` | 2026-09-30 | fix(speckit-004): T085 Round 1 m2 -- flake_ledger.py read-modify-write races fixed with flock |
| `b1ca7d7ef8` | 2026-09-30 | fix(speckit-004): T085 Round 1 I7/I8 -- backstop UNVERIFIED state + change_id check, destructive-test fixes |
| `07d8c59cb5` | 2026-09-30 | fix(fastcycle): T048 R3-I6 -- wire real golden-output with/without-timers comparison |
| `76cd79ac88` | 2026-09-30 | fix(speckit-004): T085 Round 1 B1/B2/I1-I4 -- catchset_compare per-defect proof, io_trace_build_map.py, verdict/mutation cache integrity, shard read-set union |
| `b34cc429d6` | 2026-09-30 | fix(fastcycle): T048 round-3 R3-I4/R3-I5/R3-M1/R3-M2 remediation |
| `bb88781ae1` | 2026-09-30 | fix(fastcycle/migrate): worktree-blind backup + .gitmodules section-name assumption (T175 follow-up) |
| `414d9764d0` | 2026-09-30 | fix(speckit-004): T140 Round 8 NO-GO -- except Exception dispatch boundary + scratch-repo GIT_DIR isolation |
| `09470a5111` | 2026-09-30 | fix(speckit-004): T140 Round 7 NO-GO -- one top-level fc_common.SAFE_EXCEPTIONS dispatch boundary per tool + all R7-I1..I6 + M1-M3 fixed |
| `898051ce13` | 2026-09-30 | fix(speckit-004): T153 Round 2 NO-GO B1+B4 -- host_report.py symlink-tree-backup guard + permission-denied-vs-absent probe |
| `cbad517ef2` | 2026-09-30 | fix(speckit-004): T048 round-2 NO-GO remediation -- N1 driver-path assertion, F9 root-cause+reference fix, N2/N3/F13/F7/F4 already-landed verified, F14/F15/F17/N6 in parent repo |
| `449de8f130` | 2026-09-30 | fix(fastcycle): T153 Round-1 NO-GO B3+B4 -- limits-probe isolation + absent-root evidence |
| `bfacf30de2` | 2026-09-30 | fix(fastcycle): T140 Round 6 NO-GO R6-I1/R6-I2/R6-I3/N1/N2 -- fail-closed OSError/OverflowError/write-guard + parse-time non-finite rejection + typed-id dedup fix + 3 new regression-test files |
| `27f43a7342` | 2026-09-30 | feat(speckit-004): US8 T166-T172,T174,T176 GREEN -- consumer enumerate/audit/migrate |
| `68b44471ad` | 2026-09-30 | fix(fastcycle): T153 Round-1 NO-GO B1+B2 -- guarded delete + needle-scratch safety |
| `a925a8dabf` | 2026-09-30 | feat(fastcycle): SpecKit-004 US2 T070-T074,T076-T078,T080 -- 8 fast-lane gate tools, all TDD GREEN with real mutation-flip proof |
| `2615c07efd` | 2026-09-30 | feat(speckit-004): T141-T151 -- host resource attribution/cleanup/limits/floor (US6) |
| `b92b725c7f` | 2026-09-30 | feat(speckit-004): T154+T158 -- recursive clean+push verifier + RED/GREEN suite |
| `80ef88cb47` | 2026-09-30 | fix(speckit-004): T140 Round 5 NO-GO R5-I1/R5-I2/R5-I3/R5-N1 -- handoff.py up-front shape-validation primitive + limit_class.py cmd_place shape check |
| `862be3782a` | 2026-09-30 | fix(speckit-004): T140 Round 4 NO-GO finding R4-I1 -- handoff.py resume-check wrong-type-field fail-closed fixes |
| `8ea5b2ff3f` | 2026-09-30 | fix(speckit-004): T140 Round 3 NO-GO finding R3-I1 -- handoff.py resume-check malformed-entry + id-collision fail-closed fixes |
| `aa6b0a8bdc` | 2026-09-30 | fix(speckit-004): T126 fixtures -- add ground_truth_effects.json sidecars, restore single-issue isolation |
| `8412c56f25` | 2026-09-30 | fix(speckit-004): T140 Round 2 NO-GO findings I2 + I3 -- handoff.py resume-check fail-closed corrections + regression-guard re-pin |
| `048bb8b8ab` | 2026-09-30 | fix(speckit-004): T140 Round 1 NO-GO finding B1 -- sc006 exercise models cap-kill as real crashed, adds blocked + still-running roles |
| `cf0242a0b9` | 2026-09-30 | fix(speckit-004): T140 Round 1 NO-GO findings I3 + I4 + I5(handoff.py half) |
| `d677f0c47d` | 2026-09-30 | fix(speckit-004): T140 Round 1 NO-GO finding I5 (limit_class.py half) -- add --determinism-check |
| `e4dbfbb1af` | 2026-09-30 | feat(speckit-004): T138 -- SC-006 exercise: sc006_exercise.sh + sc006_agent_worker.sh, run twice live GREEN |
| `3926509592` | 2026-09-30 | feat(speckit-004): T132 -- heartbeat.sh (emit+classify), T124 flipped GREEN |
| `64daa96f99` | 2026-09-30 | feat(speckit-004): T134 -- handoff.py resume/resume-check implemented, T126's RED test flipped GREEN (3x deterministic) |
| `53fa37cd0e` | 2026-09-30 | feat(speckit-004): T136 -- limit_class.py place implemented, T128's RED test flipped GREEN (3x deterministic) |
| `d9e696442a` | 2026-09-30 | feat(speckit-004): T137 -- custody_sweep.py implemented, T129's RED test flipped GREEN (3x deterministic) |
| `f2a11dec9f` | 2026-09-30 | feat(speckit-004): T133 -- handoff.py write/validate implemented, T125's RED test flipped GREEN (3x deterministic) |
| `9980822851` | 2026-09-30 | feat(speckit-004): T135 -- limit_class.py implemented, T127's RED test flipped GREEN (3x deterministic) |
| `13b1bd5034` | 2026-09-30 | feat(speckit-004): T125 -- RED test test_handoff_red.sh + fixtures/handoff/ |
| `b002a7ef7c` | 2026-09-30 | feat(speckit-004): T124 -- heartbeat-liveness RED test built + run, real TaskStop kill attempt genuinely failed (captured), closest real-evidence-backed approximation used |
| `3bbb45a395` | 2026-09-30 | feat(fastcycle): T126 -- resume-revalidate RED test + fixtures (5 Safe-to-Resume classes + CT-5) |
| `337f1afc57` | 2026-09-30 | feat(fastcycle): T129 -- custody_sweep RED test + fixtures, task-text stale-state correction |
| `c6a2cf98c1` | 2026-09-30 | feat(fastcycle): T122 -- completion_probe.sh, real dispatch, R-04 confirmed |
| `02cc83f883` | 2026-09-30 | fix(fastcycle): T121 review -- fail-closed tier routing + widening-only subset selection |
| `2433a6cbe9` | 2026-09-30 | feat(speckit-004): T113 -- core_ondemand_manifest.json (empty on_demand_files) |
| `ef20dae707` | 2026-09-30 | feat(speckit-004): T113 -- constitution-layer core-vs-on-demand restructure |
| `10d3821778` | 2026-09-30 | feat(fastcycle): T115 -- dispatch_prefix.py implemented, T106 RED->GREEN |
| `ddef94b60b` | 2026-09-30 | feat(fastcycle): T118 -- tier_route.py implemented, T109 RED->GREEN |
| `6384751c90` | 2026-09-29 | feat(speckit-004): T112 -- implement governance_subset.py, T104 RED->GREEN |
| `3d8ffd6c11` | 2026-09-29 | feat(speckit-004): T117 -- implement evidence_ref.py (DEC-29 reference create/consume/reverify) |
| `be9efde5bd` | 2026-09-29 | feat(fastcycle): T111 -- author T110's missing "tolerance read after the runs" mutation |
| `430ebe920c` | 2026-09-29 | feat(fastcycle): T106 RED test + fixtures for dispatch_prefix.py (US4) |
| `8875efcf30` | 2026-09-29 | test(speckit-004): T109 -- tier_route.py RED test + fixtures (US4) |
| `74fb827a32` | 2026-09-29 | test(fastcycle): T110 -- RED test for T119 token-stability double-run tolerance |
| `7259b7b6a3` | 2026-09-29 | Merge branch 'main' of github.com:HelixDevelopment/HelixConstitution |
| `8fef19ed70` | 2026-09-29 | Auto-commit |
| `85b7e85946` | 2026-09-29 | fix(speckit-004): T108 -- correct a false-attribution citation (§11.4.6) |
| `38ce1534c1` | 2026-09-29 | test(speckit-004): T108 -- RED test + fixtures for evidence_ref.py (US4) |
| `545aad42c3` | 2026-09-29 | feat(speckit-004): T107 -- RED test for T116's tool/skill deferral manifest (US4) |
| `88fe546586` | 2026-09-29 | test(speckit-004): T105 -- RED test for T113 core/on-demand governance restructuring |
| `5ada5ab433` | 2026-09-29 | feat(speckit-004): T104 -- RED test + fixtures for governance_subset.py (US4) |
| `974f35da34` | 2026-09-29 | fix(speckit-004): T103 US3 review remediation -- shipped binary, seam hardening, reopen-rate state |
| `310c065f7c` | 2026-09-29 | cascade: feat(speckit-004): T033 apply hook patch -- expect_prebuild_baseline_tolerable wired into meta_test_false_positive_proof.sh baseline check |
| `3371b60fdf` | 2026-09-29 | fix: §11.4.28(B) CM-OWNED-SUBMODULE-DECOUPLING violations in fastcycle SpecKit-004 files |
| `9db360ba93` | 2026-09-29 | fix(security): baseline_replay.sh -- symlink-follow-write guard + submodule protocol hardening |
| `460e9a4d5b` | 2026-09-29 | fix(baseline_replay): T048 F9 -- root-cause exit_code=2 crash + fix (submodule init + resource_tool compile), signal-safety hardening, output-capture hardening |
| `5703761123` | 2026-09-29 | fix(speckit-004): T048 review round-1 remediation -- F7 (4 stale/misdirected RED assertions) + F8 (test-vs-implementation field disagreement) |
| `99ed59f28e` | 2026-09-29 | feat(speckit-004): T097 done -- wire sibling_search_check.sh into closure_seam.go (CR-004) |
| `2aca741dc9` | 2026-09-29 | feat(speckit-004): T098 done -- intake_match.go: SOL-07 intake-dedup matcher (§11.4.214), wired into report_item.sh |
| `f7d980b53c` | 2026-09-29 | feat(speckit-004): T095 done -- closure_seam.go: CR-001/CR-002 evidence- class-at-closure floor + E4 (CR-005 slice) guard-freshness, until T087 GREEN |
| `e78e506714` | 2026-09-29 | feat(speckit-004): T089 RED test -- Go test for recurrence-linking (SOL-07/§11.4.214) |
| `0838c997a8` | 2026-09-29 | feat(speckit-004): T092 RED test -- test_2nd_display_triage_red.sh (US3, T-D07) |
| `dd87dfc31e` | 2026-09-29 | feat(speckit-004): T087 done -- RED Go test for closure evidence-class refusal (CR-001/CR-002/CR-005 gap) |
| `528c76cbe7` | 2026-09-29 | feat(speckit-004): T094 -- add --determinism-check to escape_classify.py |
| `17989fe5cc` | 2026-09-29 | feat(fastcycle): T099 done -- implement churn_rank.py, T090 RED-\>GREEN |
| `84a8177b38` | 2026-09-29 | feat(speckit-004): T096 done -- sibling_search_check.sh until T088 shell-half GREEN |
| `ea6c98d224` | 2026-09-29 | feat(speckit-004): T100 done -- implement closure/reopen_rate.py until T091 GREEN |
| `d1418f09ae` | 2026-09-29 | feat(speckit-004): T094 done -- escape_classify.py implementation, RED->GREEN |
| `30beb9a802` | 2026-09-29 | feat(fastcycle): T045 -- collect_baseline.py orchestrator + live gate-cmd bug fix |
| `133ef34ba8` | 2026-09-29 | feat(speckit-004): T088 RED tests -- sibling-search artefact + closure-seam refusal per CR-004 |
| `5db442daad` | 2026-09-29 | feat(speckit-004): T086 RED test -- escape_classify.py per contract closure-refusal |
| `92e51d99e0` | 2026-09-29 | feat(speckit-004): T090 RED test -- churn_rank.py per-component age/churn ranking |
| `cfb07cb1c7` | 2026-09-29 | feat(workable-items): T044 -- fix pandoc/YAML export + permanent status-desync guard |
| `bc0e21fa0d` | 2026-09-29 | feat(fastcycle): T064 -- catchset_compare.py + gate_audit.py transfer-proof |
| `02ee959dbb` | 2026-09-29 | feat(fastcycle): T069 -- affected_set.py sound affected-gate selection |
| `9ff79bac0a` | 2026-09-29 | feat(fastcycle): T068 -- verdict_cache.py content-addressed cache |
| `54510c9505` | 2026-09-29 | feat(fastcycle): T066 -- io_trace.sh observed-I/O capture + gate->inputs map |
| `56736d7e4e` | 2026-09-29 | feat(fastcycle): T062 -- render_keys RED test completing the T-C01..T-C12 batch |
| `acb21df3da` | 2026-09-29 | feat(fastcycle): T040 -- build_deploy_qa_events.py validate+join core |
| `74a1f6d49a` | 2026-09-29 | cascade: feat(speckit-004): T035 done -- item_history.occurred_at schema migration |
| `1266cd22df` | 2026-09-29 | feat(workable-items): T035 -- item_history.occurred_at + occurred_at_source |
| `44c7d99308` | 2026-09-29 | feat(fastcycle): T060 -- backstop RED test with DEC-17 drift + freshness-queue reference implementations |
| `4d05c35284` | 2026-09-28 | cascade: feat(speckit-004): T058+T059 done, ATM-1104 decision brief finalized |
| `8c64599f43` | 2026-09-28 | feat(fastcycle): T058 gate_audit + T059 flake_ledger RED tests, T057 isolation hardening |
| `c46edbb7f9` | 2026-09-28 | cascade: feat(speckit-004): T052 done -- io_trace RED test with strace-mechanism self-validation |
| `e41f3b27d2` | 2026-09-28 | cascade: feat(speckit-004): T052 done -- io_trace RED test with strace-mechanism self-validation |
| `2c9e1cbe0c` | 2026-09-28 | cascade: feat(speckit-004): T052 done -- io_trace RED test with strace-mechanism self-validation |
| `84e2ed69c1` | 2026-09-28 | feat(fastcycle): T052 -- io_trace RED test with strace-mechanism self-validation |
| `04e3b1ae0a` | 2026-09-28 | cascade: fix(capsule,mpv): ATM-1102 -- feature-overlay + web-api + MPV gate reconciliation |
| `8348856ae4` | 2026-09-28 | fix(gates): ATM-1102 -- Capsule/MPV feature-control + gate-ledger fixes; T050/T051 fixtures |
| `8a46c2d80b` | 2026-09-28 | docs(optimization): SpecKit-004 + Superpowers analysis Revision 3 -- checkbox/reality gap, ATM-1097, BG-20260928-1956 fan-out case study |
| `acdcad4a9f` | 2026-09-28 | cascade: fix(fastcycle): T023 test_cycle_report_red.sh -- convert 4 prose stubs to real assertions |
| `fba49469db` | 2026-09-28 | cascade: fix(fastcycle): T020 test correctly exposes T036/T037 wiring gap (was bluffing green) |
| `81414959f9` | 2026-09-28 | cascade: fix(fastcycle): T016/T017 reconciliation -- same T015-class structural defects |
| `aa61e79c7f` | 2026-09-28 | cascade: feat(fastcycle): T015/T024/T025 reconciliation + T029 residual N=12 fix |
| `c37a2edf87` | 2026-09-28 | cascade: chore(constitution): remove stray transcript_ingest.py.pre_mutation_backup scratch artifact |
| `ea173ed47c` | 2026-09-28 | cascade: fix(T043): round-4 findings B1 (SIGHUP/SIGQUIT orphan-worktree leak) + B2 (substring item-match false-freeze) + B3 (relative --worktree-root dual-base-dir bug) |
| `205cd14ace` | 2026-09-28 | fix(T043): round-3 review findings F1 (bluff-gate-shape) + F2 (symbolic ref) + F3a/b/c |
| `4e4abba595` | 2026-09-28 | fix(T038): complete PART E redesign — full dynamic column allowlist closes round-3's 7 defeating mutations |
| `5cada1d714` | 2026-09-28 | feat(fastcycle): T031 tracker-writer timing instrumentation (db.go) |
| `a9a83e727a` | 2026-09-28 | fix(T043): round-2 review findings N1 (BLOCKING-class residual leak) + N2/N4/N5 |
| `d77886dd12` | 2026-09-28 | fix(T038): guard PASS-bluff on encoded credential leaks (F1 BLOCKING) + F2/F3/F5 |
| `391c4ee09e` | 2026-09-28 | docs(optimization): SpecKit-004 + Superpowers analysis Revision 2 -- exhaustive delta since Revision 1 |
| `bd9ff472e9` | 2026-09-28 | fix(T043): orphan git-worktree leak on every early-return path in baseline_replay.sh |
| `c33c1d455c` | 2026-09-28 | fix(fastcycle): T043 baseline_replay.sh determinism-check design fix (race-recovery) |
| `ae9184a796` | 2026-09-28 | cascade: chore(constitution): bump submodule pointer for T036+T038+doc-export-sync (fastcycle US1) |
| `8a425209c6` | 2026-09-28 | chore(docs): §11.4.65/§11.4.73 four-format doc-export sync (stale companion docs regenerated) |
| `2ed3489fb9` | 2026-09-28 | feat(fastcycle): T038 transcript_ingest.py + T020 RED test complete (credential-safe, GO) |
| `ba51e21bd0` | 2026-09-28 | feat(fastcycle): T036 dispatch_stamp.sh landed + GO after 2-round review |
| `50f9ba8ef1` | 2026-09-28 | cascade: docs(fastcycle): T036 missing RED test authored (genuine spec gap closed) + implementation dispatched; T046 fix pass independently re-verified, round-2 review dispatched |
| `0c4fbb745c` | 2026-09-28 | cascade: feat(fastcycle): T039 anchor_citations.py + T034 review_record.py -- both GO after 2nd Opus-xhigh review |
| `7c2e1d5ccf` | 2026-09-28 | cascade: feat(fastcycle): T028 fc_timer.sh + T041 cycle_report.py -- both independently re-verified GO |
| `7871f2c24f` | 2026-09-28 | cascade: feat(fastcycle): SpecKit-004 T023 RED test cycle_report.py (completes cycle_report fixture set; missing_record/empty_window fixtures landed incidentally in the prior commit due to concurrent subagent writes, harmless orphans until this commit, now referenced) |
| `005c8a1f05` | 2026-09-28 | cascade: feat(fastcycle): SpecKit-004 Phase 3 US1 RED tests T016-T022, T024, T026 (T015/T023/T025 in flight) |
| `7ce30dc175` | 2026-09-28 | cascade: chore(constitution): bump submodule pointer for SpecKit-004 Foundational batch |
| `b72361bfe3` | 2026-09-28 | feat(fastcycle): land SpecKit-004 Foundational batch (T014 GO after 3 rounds) |
| `c380a441ca` | 2026-09-27 | docs(optimization): add exhaustive SpecKit-004 + Superpowers development-cycle analysis |
| `317cf4352c` | 2026-09-27 | Auto-commit 1790522225222 |
| `a7d6a7adde` | 2026-09-27 | feat(multitrack): survive cron/session-scope teardown for backgrounded daemons (ATM-1041) |
| `488d213cf9` | 2026-09-26 | fix(anchors): constitution_generate N-1/N-2/N-5 deferred minors |
| `0ff780dc4e` | 2026-09-26 | docs(constitution-yaml): regenerate non-deterministic .docx/.pdf sibling exports for constitution/groups/*.md |
| `c7590ead63` | 2026-09-26 | fix(constitution-yaml): final whole-branch review fixes — C-1 CRITICAL + I-1..I-6 IMPORTANT |
| `647f755353` | 2026-09-26 | docs(constitution-yaml): §11.4.65/§11.4.74 sibling-parity exports for constitution/groups/*.md |
| `2d8661414d` | 2026-09-26 | feat(constitution-yaml): T027 live reorganization output — 283 anchors, 12 groups + generated YAML index |
| `77de34a413` | 2026-09-26 | fix(constitution-yaml): T024 review remediation — wiring-gap checker CRITICAL fix + link-checker IMPORTANT fix + T026 gate script |
| `490618575f` | 2026-09-26 | feat(constitution-yaml): US4 link-checker (T021+T022) + FR-010 docstring (T028) — a genuine over-broad-regex defect found and fixed |
| `7e86b55452` | 2026-09-26 | feat(constitution-yaml): US4 wiring-gap checker — T018+T019 with a genuine performance-architecture redesign |
| `78d9a8646d` | 2026-09-26 | fix(anchors): T013/T014 review remediation — exit-4 reconciliation, field-naming, genuine no-partial-output test |
| `c1ffb227a6` | 2026-09-26 | feat(constitution-yaml): US2 queryable metadata fields — classification/gate/refs (T016-T017) |
| `1807ca7195` | 2026-09-26 | feat(constitution-yaml): US3 check subcommand — determinism + fail-loud + drift detection (T013-T015) |
| `7f67a1126e` | 2026-09-26 | fix(anchors): T010/T011 review finding I-2 — exit codes now match generator-cli.md contract |
| `b9451e2d72` | 2026-09-26 | feat(constitution-yaml): US1 generate subcommand — locate-a-rule (T011b+T012) |
| `5d15d881f8` | 2026-09-26 | feat(anchors): constitution_generate.py generate subcommand (T010+T011) — byte-identical regrouping proven across the full 283-anchor corpus, not just the plan's 10-sample |
| `bef8f96f05` | 2026-09-26 | feat(anchors): wire the __main__ runner to invoke all 20 test functions, including the 4 assign_group-family tests T006/T007 left defined but never invoked (closes T009 — the Phase 2 foundational-phase completeness gap) |
| `f48884c84c` | 2026-09-26 | fix(anchors): assign_group — correct §11.4.186 (documentation-and-export, not multi-track-and-parallelism) and §11.4.189 (testing-and-tdd, not multi-track-and-parallelism) — a non-colliding but semantically-wrong classification the round-1 structural test cannot detect by construction; closed with explicit spot-check assertions instead (fix round 2 on T006/T007) |
| `a423940372` | 2026-09-26 | fix(anchors): assign_group — eliminate the multi-track/git-safety/governance/design-system range collisions for tails 176-191 (real corpus: §11.4.176/§11.4.191 were resolving to the wrong group via list-order accident, not real content) + a structural no-overlap regression test (fix round 1 on T006/T007) |
| `79e467b88d` | 2026-09-26 | feat(anchors): assign_group — complete 12-group taxonomy classifying all real anchor ids with zero unclassified (T006/T007, taxonomy from foundational-phase research pass + any widening needed for the 4th-regression-fix's 26 newly-recognized ids) |
| `a7c22ee65b` | 2026-09-25 | fix(anchors): extract_anchors — recognize genuine 2-component anchor ids via the ### form only (real corpus: 13 anchors incl. §9.2/§12.6/§12.10/§11.4/§7.1), while deliberately keeping bold/bullet forms at their existing 3-component minimum to avoid a phantom anchor from the §1.1 mutation-testing-convention citation (Constitution.md:7305, 276 body citations, zero heading-form definition) (fix round 2 on the same-line-bold regression) |
| `6572384989` | 2026-09-25 | fix(anchors): extract_anchors — recognize the (LETTER+) parenthesized id-suffix form (real corpus: §11.4.184(I)) + prevent a bold-only id's self-citation from truncating a real ###-form anchor's body (real corpus: §11.4.214 was losing its own clauses 1-6 to a misattributed §11.4.202 citation) (fix round 1 on the same-line-bold regression) |
| `959c33a25a` | 2026-09-25 | fix(mechanical): recognize the ^- § bullet form in anchor_census.sh's default opener regex (T008) |
| `87c424a5d1` | 2026-09-25 | fix(anchors): review fix-round 1 — restore minimal-diff scope for the bold-form gate (### §/- § branches unchanged, single shared id pattern), add missing evidence comment for the .LETTER sub-anchor suffix (review findings on c39635f..685edd4, both proven functionally neutral) |
| `685edd4d09` | 2026-09-25 | fix(anchors): extract_anchors — a bullet/bold self-citation to an id already defined via ### stays body text, never opens a phantom duplicate anchor (regression, real corpus: 344->243, matches data-model.md's stated target) |
| `94d8fe72da` | 2026-09-25 | fix(anchors): extract_anchors — bold-form opener check requires whole-line-bold shape, no longer false-matches inline §-citations in body prose (regression, real-corpus crash at Constitution.md:7949) |
| `6c774fb34b` | 2026-09-25 | fix(anchors): extract_anchors — recognize the real §11.4.10.A sub-anchor form (regression, real-corpus crash at Constitution.md:753) |
| `c2afcd8856` | 2026-09-25 | feat(anchors): extract_anchors — three-opener-form parser (T004-T005, TDD RED→GREEN) |
| `c39635fc80` | 2026-09-25 | Merge origin/main (BOB-175/240 workable-items fix, 10c3258) into T001-T003 anchors-tool setup scaffolding (a572767) — disjoint paths, no force-push (§11.4.113) |
| `a5727671c5` | 2026-09-25 | feat(constitution-yaml): Phase 1 setup — tool+test skeleton, PyYAML preflight, test harness (T001-T003) |
| `10c325848f` | 2026-09-25 | fix(workable-items): close BOB-175/240 — location-status override no longer collides with type-status mismatch guard; rebuild binary+fingerprint |
| `3a207983c1` | 2026-09-25 | cascade: docs(constitution): SpecKit constitution v2.1.0 -> v2.2.0 + CodeGraph MCP wrapper swap |
| `57326f3944` | 2026-09-25 | chore(codegraph): retire codegraph_mcp_serve.sh — superseded by pre-existing codegraph_mcp.sh |
| `f8afb98ab0` | 2026-09-25 | Merge origin/main (BOB-191 CM-DANGEROUS-COMBINATION-FAIL-CLOSED gate fix, 265dcec) into the CodeGraph MCP-wiring + heap-ceiling-correction work (8d98f1e) — both branch cleanly from the same 8a5f47a base, no force-push (§11.4.113). |
| `8d98f1e06f` | 2026-09-25 | fix(codegraph): correct heap ceiling to real §12.6 bound + wire CodeGraph as a genuine MCP tool (operator mandate: no artificial caps, indexed space exposed and used by all agents) |
| `25980c1c53` | 2026-09-25 | merge: fast-forward onto origin/main (8a5f47a) before pushing BOB-191 gate fix |
| `265dcecb2b` | 2026-09-25 | fix(gates): CM-DANGEROUS-COMBINATION-FAIL-CLOSED grows an analyser registry so Go/Rust/Ruby/C report UNANALYSED, never a silent clean PASS (§11.4.252, BOB-191 step 1/2) |
| `8a5f47ab2e` | 2026-09-25 | fix(codegraph): heap-budget ceiling is real §12.6 60%-of-total-RAM, not a hardcoded 64 GiB (operator mandate) |
| `c7f38f4661` | 2026-09-25 | docs(§11.4.78/§11.4.275): extend existing anchors with today's forensic evidence — no new anchor minted |
| `941841d3e7` | 2026-09-25 | fix(codegraph): host-adaptive V8 heap budget for bulk index/sync (OOM fix) |
| `b3a73cf5dc` | 2026-09-25 | cascade: chore(constitution): bump submodule pointer to 6d4c2fde67b (codegraph watcher/scope fixes + upstream churn) |
| `6d4c2fde67` | 2026-09-25 | feat(codegraph): fix watcher cold-start race + scope false-positive allowlist |
| `eba38e8938` | 2026-09-23 | fix(gates): CM-DANGEROUS-COMBINATION-FAIL-CLOSED stops flagging fail-CLOSED refuse-shaped guards (BOB-189) |
| `6f6fb555f4` | 2026-09-23 | fix(gates): CM-DANGEROUS-COMBINATION-FAIL-CLOSED closes 2 more coverage gaps (BOB-199/200) |
| `27189667e3` | 2026-09-23 | fix(gates): CM-DANGEROUS-COMBINATION-FAIL-CLOSED closes 3 coverage gaps (BOB-213/214/216) |
| `10aa984c22` | 2026-09-22 | feat(skill-activation): land the host-CLI wrapper + its auto-install seam (§11.4.272 clause G) |
| `34e42f0e53` | 2026-09-22 | fix(gates): resolve CM-GATE-LEDGER-RATCHET FAIL — cite the §11.4.209 gate rename, bump baseline 397->403 |
| `e7ef51cecb` | 2026-09-22 | fix(gates): enable globstar so OD_VISREG_GLOBS's ** patterns recurse as documented |
| `61b0c69156` | 2026-09-19 | Merge origin/main: reconcile with upstream after §11.4.184(I) security-tooling extension |
| `4698c6f317` | 2026-09-19 | feat(11.4.184): extend with HawkScan + OWASP ZAP + gitleaks + Trivy tooling |
| `8935d99434` | 2026-09-17 | Merge origin/main: reconcile with upstream (28 commits, incl. design-toolkit gitlink fix) after a locally-mislabeled but harmless pointer-bump commit |
| `454e331bb7` | 2026-09-17 | docs: capture real layer-4 Superpowers-TUI verification evidence for llmctl-small/vision/moe-fast |
| `f9e99be51e` | 2026-09-15 | amend §11.4.209: Opus-xhigh default reviewer, Fable-xhigh for big/complex (supersedes 2026-07-15) |
| `6bf580511c` | 2026-09-15 | chore: update constitution submodule with nested submodule inheritance pointers committed and pushed |
| `c7064fa28b` | 2026-09-14 | chore: commit CLAUDE.md/AGENTS.md inheritance pointers in all nested submodules |
| `16af2338a5` | 2026-09-14 | Add validation/verification submodules and inheritance wiring |
| `b7c8c23959` | 2026-09-11 | Auto-commit |
| `f9f747acbe` | 2026-09-10 | Auto-commit |
| `933a974e0a` | 2026-09-10 | Auto-commit |
| `573c019055` | 2026-09-08 | docs(11.4.273): propagate clauses (f) and (g) to the carriers, not just the count |
| `bf181e2697` | 2026-09-08 | docs(11.4.273): five more instrument failures, and two mandate clauses they expose |
| `6589523e7e` | 2026-09-08 | test(hooks): stop the FUNCNEST fixtures passing for the wrong reason |
| `f0424566c7` | 2026-09-08 | test(hooks): make the last three guard protections falsifiable (66 -> 70) |
| `2bdc4d74e6` | 2026-09-08 | fix(hooks): close six force-push escape routes + one fail-open in the guard |
| `1f672725c8` | 2026-09-08 | feat(mechanical): extract the hand-run mechanical loops into tested tools (§11.4.274) |
| `2db64ee819` | 2026-09-08 | feat(constitution): §11.4.274 — mechanical work belongs in a script, not an agent's context |
| `0bfe885d2d` | 2026-09-08 | feat(constitution): §11.4.273 — control-needle a census before believing it |
| `71ac437300` | 2026-09-07 | merge: integrate upstream design-toolkit pointer onto multitrack + skill-activation work |
| `b1b4de92d3` | 2026-09-07 | feat(skills): §11.4.272 — dynamic on-demand skill activation, prune by default |
| `1c603a6bda` | 2026-09-07 | fix(multitrack): work on EVERY host — default single track rooted at the project root |
| `cbcf4eebdf` | 2026-09-05 | Auto-commit |
| `2887b42e93` | 2026-09-03 | fix(helix_code): hc_status reported UP services as DOWN — wrong port + wrong scheme |
| `3be10826f3` | 2026-09-02 | Merge remote-tracking branch 'origin/main' |
| `cf17788712` | 2026-09-02 | fix(gates): parse each script under its OWN declared interpreter, not sh -n |
| `f5876a3b70` | 2026-09-01 | chore(codegraph): append version-check event to the CodeGraph ledger |
| `b9096acd98` | 2026-09-01 | fix(submodules): remove orphan design-toolkit gitlink that broke recursive clone |
| `6f24df90b5` | 2026-09-01 | Merge branch 'main' of github.com:HelixDevelopment/HelixConstitution |
| `99d32c32fc` | 2026-09-01 | Auto-commit |
| `f16ea779b8` | 2026-08-31 | Auto-commit |
| `c45dffc539` | 2026-08-31 | Auto-commit |
| `adcf660d43` | 2026-08-31 | Auto-commit |
| `902979027a` | 2026-08-27 | fix(gates): cm_track_branch_label — read the alias field positionally and mutate the alias slot |
| `a09b1eac62` | 2026-08-27 | Merge remote-tracking branch 'origin/main' |
| `0b3300e9f1` | 2026-08-27 | test(gates,BOB-195): pin 18 unpinned quote-machine and AST predicates — 101 -> 144 assertions |
| `9ca2a730a9` | 2026-08-27 | cascade: merge(feature/mistiq-vader): integrate 342 commits into main |
| `e188f79350` | 2026-08-27 | cascade: merge(feature/mistiq-vader): integrate 342 commits into main |
| `903a403372` | 2026-08-26 | cascade: fix(anti-slop): resolve 6 discovered defect classes — anchors, credscan, stale binaries, dangling ids |
| `0dff6267e0` | 2026-08-26 | cascade: fix(anti-slop): resolve 6 discovered defect classes — anchors, credscan, stale binaries, dangling ids |
| `3274506727` | 2026-08-26 | cascade: feat(002): anti-slop-enforcement COMPLETE — 161/162, ratchet 418->397, 4 anchors + 21 gates |
| `baa702abf9` | 2026-08-26 | cascade: feat(002): anti-slop-enforcement COMPLETE — 161/162, ratchet 418->397, 4 anchors + 21 gates |
| `4074fc8ed1` | 2026-08-26 | cascade: feat(002): anti-slop spec — credential seam, harness self-repair, 7 findings |
| `78edaf8f7f` | 2026-08-26 | cascade: feat(002): anti-slop spec — credential-seam sanitisation, 4 scanner findings, T402 false-[x] corrected |
| `16eb1b89d3` | 2026-08-26 | Merge remote-tracking branch 'gitflic/main' |
| `956cde37e4` | 2026-08-26 | cascade: feat(002): anti-slop spec — credential-seam sanitisation + 2 scanner findings |
| `7a5e53ac3d` | 2026-08-25 | fix(BOB-188): rebuild the shipped workable-items binaries, which had drifted six days behind their own source |
| `5979128d45` | 2026-08-25 | fix(workable-items): diff claimed "in sync" while 107 DB rows went uncompared |
| `7f16739a57` | 2026-08-25 | chore(ratchet): advance gate-ledger baseline 419 -> 418 (§11.4.227(A)) |
| `c5c0b52706` | 2026-08-25 | feat(gates): git-aware ledger + canonical-root-clarity gate + §1.1 pairings |
| `71589d5df6` | 2026-08-22 | fix(workable-items): refuse a terminal status that skips its own migration |
| `a5734a30a4` | 2026-08-22 | feat(gates): US2 anti-slop gate set + mutation engine + escape ratchet |
| `9f91284dc8` | 2026-08-21 | feat(gates): FR-010/011/012/018/019/022 — hooks-installed, rule-to-seam binding, first-refusal |
| `eb97d39909` | 2026-08-21 | cascade: feat(002): publish evidence-chain mechanism + 4 gates · 60/162 · F-002-04 filed |
| `86d500bfa4` | 2026-08-21 | feat(gates): four chain/anchor integrity gates + shared control-needle helper |
| `16b67b0a1d` | 2026-08-21 | fix(workable-items,BOB-155): `diff` reported "in sync" having opened ZERO Markdown files |
| `445703b094` | 2026-08-21 | fix(gates,BOB-146): §11.4.252 detector was measuring source TEXT for a parse-tree property |
| `f6cf86ed4b` | 2026-08-20 | feat(gates): CM-HEALTHCHECK-COVERS-SERVED-PORTS — a health check must cover every port its service serves |
| `997d48fe94` | 2026-08-20 | Merge remote-tracking branch 'origin/main' |
| `1e30673d4b` | 2026-08-20 | feat(gates): upstream killpg + mock-pid detection rules so consumers delegate instead of forking (§11.4.177/§11.4.74) |
| `8d017ddec4` | 2026-08-20 | cascade: AI-Curriculum enforcement: wire propagation suite, close 55->0 carrier debt, fix ledger ratchet + T5 fixture, purge fabricated F-n taxonomy |
| `1feef12121` | 2026-08-20 | cascade: governance(§11.4.263): propagate anchor to 4 parent carriers + seed doc-coverage manifests |
| `07c44992ee` | 2026-08-20 | gates(§11.4.239-263): 19 mechanism gates + 19 paired §1.1 mutations + 2 libs |
| `5d49f8cdbe` | 2026-08-20 | §11.4.227(A): register the 3 gates §11.4.263 introduced (OWED-GATE-059..061) |
| `f797f93fe1` | 2026-08-20 | Merge remote-tracking branch 'github/main' |
| `b08fd36f6b` | 2026-08-20 | §11.4.227(A) gate ledger: land 29 engine-driven propagation gates + deferral registry |
| `502586cdac` | 2026-08-19 | anchor(§11.4.263): NEW — process-group signal-safety mandate (BOB-126 forensic anchor) |
| `ee4d751641` | 2026-08-19 | fix(BOB-099): scrub carrier tokens from emulator + force-push + no-verify + no-gpg-sign gates |
| `6ffdc9d426` | 2026-08-19 | fix(workable-items,task-86,BOB-108): wire reconcileRevisionHeader into sync db-to-md (sibling of the export fix) |
| `fab23f07d1` | 2026-08-18 | test(workable-items,§11.4.209-round2-minor-obs-3): per-terminal-event-type closure-evidence coverage — the reviewer's uncaught mutation |
| `f2ab179e2c` | 2026-08-19 | fix(credential-scan): ellipsis-terminated placeholder must require a separator |
| `dd3b8884ea` | 2026-08-18 | chore(submodules): bump docs_chain to 8e0abe0 — fix sync/verify disagreement (task #80) |
| `3c91355178` | 2026-08-19 | Merge remote-tracking branch 'gitflic/main' |
| `2b66c7a8c8` | 2026-08-19 | cascade: SpecKit Constitution v2.1.0 — bind AI-curriculum corpus + upstream anchors 11.4.239-262 |
| `f2342020e2` | 2026-08-18 | chore(docs_chain): bump submodule pointer — untrack pre-existing binary (Task #44) |
| `497c0b1f36` | 2026-08-18 | fix(workable-items,task-54): scope unresolvableClosureEvidence to closure events only |
| `774ac57c59` | 2026-08-18 | fix(submodules,task-72): re-point docs_chain to pushed 8ccf505 (was unpushable beade06) |
| `4a178676a0` | 2026-08-18 | fix(workable-items,export): stop `export` regressing §11.4.44 Revision counters below committed values |
| `d79755a178` | 2026-08-18 | fix(anchors): record §11.4.140/141 collision RESOLVED 2026-08-15 in GEMINI.md Status summary |
| `9d9c983b24` | 2026-08-18 | fix(anchors): record §11.4.140/141 collision RESOLVED 2026-08-15 in QWEN.md Status summary |
| `a3655faf92` | 2026-08-18 | fix(anchors): record §11.4.140/141 collision RESOLVED 2026-08-15 in AGENTS.md Status summary |
| `80215c94b3` | 2026-08-18 | fix(anchors): record §11.4.140/141 collision RESOLVED 2026-08-15 in CLAUDE.md Status summary |
| `47744dade4` | 2026-08-18 | fix(anchors): record §11.4.140/141 collision RESOLVED 2026-08-15 in Constitution.md Status summary |
| `53853dd232` | 2026-08-18 | chore(submodules): pin docs_chain to helixcode-v1.1.0 (1bf67f9) + .gitignore build artifact + remove orphaned design-toolkit/ copy |

## Verification

Every figure above is reproducible with:

```bash
git rev-parse helixconstitution-v69^{commit}
git log --oneline helixconstitution-v68..helixconstitution-v69 | wc -l
git diff --shortstat helixconstitution-v68..helixconstitution-v69
python3 scripts/release/release_changelog.py . helixconstitution-v69 --print | diff - docs/changelogs/helixconstitution-v69.md
```
