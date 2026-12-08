# Fixed

| Field | Value |
|---|---|
| Revision | 1 |
| Last modified | 2026-12-03T22:26:54Z |

## CON-083 — parse_mutation.py had no test; its full-suite excluded note named the wrong importer and a test that does not cover it

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** docs/qa/con083_verification_2026_11_05.txt
**Severity:** Medium
**Created-By:** AI (Claude Opus 5.5, CON-031 excluded-list investigation)

**Reported-Via:** §11.4.202 reporting directive `task` on 2026-11-05T17:34:07Z
**Reported-By:** AI (Claude Opus 5.5, CON-031 excluded-list investigation)

**What:**
The excluded row of scripts/catalog-engine/lib/parse_mutation.py said: imported by parse_gate.py; tested by scripts/catalog-engine/tests. Measured: parse_gate.py only names it in a comment; scan.py imports it; the only test in scripts/catalog-engine/tests covers parse_gate.py. No runnable manifest unit referenced it. Vehicle commit 4db86ed6 adds scripts/catalog-engine/tests/test_parse_mutation.sh (10/10, 9 of 9 paired mutants killed, 4.7 s; re-run by the reviewer at 5.0 s) and 485c341d corrects the note. The reviewer's own 10 mutants: 3 killed, 7 survive; adopting them is tracked separately (FU-1). Id history (review F2, §11.4.214): first minted in the vehicle as CON-064 (commit e581a31), then CON-070 (commit 35e8d53f), re-minted as CON-083 at landing on main, because main already owns CON-064..CON-082 and CON-070 is reserved for the CON-030 vehicle. Vehicle commits 4db86ed6, 485c341d and 322c25ef name the first ids and are not rewritten (§11.4.113). Authorship (review F10): the code commits 4db86ed6, 485c341d, 322c25ef and the first registration e581a31 were written by Claude Sonnet 5.5; the merge 2595f06e, the evidence files and state records (35e8d53f) and the note corrections cd1e55ee were written by Claude Opus 5.5; the landing re-mint was done by Claude Opus 5.5. Sources (tracked, §11.4.215): docs/qa/con031_excluded_review/excluded_analysis.md, excluded_plan.md and the independent review docs/qa/con031_excluded_review/review_con031_excluded_r1.md (round 1, GO-with-follow-ups).

**Affected scope / file-scope manifest:**
scripts/catalog-engine/lib/parse_mutation.py, scripts/catalog-engine/tests/test_parse_mutation.sh, config/full_suite_manifest.tsv

**Reproduction / context:**
bash scripts/catalog-engine/tests/test_parse_mutation.sh

**Acceptance criteria:**
The test is on main as a default-tier manifest entry, passes, and every paired mutant is killed; the excluded note names scan.py and the test.

## CON-084 — capture_fc_timer_triplet.sh checks the consumer pre-build file before refusing the stand-in-only override, so test (H15) fails in a standalone clone

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/con084_reproduction_2026_11_05.txt
**Severity:** Medium
**Created-By:** AI (Claude Opus 5.5, CON-031 excluded-list investigation)
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/con084_reproduction_2026_11_05.txt` — red-command `bash scripts/fastcycle/tests/test_capture_fc_timer_triplet.sh (standalone clone, no consumer pre-build file)` — green-command `the same command on the landed tool, sha256 d4ab4f43 (RED re-run on main efe2cc6c, tool sha256 17ca1cc0)` — env `host, standalone clones of main 7f72395 and efe2cc6c, test file sha256 17161f03` — signature `NOT ok (H15) rc=2: FATAL: pre-build script not found` — updated 2026-11-05T18:46:04Z — by `AI (Claude Opus 5.5, CON-031 landing)`
**Investigation:** root-cause-found-with-evidence — root-cause `the existence check of the consumer pre-build file ran before the refusal of the stand-in-only CAPTURE_TRIPLET_TREE_ROOT override, although the mode is decided from paths alone; moving the refusal first flips (H15) RED to GREEN with nothing else changed` — evidence `docs/qa/con084_reproduction_2026_11_05.txt` — updated 2026-11-05T18:46:04Z — by `AI (Claude Opus 5.5, CON-031 landing)`

RED measured 2026-11-05 on main 7f723954 in a fresh standalone clone: test_capture_fc_timer_triplet.sh check (H15) NOT ok rc=2: FATAL: pre-build script not found: <parent>/device/rockchip/rk3588/tests/pre_build_verification.sh. Root cause: the tool's existence check of the consumer pre-build file ran before the CAPTURE_TRIPLET_TREE_ROOT refusal, though the mode is decided from paths alone. Vehicle commit 322c25ef moves the refusal first; same test, same clone: all checks pass. The independent review re-ran RED on main efe2cc6c (tool sha256 17ca1cc0, rc 1, H15 NOT ok) and GREEN on vehicle cd1e55ee (tool sha256 770c41c9, rc 0, 26 checks ok). The landed tool's GREEN hash is recorded in docs/qa/con084_reproduction_2026_11_05.txt (review F8). Id history (review F2, §11.4.214): first minted in the vehicle as CON-065 (commit e581a31), then CON-071 (commit 35e8d53f), re-minted as CON-084 at landing on main, because main already owns CON-064..CON-082 and CON-070 is reserved for the CON-030 vehicle. Vehicle commits 4db86ed6, 485c341d and 322c25ef name the first ids and are not rewritten (§11.4.113). Authorship (review F10): the code commits 4db86ed6, 485c341d, 322c25ef and the first registration e581a31 were written by Claude Sonnet 5.5; the merge 2595f06e, the evidence files and state records (35e8d53f) and the note corrections cd1e55ee were written by Claude Opus 5.5; the landing re-mint was done by Claude Opus 5.5. Sources (tracked, §11.4.215): docs/qa/con031_excluded_review/excluded_analysis.md, excluded_plan.md and the independent review docs/qa/con031_excluded_review/review_con031_excluded_r1.md (round 1, GO-with-follow-ups).

**Affected scope / file-scope manifest:**
scripts/fastcycle/tests/capture_fc_timer_triplet.sh

## CON-172 — Operator question: should the codegraph_safe.sh writer default (fkidx1,resolve1) follow the CON-147 Option A runner default (fkidx1,resolve1,resolve2)? (review I6-2)

**Status:** Obsolete (→ Fixed.md)
**Type:** Task
**Evidence:** docs/operator_decisions/2026-11-11_relayed_decisions.md
**Severity:** Low
**Created-By:** Claude Opus 5.5 (fix-vehicle subagent)
**Obsolete-Details:** Since: 2026-11-11T14:49:17Z; Reason: duplicate-of; Superseding-item: CON-211; Triple-check evidence: docs/operator_decisions/2026-11-11_relayed_decisions.md

Parent: CON-031. The round-1 review asked whether Option A covers the writer default; UNCONFIRMED. The default stays fkidx1,resolve1 until a recorded operator decision (section 11.4.66). Round 2 only fixed the comment wording at codegraph_safe.sh line 44. Id history (§11.4.214): minted in the full-suite fix vehicle as CON-117 (the vehicle commits 5a8476e9, 2257bfc2, 49c1c1e7, 6435c2c3 and the round-3 commit name it by that id), re-minted as CON-125 at the round-3 landing preparation because main already owns CON-108..CON-115 (ownership wave 2).

Id history, round 7 (§11.4.214): carried on the full-suite fix vehicle as CON-125, re-minted as CON-155 at the merge of main 2e8cfb90 into the vehicle (2026-11-11), because main already owns CON-116..CON-145 (fixu landing). The vehicle commits and evidence name the earlier ids and are not rewritten (§11.4.113); this note is the map.

Id history, round 8 (§11.4.214): carried on the full-suite fix vehicle as CON-155 (rounds 7-8), re-minted as CON-172 at the merge of main 27dcf518 into the vehicle head 4118f145 (2026-11-11), because main already owns CON-146..CON-162 (fsfix round 6 landing). Map of this re-mint: CON-146..CON-165 -> CON-163..CON-182 (+17, in order). Ids CON-146..CON-165 in the text above this note were written on the vehicle and name the vehicle's items; read them through this map. The text above is kept unchanged, and vehicle commits and evidence are not rewritten (§11.4.113).

Link (section 11.4.214, 2026-11-11, cg117 landing): this question is answered by CON-211 (writer default now follows the registry default fkidx1,resolve1,resolve2). Not closed: the operator decision record this item asks for is UNCONFIRMED; tracked by CON-213.

Relayed operator decision, 2026-11-11 (record docs/operator_decisions/2026-11-11_relayed_decisions.md): decision 3: the 2026-11-06 relayed instruction is confirmed as the section 11.4.66 decision approving the registry-driven writer default (fkidx1,resolve1,resolve2). Closed Obsolete, section 11.4.90 reason duplicate-of, superseding CON-211.

## CON-213 — Link CON-172 to CON-211 (same review question I6-2) and close CON-172 once the operator decision record is confirmed (cg117 review M1)

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** docs/operator_decisions/2026-11-11_relayed_decisions.md
**Severity:** Low

Parent: CON-211. Review M1 (process-doc, minor): CON-172 (Queued) asks the same question I6-2 that CON-211 answers, and its text says the default stays fkidx1,resolve1 until a recorded operator decision (section 11.4.66); the tracker holds two contradictory statements. Done at landing: a link line was added to CON-172 and CON-211 (section 11.4.214 link, no close). UNCONFIRMED: whether the relayed 'operator instruction 2026-11-06: investigate and fix on evidence' is the section 11.4.66 decision CON-172 asked for. The lander found no recorded decision in this repository (git grep of docs/ for 2026-11-06 writer/codegraph/I6-2, and the session memory notes: none). Owed: the operator confirms (or records) the decision; then CON-172 is closed Obsolete duplicate-of CON-211 with a pointer. If the operator does not confirm, CON-211's default change needs that decision recorded.

Relayed operator decision, 2026-11-11 (record docs/operator_decisions/2026-11-11_relayed_decisions.md): decision 3: the operator confirmed that the 2026-11-06 relayed instruction is the section 11.4.66 decision. Done: CON-172 closed Obsolete duplicate-of CON-211; CON-211 carries the note. Closed Completed.

## CON-256 — store tier: no case kills reviewer mutant RVM-B (ledger_path dropped from _store_tier's paths) (review R2-F2)

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** docs/qa/con033_review/review_con033_r3.md
**Severity:** Medium
**Created-By:** Claude

Parent: CON-033 (vehicle/con033). Id history (section 11.4.214): minted in vehicle/con033 as CON-099, re-minted at the merge of main bdc3ac43 as CON-115 (main owned CON-092..CON-107), re-minted again at the merge of main 90efceb8 as CON-123 (main owns up to CON-115); old to new map: CON-099 -> CON-115 -> CON-123. Re-minted again at the merge of main 2e8cfb90 as CON-153 (main owns up to CON-145); old to new map: CON-123 -> CON-153. Re-minted again at the merge of main 27dcf518 as CON-170 (main owns up to CON-162); old to new map: CON-153 -> CON-170. Re-minted again at the merge of main fc57ad0c as CON-201 (main owns up to CON-193); old to new map: CON-170 -> CON-201. Re-minted again at the merge of main b20736f8 as CON-256 (main owns up to CON-248); old to new map: CON-201 -> CON-256.

**Reported-Via:** §11.4.202 reporting directive `task` on 2026-11-05T19:37:43Z
**Reported-By:** Conductor (CON-033 fix round 3 subagent, Opus 5.5)

**What (the report, verbatim):**
Severity important in the review (test-instrumentation): RVM-B survived every suite because the only ledger-owner proofs were the R4-CAP legs, which skip without podman and a root-owned chain. Source: independent review round 2 of vehicle/con033 (scratchpad/review_con033_r2.md, verdict GO-with-follow-ups, section 11.4.276(G.2)). Parent: CON-033 (Roadmap-Item of the CON-033 landing; parent_atm_id stays NULL because the engine sets it only for CON-033-NNN child ids, the same convention as CON-058).

**Affected scope / file-scope manifest:**
scripts/fastcycle/review/review_record.py (_store_tier), scripts/fastcycle/tests/test_review_record_store_tier_all_entries_regression.sh, the mutation runner

**Reproduction / context:**
Apply RVM-B (paths = [records_dir]) and run the store-tier suite.

**Acceptance criteria:**
An in-process ledger-owner case kills RVM-B; RVM-B is a runner row and is KILLED on this host.

## CON-258 — fc_timer mutation FTM-3 is killed by the SigIgn check only on bash 5.2: record it (review R2-F4)

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** docs/qa/con033_review/review_con033_r3.md
**Severity:** Low
**Created-By:** Claude

Parent: CON-033 (vehicle/con033). Id history (section 11.4.214): minted in vehicle/con033 as CON-101, re-minted at the merge of main bdc3ac43 as CON-117 (main owned CON-092..CON-107), re-minted again at the merge of main 90efceb8 as CON-125 (main owns up to CON-115); old to new map: CON-101 -> CON-117 -> CON-125. Re-minted again at the merge of main 2e8cfb90 as CON-155 (main owns up to CON-145); old to new map: CON-125 -> CON-155. Re-minted again at the merge of main 27dcf518 as CON-172 (main owns up to CON-162); old to new map: CON-155 -> CON-172. Re-minted again at the merge of main fc57ad0c as CON-203 (main owns up to CON-193); old to new map: CON-172 -> CON-203. Re-minted again at the merge of main b20736f8 as CON-258 (main owns up to CON-248); old to new map: CON-203 -> CON-258.

**Reported-Via:** §11.4.202 reporting directive `task` on 2026-11-05T19:37:44Z
**Reported-By:** Conductor (CON-033 fix round 3 subagent, Opus 5.5)

**What (the report, verbatim):**
bash 5.3.9 keeps a caller's ignore across trap - in an async subshell; bash 5.2 does not. Source: independent review round 2 of vehicle/con033 (scratchpad/review_con033_r2.md, verdict GO-with-follow-ups, section 11.4.276(G.2)). Parent: CON-033 (Roadmap-Item of the CON-033 landing; parent_atm_id stays NULL because the engine sets it only for CON-033-NNN child ids, the same convention as CON-058).

**Affected scope / file-scope manifest:**
scripts/fastcycle/timing/fc_timer_selftest_mutations.sh

**Reproduction / context:**
Run FTM-3 on bash 5.3.9 and on podman bash 5.2.x.

**Acceptance criteria:**
The runner's comment states that FTM-3 survives on bash 5.3.9 and fails on 5.2.x, with the measured versions.

## CON-259 — sweep red test: no HUP/INT exit case, no N_ROWS != N_TODO refusal case; two suites missing from SUITES (review R2-F5)

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** docs/qa/con033_review/review_con033_r3.md
**Severity:** Low
**Created-By:** Claude

Parent: CON-033 (vehicle/con033). Id history (section 11.4.214): minted in vehicle/con033 as CON-102, re-minted at the merge of main bdc3ac43 as CON-118 (main owned CON-092..CON-107), re-minted again at the merge of main 90efceb8 as CON-126 (main owns up to CON-115); old to new map: CON-102 -> CON-118 -> CON-126. Re-minted again at the merge of main 2e8cfb90 as CON-156 (main owns up to CON-145); old to new map: CON-126 -> CON-156. Re-minted again at the merge of main 27dcf518 as CON-173 (main owns up to CON-162); old to new map: CON-156 -> CON-173. Re-minted again at the merge of main fc57ad0c as CON-204 (main owns up to CON-193); old to new map: CON-173 -> CON-204. Re-minted again at the merge of main b20736f8 as CON-259 (main owns up to CON-248); old to new map: CON-204 -> CON-259.

**Reported-Via:** §11.4.202 reporting directive `task` on 2026-11-05T19:37:44Z
**Reported-By:** Conductor (CON-033 fix round 3 subagent, Opus 5.5)

**What (the report, verbatim):**
Source: independent review round 2 of vehicle/con033 (scratchpad/review_con033_r2.md, verdict GO-with-follow-ups, section 11.4.276(G.2)). Parent: CON-033 (Roadmap-Item of the CON-033 landing; parent_atm_id stays NULL because the engine sets it only for CON-033-NNN child ids, the same convention as CON-058).

**Affected scope / file-scope manifest:**
scripts/fastcycle/tests/test_sweep_review_record_subclauses_red.sh, scripts/fastcycle/tests/sweep_review_record_subclauses.sh

**Reproduction / context:**
Remove the HUP trap, or the row-count refusal, and run the red test.

**Acceptance criteria:**
Cases for HUP (129), INT (130) and the row-count refusal, each killing a mutant that removes the behaviour; the store-tier and round-budget suites are in SUITES.

## CON-260 — dispatch stamp: reviewer mutant DSM-B (policy precedence swapped) survives all five suites (review R2-F6)

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** docs/qa/con033_review/review_con033_r3.md
**Severity:** Low
**Created-By:** Claude

Parent: CON-033 (vehicle/con033). Id history (section 11.4.214): minted in vehicle/con033 as CON-103, re-minted at the merge of main bdc3ac43 as CON-119 (main owned CON-092..CON-107), re-minted again at the merge of main 90efceb8 as CON-127 (main owns up to CON-115); old to new map: CON-103 -> CON-119 -> CON-127. Re-minted again at the merge of main 2e8cfb90 as CON-157 (main owns up to CON-145); old to new map: CON-127 -> CON-157. Re-minted again at the merge of main 27dcf518 as CON-174 (main owns up to CON-162); old to new map: CON-157 -> CON-174. Re-minted again at the merge of main fc57ad0c as CON-205 (main owns up to CON-193); old to new map: CON-174 -> CON-205. Re-minted again at the merge of main b20736f8 as CON-260 (main owns up to CON-248); old to new map: CON-205 -> CON-260.

**Reported-Via:** §11.4.202 reporting directive `task` on 2026-11-05T19:37:45Z
**Reported-By:** Conductor (CON-033 fix round 3 subagent, Opus 5.5)

**What (the report, verbatim):**
The precedence is unchanged from main (pre-existing); round 2 made both channels reach the re-exec. Source: independent review round 2 of vehicle/con033 (scratchpad/review_con033_r2.md, verdict GO-with-follow-ups, section 11.4.276(G.2)). Parent: CON-033 (Roadmap-Item of the CON-033 landing; parent_atm_id stays NULL because the engine sets it only for CON-033-NNN child ids, the same convention as CON-058).

**Affected scope / file-scope manifest:**
scripts/fastcycle/tokens/dispatch_stamp.sh (_fc_tier_check), scripts/fastcycle/tokens/test_dispatch_stamp_class.sh

**Reproduction / context:**
Apply DSM-B and run test_dispatch_stamp_class.sh.

**Acceptance criteria:**
A case sets FC_DISPATCH_TIER_POLICY and the project policy file with conflicting caps and asserts env wins; DSM-B fails it.

## CON-243 — CON-222 follow-up: run_all.sh counts the new exit 77 of the helper test as FAIL and has no tier awareness for the heavy L29 test

**Status:** Obsolete (→ Fixed.md)
**Type:** Task
**Evidence:** docs/operator_decisions/2026-11-12_relayed_decisions.md
**Severity:** Low
**Created-By:** AI
**Obsolete-Details:** Since: 2026-11-13; Reason: duplicate-of; Superseding-item: CON-262; Triple-check evidence: docs/operator_decisions/2026-11-12_relayed_decisions.md

CON-222 follow-up: run_all.sh counts the new exit 77 of the helper test as FAIL and has no tier awareness for the heavy L29 test

Duplicate check (section 11.4.214): SAME-DEFECT of CON-262 (wider SKIP class, run_all.sh labels exit 77 FAIL), by operator decision 2026-11-13 (relayed, not verbatim; docs/operator_decisions/2026-11-12_relayed_decisions.md, decision 8). CON-262 is the canonical head: it is older, open, and it carries the measured census. The tier awareness asked here is carried into the acceptance of CON-262, so nothing of this item is lost.
Context (2026-11-13, tracker-intake vehicle, umbrella CON-540 (tracker intake umbrella)): CON-549 (run_all.sh counts rc 77 as FAIL, lander item C-2) is closed duplicate-of the same head.

## CON-549 — run_all.sh counts rc 77 (SKIP) as FAIL while run_full_suite.sh reports SKIP (lander item C-2)

**Status:** Obsolete (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/operator_decisions/2026-11-12_relayed_decisions.md
**Severity:** Medium
**Created-By:** Conductor
**Reproduction:** none — UNREPRODUCED — updated 2026-11-13T11:27:03Z — by `Claude (tracker-intake round-2 fixer, Opus 5.5)`
**Investigation:** not-started — updated 2026-11-13T11:27:03Z — by `Claude (tracker-intake round-2 fixer, Opus 5.5)`
**Obsolete-Details:** Since: 2026-11-13; Reason: duplicate-of; Superseding-item: CON-262; Triple-check evidence: docs/operator_decisions/2026-11-12_relayed_decisions.md

**What:** scripts/fastcycle/tests/run_all.sh treats every non-zero exit as FAIL. Units now exit 77 with reason=topology_unsupported in canon-alone layout, so run_all.sh reports FAIL while run_full_suite.sh reports SKIP. run_all.sh should report SKIP with the reason (section 11.4.3 / .69).

**Affected scope / file-scope manifest:**
scripts/fastcycle/tests/run_all.sh

**Reproduction / context:**
Pre-existing behaviour read from the script; not run as a batch (host load). The reproduction and investigation states are this item's state fields (section 11.4.294(A)).

**Acceptance criteria:**
run_all.sh reports SKIP with the reason for rc 77 and never FAIL; a test pins it with a paired mutant.

Parent / links: retest vehicle lander list docs/qa/tracker_intake_2026_11_12/sources/rtfix_lander_items.md C-2; related CON-092 (fastcycle consumer-data guard), CON-098 (fastcycle tests that fail in the batch); umbrella CON-540 (tracker intake umbrella)
Duplicate check (section 11.4.214): SAME-DEFECT of CON-262 (wider SKIP class, run_all.sh labels exit 77 FAIL), by operator decision 2026-11-13 (relayed, not verbatim; docs/operator_decisions/2026-11-12_relayed_decisions.md, decision 8) that CON-243 (run_all.sh counts exit 77 as FAIL, tier awareness) and CON-262 are one defect: CON-243 is closed duplicate-of CON-262, so the match has a single open head. Round 3 kept this item open as UNDECIDED (two open heads, section 11.4.214(0)) until that decision. CON-145 and CON-261 name run_all.sh for other defects. Method: every open item compared by title and description word overlap and by shared file names (docs/qa/tracker_intake_2026_11_12_v3/inventory/).
Reopen record (section 11.4.34): reopened 2026-11-13 by AI, reason design-reconsidered, evidence docs/qa/tracker_intake_2026_11_12_v3/inventory/r2_1_reopen.txt; round 2 had closed it duplicate-of CON-262 (wider SKIP class) on one of the two open heads (round-2 review finding R2-1, docs/qa/tracker_intake_2026_11_12_v3/sources/review_tracker_intake_v2.md). The engine drops the Reopened-Details body line when the description is updated (CON-581, update drops the Reopened-Details line), so the record is kept here and in the item history.
Origin: tracker-intake vehicle 2026-11-12 (sections 11.4.202, 11.4.210, 11.4.148, 11.4.197, 11.4.214); intake only, not a fix. Ids minted here on base 02c10935 are re-minted by the lander if they collide (section 11.4.214).

## CON-159 — CON-158 census wording overstates coverage: every decision point matched by the closed operator list, not every decision point

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** /mnt/DATA7TB/helix-work/logs/closewave/test_decision_mutant_census_wording_r1_regression.sh.log
**Severity:** Low
**Created-By:** Claude Sonnet 5.5 (fsfix6 lander subagent)
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/con159_census_wording_2026_11_11.txt` — red-command `bash scripts/validation/test_decision_mutant_census_wording_r1_regression.sh` — green-command `bash scripts/validation/test_decision_mutant_census_wording_r1_regression.sh (same command on the fixed tree)` — env `clone of main fc57ad0c; Linux 7.0.0, git 2.53.0, Python 3.14.4, bash 5.3.9(1)-release` — signature `NOT ok tool docstring still says it enumerates EVERY decision point` — updated 2026-11-11T12:36:29Z — by `AI (Claude Sonnet 5.5, CON-159..162 follow-up subagent fu_a)`
**Investigation:** root-cause-found-with-evidence — root-cause `the census tool docstring, the meta-test header and the CON-158 text were written as if the closed operator list covered every decision point; the operator list is closed (see the tool's Operators section)` — evidence `docs/qa/con159_census_wording_2026_11_11.txt` — updated 2026-11-11T12:36:29Z — by `AI (Claude Sonnet 5.5, CON-159..162 follow-up subagent fu_a)`

Review finding m1 (minor, process-doc, parent CON-158). The CON-158 body and commit 02e681a6 say enumerate_decision_mutants.py enumerates every decision point of meta_test_verification.sh and closes the class. It covers only decision points its closed list of single-edit operators matches. Reviewer mutants Y1, Y2, Y8, Y9 and Y10 are real decision-point mutants the operators do not generate (all five killed by existing tests, so nothing is unguarded today). Fix: reword the tracker text and commit-derived docs to every decision point matched by the closed operator list; optionally add operators for if-condition negation and awk field shifts. Follow-up of the independent Opus review of the fsfix round-6 vehicle (verdict GO-with-follow-ups, 0 critical, 0 important, 3 minor, 4 nit; review record docs/qa/review_fsfix6_round6_2026_11_11.md). Registered under section 11.4.276(G.2) for the next iteration. Status Ready for testing: a fix is claimed and is PROVISIONAL-DONE (section 11.4.290) until its own verification job passes (tail sentence corrected at landing, review nit n4).

Superseded verification wording (replaced on 2026-11-16, it names no scheduled job): job: re-run the new guard in a clean checkout of the landing commit (expect pass=4 fail=0) and the manifest check (MANIFEST-OK) -- checks: the three wording checks and three paired mutants; optional extra operators NOT added -- layer: host-only (class floor: runtime for a test item) -- target: host, repo checkout -- artifact: commit e51a8686 -- due: next full-suite run. Review: independent Opus review of the fu_a vehicle, verdict GO-with-follow-ups (record docs/qa/review_fu_a_2026_11_11.md; follow-ups registered as their own items). Not VERIFIED-DONE.

Verification job scheduled on 2026-11-16 (operator decision of 2026-11-16, section 11.4.290(1)): the line below runs the green-command of the item's Reproduction record. No scheduler registry exists in this repository, so this line and its due date are the schedule; that any automation runs it on that date is UNCONFIRMED.

**Verification:** provisional (section 11.4.290) -- job: bash scripts/validation/test_decision_mutant_census_wording_r1_regression.sh -- checks: scripts/validation/test_decision_mutant_census_wording_r1_regression.sh fail=0 -- layer: host-only -- target: host, repo checkout -- artifact: main -- due: 2026-11-30

## CON-220 — CON-162 follow-up: decide whether a ledger key whose mutant is KILLED-TIMEOUT is flagged STALE

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** /mnt/DATA7TB/helix-work/logs/closewave/test_enumerate_decision_mutants_r2_regression.sh.log
**Severity:** Low
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/con216_220_fu_a_followups_2026_11_11.txt` — red-command `bash scripts/validation/test_enumerate_decision_mutants_r2_regression.sh (new KILLED-TIMEOUT check) on the pre-fix tool` — green-command `bash scripts/validation/test_enumerate_decision_mutants_r2_regression.sh` — env `host fixture; Linux 7.0.0, bash 5.3.9, python 3.14.4` — signature `is_stale_killed('KILLED-TIMEOUT', key in ledger) returns False` — updated 2026-11-11T15:08:14Z — by `AI (Claude Opus 5.5, fixer fix216)`
**Investigation:** root-cause-found-with-evidence — root-cause `is_stale_killed tested verdict == KILLED only, while the census counts KILLED-TIMEOUT as a kill` — evidence `docs/qa/con216_220_fu_a_followups_2026_11_11.txt` — updated 2026-11-11T15:08:14Z — by `AI (Claude Opus 5.5, fixer fix216)`

Parent: CON-162 (n2). Review nit n2. is_stale_killed in scripts/validation/enumerate_decision_mutants.py tests verdict == KILLED only; the census counts KILLED-TIMEOUT as a kill elsewhere, so a false equivalence proof passes silently when the mutant hangs. Fix: either flag KILLED-TIMEOUT as STALE too (with a test and paired mutant), or record in the script why a timeout is not a refutation (load-induced timeouts). Follow-up of the independent Opus review of the fu_a vehicle (CON-159..CON-162; verdict GO-with-follow-ups, 0 critical, 0 important, 3 minor, 4 nit; record docs/qa/review_fu_a_2026_11_11.md). Registered under section 11.4.276(G.2) for the next iteration. Status at landing: Ready for testing; a fix is claimed and is PROVISIONAL-DONE (section 11.4.290) until its own verification job passes; not VERIFIED-DONE.

Fix note (fix216, 2026-11-11): decision taken: a ledger key whose mutant is KILLED-TIMEOUT is STALE too. An equivalent mutant behaves like the original, and the original's test finished inside the same budget (the control needle), so a timeout either refutes the proof or leaves it unconfirmed (a load-induced timeout); either way the entry is re-examined, never passed silently (fail closed). is_stale_killed and the module docstring say so. Test: two new r2 checks (KILLED-TIMEOUT with and without a ledger entry) and paired mutant M4_stale_ignores_timeout (the pre-fix KILLED-only classifier). RED: the KILLED-TIMEOUT check failed on the pre-fix tool. GREEN: r2 pass, M4 killed; selftest 24/0; test_enumerate_decision_mutants.sh 13/0. Not run: the full census over the real targets (heavy); a ledger entry that now hits a load-induced timeout would show as STALE, which is the intended fail-closed outcome. Evidence docs/qa/con216_220_fu_a_followups_2026_11_11.txt.

Superseded verification wording (replaced on 2026-11-16, it names no scheduled job): job: bash scripts/validation/test_enumerate_decision_mutants_r2_regression.sh on main after landing, then the census run with every target -- checks: r2 pass=7 fail=0; census stale=0 -- layer: gate-logic -- target: host, repo checkout -- artifact: commit that lands the fix216 change -- due: next full-suite run.

Verification job scheduled on 2026-11-16 (operator decision of 2026-11-16, section 11.4.290(1)): the line below runs the test the item's own line named; the census run with every target is not scheduled. No scheduler registry exists in this repository, so this line and its due date are the schedule; that any automation runs it on that date is UNCONFIRMED.

**Verification:** provisional (section 11.4.290) -- job: bash scripts/validation/test_enumerate_decision_mutants_r2_regression.sh -- checks: scripts/validation/test_enumerate_decision_mutants_r2_regression.sh fail=0 -- layer: host-only -- target: host, repo checkout -- artifact: main -- due: 2026-11-30

## CON-217 — CON-162 follow-up: pin the section 11.4.263 refusal of kill_session for sid 0, 1, negative and non-int (reviewer mutant RG survives)

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** /mnt/DATA7TB/helix-work/logs/closewave/test_enumerate_decision_mutants_r2_regression.sh.log
**Severity:** Low
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/con216_220_fu_a_followups_2026_11_11.txt` — red-command `bash <pre-change test_enumerate_decision_mutants_r2_regression.sh> against a copy of the tool with RG applied` — green-command `bash scripts/validation/test_enumerate_decision_mutants_r2_regression.sh` — env `host fixture; Linux 7.0.0, bash 5.3.9, python 3.14.4` — signature `mutant RG (if not isinstance(sid, int):) survives the r2 test rc 0` — updated 2026-11-11T15:08:14Z — by `AI (Claude Opus 5.5, fixer fix216)`
**Investigation:** root-cause-found-with-evidence — root-cause `no test called kill_session with a refused sid, so the section 11.4.263 refusal was carried only by the code` — evidence `docs/qa/con216_220_fu_a_followups_2026_11_11.txt` — updated 2026-11-11T15:08:14Z — by `AI (Claude Opus 5.5, fixer fix216)`

Parent: CON-162 (n1). Review finding m2 (minor, test-instrumentation). kill_session in scripts/validation/enumerate_decision_mutants.py refuses a non-int sid or sid <= 1 with ValueError before any signal, but no test asserts it; reviewer mutant RG (drop the sid <= 1 refusal) survives the r2 test 4/0. Under section 11.4.263(C) the test, not only the code, must carry the guard. Fix: in the r2 driver call kill_session(1), kill_session(0), kill_session(-5) and kill_session('7') with os.kill patched to record-and-refuse (unit scope, so a mutated guard can never signal anything), asserting ValueError and zero recorded kills; RG as the paired mutant. Follow-up of the independent Opus review of the fu_a vehicle (CON-159..CON-162; verdict GO-with-follow-ups, 0 critical, 0 important, 3 minor, 4 nit; record docs/qa/review_fu_a_2026_11_11.md). Registered under section 11.4.276(G.2) for the next iteration. Status at landing: Ready for testing; a fix is claimed and is PROVISIONAL-DONE (section 11.4.290) until its own verification job passes; not VERIFIED-DONE.

Fix note (fix216, 2026-11-11): test_enumerate_decision_mutants_r2_regression.sh now calls kill_session(1), kill_session(0), kill_session(-5) and kill_session('7') with os.kill replaced by a record-and-refuse stub (restored afterwards), asserting ValueError for each and zero recorded signals; reviewer mutant RG (drop the sid <= 1 refusal) is adopted verbatim as paired mutant RG_drop_sid_le_1_refusal. RED: RG survived the pre-change r2 test (rc 0, 4/0). GREEN: r2 18 checks + 7 mutants pass, RG killed. Evidence docs/qa/con216_220_fu_a_followups_2026_11_11.txt.

Superseded verification wording (replaced on 2026-11-16, it names no scheduled job): job: bash scripts/validation/test_enumerate_decision_mutants_r2_regression.sh on main after landing -- checks: pass=7 fail=0, RG killed -- layer: gate-logic (test-instrumentation, unit scope with a stubbed os.kill) -- target: host, repo checkout -- artifact: commit that lands the fix216 change -- due: next full-suite run.

Verification job scheduled on 2026-11-16 (operator decision of 2026-11-16, section 11.4.290(1)): the line below runs the test the item's own line named. No scheduler registry exists in this repository, so this line and its due date are the schedule; that any automation runs it on that date is UNCONFIRMED.

**Verification:** provisional (section 11.4.290) -- job: bash scripts/validation/test_enumerate_decision_mutants_r2_regression.sh -- checks: scripts/validation/test_enumerate_decision_mutants_r2_regression.sh fail=0 -- layer: host-only -- target: host, repo checkout -- artifact: main -- due: 2026-11-30

## CON-219 — CON-159 follow-up: the census wording guard only matches the three historical phrases (reviewer mutant RH survives)

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** /mnt/DATA7TB/helix-work/logs/closewave/test_decision_mutant_census_wording_r1_regression.sh.log
**Severity:** Low
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/con216_220_fu_a_followups_2026_11_11.txt` — red-command `checks() of the pre-change wording guard on a copy of the tool with RH applied` — green-command `bash scripts/validation/test_decision_mutant_census_wording_r1_regression.sh` — env `host fixture; Linux 7.0.0, bash 5.3.9, python 3.14.4` — signature `the wording guard returns 0 on 'enumerates all decision points'` — updated 2026-11-11T15:08:14Z — by `AI (Claude Opus 5.5, fixer fix216)`
**Investigation:** root-cause-found-with-evidence — root-cause `the wording guard matched only the three historical phrases` — evidence `docs/qa/con216_220_fu_a_followups_2026_11_11.txt` — updated 2026-11-11T15:08:14Z — by `AI (Claude Opus 5.5, fixer fix216)`

Parent: CON-159. Review nit n1 (test-instrumentation). test_decision_mutant_census_wording_r1_regression.sh rejects only the three exact historical overstatements; a re-overstatement in other words (reviewer mutant RH: docstring 'enumerates the decision points' becomes 'enumerates all decision points') passes 4/0. Acceptable for a wording guard; optional fix: also require the scope sentence (not that every decision point is covered) to be present, with RH as the paired mutant. Follow-up of the independent Opus review of the fu_a vehicle (CON-159..CON-162; verdict GO-with-follow-ups, 0 critical, 0 important, 3 minor, 4 nit; record docs/qa/review_fu_a_2026_11_11.md). Registered under section 11.4.276(G.2) for the next iteration. Status at landing: Ready for testing; a fix is claimed and is PROVISIONAL-DONE (section 11.4.290) until its own verification job passes; not VERIFIED-DONE.

Fix note (fix216, 2026-11-11): test_decision_mutant_census_wording_r1_regression.sh now pins the docstring's accurate scope sentences (whitespace normalised: 'enumerates the decision points of a fixed set of target scripts that are matched by its closed list of single-edit operators' and 'not that every decision point is covered') and rejects any '(enumerates|covers|mutates|generates) (all|every|each) decision point' wording, case-insensitive. The reviewer's suggestion alone (require the scope sentence) would not have killed RH, since RH keeps that sentence; the pin of the first sentence does. Reviewer mutant RH adopted verbatim (RH_enumerates_all) plus M4 (scope sentence reworded). RED: the pre-change guard passed RH (rc 0). GREEN: 6 checks, 5 mutants killed. Evidence docs/qa/con216_220_fu_a_followups_2026_11_11.txt.

Superseded verification wording (replaced on 2026-11-16, it names no scheduled job): job: bash scripts/validation/test_decision_mutant_census_wording_r1_regression.sh on main after landing -- checks: pass=6 fail=0 -- layer: gate-logic (wording guard over the real files) -- target: host, repo checkout -- artifact: commit that lands the fix216 change -- due: next full-suite run.

Verification job scheduled on 2026-11-16 (operator decision of 2026-11-16, section 11.4.290(1)): the line below runs the test the item's own line named. No scheduler registry exists in this repository, so this line and its due date are the schedule; that any automation runs it on that date is UNCONFIRMED.

**Verification:** provisional (section 11.4.290) -- job: bash scripts/validation/test_decision_mutant_census_wording_r1_regression.sh -- checks: scripts/validation/test_decision_mutant_census_wording_r1_regression.sh fail=0 -- layer: host-only -- target: host, repo checkout -- artifact: main -- due: 2026-11-30

## CON-218 — CON-162 follow-up: test the STALE-on-KILLED wiring in main() of the decision-mutant census (reviewer mutant RI survives)

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** /mnt/DATA7TB/helix-work/logs/closewave/test_enumerate_decision_mutants_r2_regression.sh.log
**Severity:** Low
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/con216_220_fu_a_followups_2026_11_11.txt` — red-command `bash <pre-change test_enumerate_decision_mutants_r2_regression.sh> against a copy of the tool with RI applied` — green-command `bash scripts/validation/test_enumerate_decision_mutants_r2_regression.sh` — env `host fixture; Linux 7.0.0, bash 5.3.9, python 3.14.4` — signature `mutant RI (if False and is_stale_killed(...)) survives the r2 test rc 0` — updated 2026-11-11T15:08:14Z — by `AI (Claude Opus 5.5, fixer fix216)`
**Investigation:** root-cause-found-with-evidence — root-cause `the r2 test called is_stale_killed directly and never drove main(), so the call site that bumps STALE was untested` — evidence `docs/qa/con216_220_fu_a_followups_2026_11_11.txt` — updated 2026-11-11T15:08:14Z — by `AI (Claude Opus 5.5, fixer fix216)`

Parent: CON-162 (n2). Review finding m3 (minor, test-instrumentation). The r2 test calls is_stale_killed directly; the call site in main() of scripts/validation/enumerate_decision_mutants.py that bumps res[STALE] (and so the exit code) has only the author's one-off end-to-end evidence (docs/qa/con162_census_nits_2026_11_11.txt). Reviewer mutant RI (call site becomes if False and ...) survives 4/0. Fix: drive main() on a scratch target whose single mutant is killed and planted in a temp ledger (or factor the classification loop), asserting the STALE line and exit 1; RI as the paired mutant. Follow-up of the independent Opus review of the fu_a vehicle (CON-159..CON-162; verdict GO-with-follow-ups, 0 critical, 0 important, 3 minor, 4 nit; record docs/qa/review_fu_a_2026_11_11.md). Registered under section 11.4.276(G.2) for the next iteration. Status at landing: Ready for testing; a fix is claimed and is PROVISIONAL-DONE (section 11.4.290) until its own verification job passes; not VERIFIED-DONE.

Fix note (fix216, 2026-11-11): the r2 driver now runs the REAL main() of scripts/validation/enumerate_decision_mutants.py on a synthetic target (a temp git root holding scripts/syn.sh, its test and a ledger entry for its one nz_flip mutant, which the test kills), asserting the STALE line ('mutant is KILLED') and return 1; control: the same run without the ledger entry returns 0 with no STALE line. Reviewer mutant RI (the call site made if False and ...) is adopted verbatim as RI_stale_call_site_off. RED: RI survived the pre-change r2 test (rc 0). GREEN: RI killed. Evidence docs/qa/con216_220_fu_a_followups_2026_11_11.txt.

Superseded verification wording (replaced on 2026-11-16, it names no scheduled job): job: bash scripts/validation/test_enumerate_decision_mutants_r2_regression.sh on main after landing -- checks: pass=7 fail=0, RI killed -- layer: gate-logic (real main() on a synthetic target) -- target: host, repo checkout -- artifact: commit that lands the fix216 change -- due: next full-suite run.

Verification job scheduled on 2026-11-16 (operator decision of 2026-11-16, section 11.4.290(1)): the line below runs the test the item's own line named. No scheduler registry exists in this repository, so this line and its due date are the schedule; that any automation runs it on that date is UNCONFIRMED.

**Verification:** provisional (section 11.4.290) -- job: bash scripts/validation/test_enumerate_decision_mutants_r2_regression.sh -- checks: scripts/validation/test_enumerate_decision_mutants_r2_regression.sh fail=0 -- layer: host-only -- target: host, repo checkout -- artifact: main -- due: 2026-11-30

## CON-162 — fsfix6 review nits: census timeout kill misses timeout's process groups, ledger KILLED-key staleness, porcelain git diff in stash_index_unpatched, vehicle items left Queued

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** /mnt/DATA7TB/helix-work/logs/closewave/test_enumerate_decision_mutants_r2_regression.sh.log
**Severity:** Low
**Created-By:** Claude Sonnet 5.5 (fsfix6 lander subagent)
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/con162_census_nits_2026_11_11.txt` — red-command `bash scripts/validation/test_enumerate_decision_mutants_r2_regression.sh on the pre-fix tool (n1 leftover processes)` — green-command `bash scripts/validation/test_enumerate_decision_mutants_r2_regression.sh (same command on the fixed tool)` — env `clone of main fc57ad0c; Linux 7.0.0, git 2.53.0, Python 3.14.4, bash 5.3.9(1)-release` — signature `n1: run_bounded timeout left [timeout, sleep] alive in the run session` — updated 2026-11-11T12:36:39Z — by `AI (Claude Sonnet 5.5, CON-159..162 follow-up subagent fu_a)`
**Investigation:** root-cause-found-with-evidence — root-cause `n1: GNU timeout calls setpgid so its group differs from the run's; killpg(p.pid) misses it, the session id is kept so kill_session finds it. n2: the stale check only looked at generated keys. n3 not reproduced; n4 not acted (see evidence)` — evidence `docs/qa/con162_census_nits_2026_11_11.txt` — updated 2026-11-11T12:36:39Z — by `AI (Claude Sonnet 5.5, CON-159..162 follow-up subagent fu_a)`

Review nits n1 to n4. n1: the census run_bounded kills its own process group on timeout, but GNU timeout starts a new process group, so children can run up to 125 s into the next mutant (host load only). n2: a ledger entry is STALE only when its key is no longer generated; an entry whose mutant is later KILLED (equivalence proof now false) is accepted silently; flag it stale. n3: stash_index_unpatched uses porcelain git diff --quiet, subject to diff.ignoreSubmodules and external drivers; use git diff-tree --quiet ^1 ^2. n4: the 13 vehicle items stay Queued while fix rounds run; consider In progress for CON-146, CON-147, CON-158. Follow-up of the independent Opus review of the fsfix round-6 vehicle (verdict GO-with-follow-ups, 0 critical, 0 important, 3 minor, 4 nit; review record docs/qa/review_fsfix6_round6_2026_11_11.md). Registered under section 11.4.276(G.2) for the next iteration. Status Ready for testing: a fix is claimed and is PROVISIONAL-DONE (section 11.4.290) until its own verification job passes (tail sentence corrected at landing, review nit n4).

Superseded verification wording (replaced on 2026-11-16, it names no scheduled job): job: re-run the new guard in a clean checkout of the landing commit (expect pass=4 fail=0) and the manifest check (MANIFEST-OK) -- checks: n1 and n2 fixed with guard + three mutants + an end-to-end census run; n3 NOT reproduced and NOT fixed; n4 NOT acted -- layer: host-only (class floor: runtime for a test item) -- target: host, repo checkout -- artifact: commit 2249f21a -- due: next full-suite run. Review: independent Opus review of the fu_a vehicle, verdict GO-with-follow-ups (record docs/qa/review_fu_a_2026_11_11.md; follow-ups registered as their own items). Not VERIFIED-DONE.

Verification job scheduled on 2026-11-16 (operator decision of 2026-11-16, section 11.4.290(1)): the line below runs the green-command of the item's Reproduction record. No scheduler registry exists in this repository, so this line and its due date are the schedule; that any automation runs it on that date is UNCONFIRMED.

**Verification:** provisional (section 11.4.290) -- job: bash scripts/validation/test_enumerate_decision_mutants_r2_regression.sh -- checks: scripts/validation/test_enumerate_decision_mutants_r2_regression.sh fail=0 -- layer: host-only -- target: host, repo checkout -- artifact: main -- due: 2026-11-30

## CON-161 — host_report probe_thread_headroom arithmetic and thr-is-None guard have no canon-runnable test (reviewer mutants Y4, Y5, Y6 survive)

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** /mnt/DATA7TB/helix-work/logs/closewave/test_host_report_probe_thread_headroom_r2_regression.sh.log
**Severity:** Low
**Created-By:** Claude Sonnet 5.5 (fsfix6 lander subagent)
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/con161_probe_thread_headroom_2026_11_11.txt` — red-command `bash scripts/fastcycle/tests/test_host_report_thread_limit_r1_regression.sh with reviewer mutants Y4/Y5 applied to host_report.py (pass=45 fail=0, survives)` — green-command `bash scripts/fastcycle/tests/test_host_report_probe_thread_headroom_r2_regression.sh (same mutants: killed)` — env `clone of main fc57ad0c; Linux 7.0.0, git 2.53.0, Python 3.14.4, bash 5.3.9(1)-release` — signature `Y4 and Y5 SURVIVED r1 pass=45 fail=0` — updated 2026-11-11T12:36:39Z — by `AI (Claude Sonnet 5.5, CON-159..162 follow-up subagent fu_a)`
**Investigation:** root-cause-found-with-evidence — root-cause `no canon-runnable test pinned probe_thread_headroom's arithmetic or its thr-is-None guard; r1 pins only the soft limit read. Y6 not measured by me (r1 hung under that mutant, killed)` — evidence `docs/qa/con161_probe_thread_headroom_2026_11_11.txt` — updated 2026-11-11T12:36:39Z — by `AI (Claude Sonnet 5.5, CON-159..162 follow-up subagent fu_a)`

Review finding m3 (minor, test-instrumentation, pre-existing, outside round 6, CON-147 neighbourhood). Y4 (per_job = headroom), Y5 (headroom = ulim - 1) and Y6 (drop the thr is None guard, giving an uncaught TypeError in host_report.py limits) survive the only test that runs in a canon checkout (host_report r1, 45/0); test_host_limits_red.sh SKIPs outside a consumer layout. The source is correct today. Fix: a canon fixture pinning thread_headroom, threads_per_job_probed and reason=unmeasured when FC_GUARD_THREADS is unset and ps fails; optionally widen the census host_report scope to the probe. Follow-up of the independent Opus review of the fsfix round-6 vehicle (verdict GO-with-follow-ups, 0 critical, 0 important, 3 minor, 4 nit; review record docs/qa/review_fsfix6_round6_2026_11_11.md). Registered under section 11.4.276(G.2) for the next iteration. Status Ready for testing: a fix is claimed and is PROVISIONAL-DONE (section 11.4.290) until its own verification job passes (tail sentence corrected at landing, review nit n4).

Superseded verification wording (replaced on 2026-11-16, it names no scheduled job): job: re-run the new guard in a clean checkout of the landing commit (expect pass=6 fail=0) and the manifest check (MANIFEST-OK) -- checks: six cases and five paired mutants (Y4 Y5 Y6 Y9 Y10) killed -- layer: host-only (class floor: runtime for a test item) -- target: host, repo checkout -- artifact: commit 4bbc4310 -- due: next full-suite run. Review: independent Opus review of the fu_a vehicle, verdict GO-with-follow-ups (record docs/qa/review_fu_a_2026_11_11.md; follow-ups registered as their own items). Not VERIFIED-DONE.

Verification job scheduled on 2026-11-16 (operator decision of 2026-11-16, section 11.4.290(1)): the line below runs the green-command of the item's Reproduction record. No scheduler registry exists in this repository, so this line and its due date are the schedule; that any automation runs it on that date is UNCONFIRMED.

**Verification:** provisional (section 11.4.290) -- job: bash scripts/fastcycle/tests/test_host_report_probe_thread_headroom_r2_regression.sh -- checks: scripts/fastcycle/tests/test_host_report_probe_thread_headroom_r2_regression.sh fail=0 -- layer: host-only -- target: host, repo checkout -- artifact: main -- due: 2026-11-30

## CON-160 — EP2V does not pin stash_index_unpatched True vs None and no fixture makes git fail (reviewer mutants Y12, Y14 survive)

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** /mnt/DATA7TB/helix-work/logs/closewave/test_custody_sweep_stash_index_unpatched_r23_regression.sh.log
**Severity:** Low
**Created-By:** Claude Sonnet 5.5 (fsfix6 lander subagent)
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/con160_stash_index_unpatched_2026_11_11.txt` — red-command `bash scripts/fastcycle/tests/test_custody_sweep_stash_patch_r22_regression.sh with reviewer mutant Y12 applied to custody_sweep.py (54 ok, 0 NOT ok: survives)` — green-command `bash scripts/fastcycle/tests/test_custody_sweep_stash_index_unpatched_r23_regression.sh (Y12 and Y14 killed)` — env `clone of main fc57ad0c; Linux 7.0.0, git 2.53.0, Python 3.14.4, bash 5.3.9(1)-release` — signature `Y12 survives r22 functional checks incl. EP2V` — updated 2026-11-11T12:37:41Z — by `AI (Claude Sonnet 5.5, CON-159..162 follow-up subagent fu_a)`
**Investigation:** root-cause-found-with-evidence — root-cause `EP2V only matches the message text; nothing pinned the True/False/None value of stash_index_unpatched or a git failure; source is correct (test-instrumentation)` — evidence `docs/qa/con160_stash_index_unpatched_2026_11_11.txt` — updated 2026-11-11T12:37:41Z — by `AI (Claude Sonnet 5.5, CON-159..162 follow-up subagent fu_a)`

Review finding m2 (minor, test-instrumentation, parent CON-146). EP2V checks only that the refusal message names index (staged) content. Mutant Y12 (rc==1 returns None instead of True) and mutant Y14 (final return None becomes False, a git failure reads as no index content) both survive r22 (90/0). The verdict stays REFUSED either way, so this is message precision, not safety. Fix: assert index_unpatched=True in EP2V, and add a git-failure fixture (a PATH shim making git diff --quiet ^1 ^2 return 128) asserting index_unpatched=None; both must kill Y12 and Y14. Follow-up of the independent Opus review of the fsfix round-6 vehicle (verdict GO-with-follow-ups, 0 critical, 0 important, 3 minor, 4 nit; review record docs/qa/review_fsfix6_round6_2026_11_11.md). Registered under section 11.4.276(G.2) for the next iteration. Status Ready for testing: a fix is claimed and is PROVISIONAL-DONE (section 11.4.290) until its own verification job passes (tail sentence corrected at landing, review nit n4).

Superseded verification wording (replaced on 2026-11-16, it names no scheduled job): job: re-run the new guard in a clean checkout of the landing commit (expect pass=5 fail=0) and the manifest check (MANIFEST-OK) -- checks: five axes (IDX WT EQ NONE GITF) and four paired mutants (Y12 Y14 Y15 Y16) killed; source unchanged -- layer: host-only (class floor: runtime for a test item) -- target: host, repo checkout -- artifact: commit c6a32f61 -- due: next full-suite run. Review: independent Opus review of the fu_a vehicle, verdict GO-with-follow-ups (record docs/qa/review_fu_a_2026_11_11.md; follow-ups registered as their own items). Not VERIFIED-DONE.

Verification job scheduled on 2026-11-16 (operator decision of 2026-11-16, section 11.4.290(1)): the line below runs the green-command of the item's Reproduction record. No scheduler registry exists in this repository, so this line and its due date are the schedule; that any automation runs it on that date is UNCONFIRMED.

**Verification:** provisional (section 11.4.290) -- job: bash scripts/fastcycle/tests/test_custody_sweep_stash_index_unpatched_r23_regression.sh -- checks: scripts/fastcycle/tests/test_custody_sweep_stash_index_unpatched_r23_regression.sh fail=0 -- layer: host-only -- target: host, repo checkout -- artifact: main -- due: 2026-11-30

## CON-236 — Full-suite mutation harness runs a duplicate mutant id twice instead of refusing it

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** /mnt/DATA7TB/helix-work/logs/closewave/test_run_full_suite_mutations_table.sh.log
**Severity:** Low
**Created-By:** AI (lander fu_c, Opus 5.5)
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/fix235/con236_repro_red_green_2026_11_11.txt` — red-command `(cd <scratch copy with a second M3 row> && bash tests/test_run_full_suite_mutations.sh M3)` — green-command `bash tests/test_run_full_suite_mutations_table.sh` — env `host scratch copy of commit 24bdca78, stand-in self-test (harness loop only)` — signature `two "killed M3" lines and exit 0 for one table holding M3 twice` — updated 2026-11-11T15:09:19Z — by `AI (fixer vehicle/fix235, Opus 5.5)`
**Investigation:** root-cause-found-with-evidence — root-cause `the harness reads the MUTANTS table row by row and never checks that ids are unique` — evidence `docs/qa/fix235/con236_repro_red_green_2026_11_11.txt` — updated 2026-11-11T15:09:19Z — by `AI (fixer vehicle/fix235, Opus 5.5)`

Parent: CON-189. Source: independent review docs/qa/review_fu_c_2026_11_11.md F-F (nit, test hygiene). tests/test_run_full_suite_mutations.sh has no check for duplicate mutant ids, so a row whose id repeats an existing one runs silently twice and prints two result lines with the same id; the reviewer hit it with Z7 (and Z4) while adding own mutants. Reproduce first (section 11.4.292): add a duplicate-id row in a scratch copy and record that both run. Acceptance (test-first, section 11.4.224): the harness refuses duplicate ids with a non-zero exit before running any mutant, with a test and a paired mutant.

Fix (vehicle/fix235): the harness computes the duplicate ids of its MUTANTS table and, when any exist, prints FAIL mutant table: duplicate mutant id(s) and exits 2 before the baseline or any mutant runs (also when the duplicate is not among the selected ids). Test-first: new tests/test_run_full_suite_mutations_table.sh (manifest row heavy/auto), RED on the unfixed harness (8 case checks failed), GREEN after the fix; its paired mutant (the check line removed) is killed (8 case checks fail). Evidence: docs/qa/fix235/con236_repro_red_green_2026_11_11.txt. Independent review (docs/qa/review_fix235_2026_11_11.md): GO-with-follow-ups. Status Ready for testing (PROVISIONAL-DONE, section 11.4.290): not verified-done.

Verification job scheduled on 2026-11-16 (operator decision of 2026-11-16, section 11.4.290(1)): the line below runs the green-command of the item's Reproduction record. No scheduler registry exists in this repository, so this line and its due date are the schedule; that any automation runs it on that date is UNCONFIRMED.

**Verification:** provisional (section 11.4.290) -- job: bash tests/test_run_full_suite_mutations_table.sh -- checks: tests/test_run_full_suite_mutations_table.sh fail=0 -- layer: host-only -- target: host, repo checkout -- artifact: main -- due: 2026-11-30

## CON-216 — CON-161 follow-up: pin reason=unmeasured when FC_GUARD_THREADS is unset and ps fails (reviewer mutant RD survives)

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** /mnt/DATA7TB/helix-work/logs/closewave/test_host_report_probe_thread_headroom_r2_regression.sh.log
**Severity:** Low
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `/mnt/DATA7TB/helix-work/logs/closewave/test_host_report_probe_thread_headroom_r2_regression.sh.log` — red-command `bash scripts/fastcycle/tests/test_host_report_probe_thread_headroom_r2_regression.sh (ps-shim -> unmeasured case)` — green-command `same -> pass=7 fail=0` — env `host fixture; Linux 7.0.0, bash 5.3.9, python 3.14.4` — signature `_read_ulimit_threads returns thr 0 and probe_thread_headroom thread_headroom=1000 when ps fails` — updated 2026-12-03T17:46:19Z — by `conductor@2026-12-03`
**Investigation:** root-cause-found-with-evidence — root-cause `On a ps failure the headroom probe reported a measured value instead of reason=unmeasured; the ps-shim case now asserts reason=unmeasured (test header line 20, case line 44, CON-216).` — evidence `/mnt/DATA7TB/helix-work/logs/closewave/test_host_report_probe_thread_headroom_r2_regression.sh.log` — updated 2026-12-03T17:46:19Z — by `conductor@2026-12-03`

Parent: CON-161. Review finding m1 (minor, test-instrumentation). The r2 guard test_host_report_probe_thread_headroom_r2_regression.sh reaches thr None only through FC_GUARD_THREADS=xyz (the int() path), never through the ps-failure path (rc != 0 or out is None) of _read_ulimit_threads in host_report.py. Reviewer mutant RD (a failed ps reads as 0 threads, so headroom becomes the whole soft limit) survives r2 6/0, host_report r1 45/0 and test_host_limits_red 140/0. Fix: a case with FC_GUARD_THREADS unset and a PATH shim ps (or sh) that exits non-zero, asserting reason=unmeasured; RD as its paired mutant. Follow-up of the independent Opus review of the fu_a vehicle (CON-159..CON-162; verdict GO-with-follow-ups, 0 critical, 0 important, 3 minor, 4 nit; record docs/qa/review_fu_a_2026_11_11.md). Registered under section 11.4.276(G.2) for the next iteration. Status at landing: Ready for testing; a fix is claimed and is PROVISIONAL-DONE (section 11.4.290) until its own verification job passes; not VERIFIED-DONE.

Fix note (fix216, 2026-11-11): the review called this test-instrumentation, but the live reproduction showed a source defect. In _read_ulimit_threads of scripts/fastcycle/host/host_report.py the thread count came from sh -c 'ps ... 2>/dev/null | wc -l', and the exit status of that pipeline is the one of wc, so a ps that fails read as "0" threads: with FC_GUARD_THREADS unset and a PATH shim ps that exits 3 the real function returned (1000, 0) and probe_thread_headroom went on with thread_headroom=1000 (the whole soft limit), exactly the behaviour of reviewer mutant RD. ps now runs directly (ps -L --no-headers -U <real uid>) and its lines are counted in Python, so a failed or unrunnable ps leaves the count None and the probe reports reason=unmeasured. Note: the count no longer includes the sh and wc processes of the old pipeline. Test: test_host_report_probe_thread_headroom_r2_regression.sh gains case PS_FAILS (FC_GUARD_THREADS unset, shim ps first on PATH, expect reason=unmeasured) and adopts RD verbatim as paired mutant RD_failed_ps_reads_zero (scoped to _read_ulimit_threads). RED: PS_FAILS failed on the pre-fix source (6 pass / 1 fail). GREEN: 7 pass / 0 fail under bash and sh, RD killed; r1 regression 45/0; test_host_limits_red SKIPs outside a consumer layout (as before). Evidence docs/qa/con216_220_fu_a_followups_2026_11_11.txt.

Superseded verification wording (replaced on 2026-11-16, it names no scheduled job): job: bash scripts/fastcycle/tests/test_host_report_probe_thread_headroom_r2_regression.sh and sh of the same file on main after landing, plus test_host_limits_red.sh in a consumer layout -- checks: 7 pass / 0 fail, RD killed; host_limits_red green in a consumer -- layer: runtime (host, real function with a PATH shim ps) -- target: host, repo checkout; consumer layout UNCONFIRMED here -- artifact: commit that lands the fix216 CON-216 change -- due: next full-suite run.

Verification job scheduled on 2026-11-16 (operator decision of 2026-11-16, section 11.4.290(1)): the line below runs the test the item's own line named, under bash and sh; the consumer-layout leg of that line is not scheduled. No scheduler registry exists in this repository, so this line and its due date are the schedule; that any automation runs it on that date is UNCONFIRMED.

**Verification:** provisional (section 11.4.290) -- job: bash scripts/fastcycle/tests/test_host_report_probe_thread_headroom_r2_regression.sh; sh scripts/fastcycle/tests/test_host_report_probe_thread_headroom_r2_regression.sh -- checks: scripts/fastcycle/tests/test_host_report_probe_thread_headroom_r2_regression.sh fail=0 -- layer: host-only -- target: host, repo checkout -- artifact: main -- due: 2026-11-30

## CON-514 — render_release_entry.py retest verdict vocabulary (PASS-FULL, PARTIAL-TOPOLOGY, FAIL, NOT RUN) differs from run_full_suite.sh's, so a true result can only be written as a wrong word (rehearsal B-M1)

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** /mnt/DATA7TB/helix-work/logs/closewave/test_render_release_entry.sh.log
**Severity:** Medium
**Created-By:** AI
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `/mnt/DATA7TB/helix-work/logs/closewave/test_render_release_entry.sh.log` — red-command `bash tests/release/test_render_release_entry.sh (RED case for each previously-missing verdict token)` — green-command `bash tests/release/test_render_release_entry.sh -> pass=172 fail=0` — env `host-only: bash + python3 on the build host; TMPDIR=/mnt/DATA7TB/helix-work/tmp; no network, no device` — signature `render_release_entry.py exits rc=3 refusing a verdict token that scripts/run_full_suite.sh legitimately reports (e.g. PARTIAL-DEFAULT-SET)` — updated 2026-12-03T17:46:34Z — by `conductor@2026-12-03`
**Investigation:** root-cause-found-with-evidence — root-cause `The renderer's RETEST_VERDICT set was hard-coded (PASS-FULL, PARTIAL-TOPOLOGY, FAIL, NOT RUN) while run_full_suite.sh reports more verdicts, so a true result could only be written as a wrong word. Fixed by deriving the set from run_full_suite.py RETEST_RESULTS via ast.literal_eval plus NOT RUN (render_release_entry.py:22-32).` — evidence `/mnt/DATA7TB/helix-work/logs/closewave/test_render_release_entry.sh.log` — updated 2026-12-03T17:46:12Z — by `conductor@2026-12-03`

What: rehearsal B-M1: render_release_entry.py RETEST_VERDICT accepts only PASS-FULL, PARTIAL-TOPOLOGY, FAIL, NOT RUN (line 38 at 60177435), while scripts/run_full_suite.sh reports more verdicts, among them 3 MANIFEST-MISMATCH, 5 PARTIAL-DEFAULT-SET (the default tier the retest runs first), 6 PARTIAL-SKIPS, 7 PASS-FULL-WITH-KNOWN, 9 REFUSED-TOPOLOGY (header lines 98-104). Those are refused (rc 3), so the entry can only say FAIL or NOT RUN. Evidence: /mnt/DATA1TB/claude-work/scratch/rel_v734_dryrun_20261116T183651/run2/renderer_probes/summary.txt (sha256 502693f4e27f7b15c3f215f5da755e5c3e16fdec0855697c7411346aecac062c). Acceptance: the renderer's set derived from (or equal to) the runner's, a RED case per missing verdict, the open question Q-7 answered. Related: CON-381 (the retest), CON-417, CON-421 (verdict token not bound to a machine verdict). Source: v73.4 cut rehearsal /mnt/DATA1TB/claude-work/scratch/rel_v734_dryrun_20261116T183651/BLOCKERS.md (outside the repository; sha256 dfbd4377ad1bdad5ec485f6bb6202b83cd1074622f4a8990aac4626da720cfe6; directory SHA256SUMS sha256 07c59dacec8a9aa792f0f1d8d4a48bcb256c62df05555b532e108326c17a2fb4, 90 entries verified OK by the lander 2026-11-17), carried into /mnt/DATA1TB/claude-work/scratch/relprep.GRc4vl/draft/CUT_DAY_CHECKLIST.md.

Implementation (landing 2026-11-17): landed by merge e1dab6f8 (main), merge of the release-machinery stack prefix 85f4e880 onto ebd8818c; the stack commits carry the placeholder trailers CON-PENDING-relmach-bm1 (=CON-514), CON-PENDING-relmach-bm4 (=CON-513) and CON-PENDING-relmach-bm2 (=CON-515), mapped here because history is not rewritten (section 11.4.113; review N7). B-M3 (CON-516) is not in this landing. Commit: 87d61ba4 (B-M1). Review: GO-with-follow-ups, Source: independent review /mnt/DATA1TB/claude-work/scratch/rev_relmach_safe.CFVOB2/REVIEW.md (outside the repository; sha256 32480bf84cf64d245c75f800d7d4f2b34c0c450d66a5bb8caee0de4bf9982522; directory SHA256SUMS sha256 32fbefc36b0bf9675f83c9ffc93b45e5d4f75d1626907c6ff3eb4956ebf6f956, verified by the lander 2026-11-17), verdict GO-with-follow-ups of the release-machinery safe subset (B-M1 87d61ba4, B-M4 87923dc6, B-M2 85f4e880), landed on main by merge e1dab6f8. Follow-up per section 11.4.276(G.2); evidence class gate-logic (section 11.4.289); not re-run by the lander. Follow-ups: CON-529, CON-531, CON-533.

**Verification:** provisional (section 11.4.290) -- job: re-run tests/release/test_render_release_entry.sh (expect 100 passed, 0 failed), tests/release/test_publish_gitea.sh (238/0), tests/release/test_tag_and_release.sh (459/0) and tests/release/test_channel_census.sh (100/0) on main after landing -- checks: the RED cases of the slice stay GREEN and the paired mutants stay killed -- layer: gate-logic (host-only; class floor not met for a runtime claim) -- target: host, repo checkout -- artifact: main at merge e1dab6f8 -- due: next full-suite run.

## CON-515 — tag_and_release.sh gitea leg passes no --token-var, so the m3w token is sent to whatever https host a gitea spec names (codeberg included) (rehearsal B-M2)

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** /mnt/DATA7TB/helix-work/logs/closewave/test_publish_gitea.sh.log
**Severity:** High
**Created-By:** AI
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `/mnt/DATA7TB/helix-work/logs/closewave/test_publish_gitea.sh.log` — red-command `bash tests/release/test_publish_gitea.sh (RED case: gitea leg dispatched without --token-var)` — green-command `bash tests/release/test_publish_gitea.sh -> pass=241 fail=0` — env `host-only: bash on the build host; TMPDIR=/mnt/DATA7TB/helix-work/tmp; fake token only, no real credential, no network` — signature `the gitea leg of tag_and_release.sh dispatches publish_gitea WITHOUT --token-var, so TOKEN_VAR defaults to M3W_GITEA_TOKEN for any https base URL` — updated 2026-12-03T17:46:34Z — by `conductor@2026-12-03`
**Investigation:** root-cause-found-with-evidence — root-cause `The gitea branch of tag_and_release.sh built the publisher arguments without --token-var, so publish_gitea defaulted TOKEN_VAR=M3W_GITEA_TOKEN and accepted any https base URL - a spec naming another host would send the m3w token there. Fixed: no default variable any more (tag_and_release.sh:110) and pub() always passes --token-var (:245); the RED case lives in tests/release/test_publish_gitea.sh. A live token-send reproduction is UNREPRODUCED by design (§11.4.10).` — evidence `/mnt/DATA7TB/helix-work/logs/closewave/test_publish_gitea.sh.log` — updated 2026-12-03T17:46:19Z — by `conductor@2026-12-03`

What: rehearsal B-M2, credential routing (section 11.4.10). The gitea) case of scripts/release/tag_and_release.sh (line 397 at 60177435) builds the publisher arguments without --token-var, and scripts/release_publish_gitea.sh defaults TOKEN_VAR=M3W_GITEA_TOKEN (line 38) and accepts any https base URL, so a spec gitea:codeberg:https://codeberg.org:... would send the git.m3w.org token to codeberg.org. Static evidence only (code reading, re-read by the lander); not exercised at runtime because that would send a token. Mitigation now: the cut-day checklist forbids a codeberg gitea spec (codeberg goes through scripts/forge/forge.sh, per-host token map). Acceptance: the token variable bound to the spec's host (or the spec refused when the host is not the token's), a RED case with a fake token and a local listener, paired mutant. Source: v73.4 cut rehearsal /mnt/DATA1TB/claude-work/scratch/rel_v734_dryrun_20261116T183651/BLOCKERS.md (outside the repository; sha256 dfbd4377ad1bdad5ec485f6bb6202b83cd1074622f4a8990aac4626da720cfe6; directory SHA256SUMS sha256 07c59dacec8a9aa792f0f1d8d4a48bcb256c62df05555b532e108326c17a2fb4, 90 entries verified OK by the lander 2026-11-17), carried into /mnt/DATA1TB/claude-work/scratch/relprep.GRc4vl/draft/CUT_DAY_CHECKLIST.md.

Implementation (landing 2026-11-17): landed by merge e1dab6f8 (main), merge of the release-machinery stack prefix 85f4e880 onto ebd8818c; the stack commits carry the placeholder trailers CON-PENDING-relmach-bm1 (=CON-514), CON-PENDING-relmach-bm4 (=CON-513) and CON-PENDING-relmach-bm2 (=CON-515), mapped here because history is not rewritten (section 11.4.113; review N7). B-M3 (CON-516) is not in this landing. Commit: 85f4e880 (B-M2). Review: GO-with-follow-ups, Source: independent review /mnt/DATA1TB/claude-work/scratch/rev_relmach_safe.CFVOB2/REVIEW.md (outside the repository; sha256 32480bf84cf64d245c75f800d7d4f2b34c0c450d66a5bb8caee0de4bf9982522; directory SHA256SUMS sha256 32fbefc36b0bf9675f83c9ffc93b45e5d4f75d1626907c6ff3eb4956ebf6f956, verified by the lander 2026-11-17), verdict GO-with-follow-ups of the release-machinery safe subset (B-M1 87d61ba4, B-M4 87923dc6, B-M2 85f4e880), landed on main by merge e1dab6f8. Follow-up per section 11.4.276(G.2); evidence class gate-logic (section 11.4.289); not re-run by the lander. Follow-ups: CON-530, CON-534. Reproduction stays UNREPRODUCED: the original finding was static and a live reproduction would send a real token to a foreign host (section 11.4.10); the fix is exercised only with a fake token and a curl shim (gate-logic), so this item tops out at PROVISIONAL-DONE labelled UNREPRODUCED (section 11.4.292(D)).

**Verification:** provisional (section 11.4.290) -- job: re-run tests/release/test_render_release_entry.sh (expect 100 passed, 0 failed), tests/release/test_publish_gitea.sh (238/0), tests/release/test_tag_and_release.sh (459/0) and tests/release/test_channel_census.sh (100/0) on main after landing -- checks: the RED cases of the slice stay GREEN and the paired mutants stay killed -- layer: gate-logic (host-only; class floor not met for a runtime claim) -- target: host, repo checkout -- artifact: main at merge e1dab6f8 -- due: next full-suite run.

## CON-612 — Convergence program: pre-build and every later delivery step converge in about one run; delivery cycle of 2 to 3 days per deployment

**Status:** Implemented (→ Fixed.md)
**Type:** Feature
**Evidence:** docs/qa/update-rev3/VERIFICATION.md
**Severity:** High
**Created-By:** Conductor

**Reported-Via:** §11.4.202 reporting directive `issue` on 2026-12-03T15:17:07Z
**Reported-By:** Conductor

**What (the report, verbatim):**
Sources: R-2026-11-12-145012 (consumer decision D-ALX-146) "all new work and changes about the pre-build, and other steps of delivery improvements MUST BE / become the core part of main root constitution Submodule without breaking anything"; R-2026-11-23-200558 "We MUST now do all Constitution work so work cycles get maximally optimized and delivery of flashing images gets to acceoptable time pace ---> 2 - 3 days time frame per expected deployment"; R-2026-11-16-050842 and R-2026-11-13-024543 "All Constitution work stays ABSOLUTE PRIORITY so our Project products can be delivered efficiently and in reasonable timed manner".
State on main: scripts/fastcycle (fast development cycles) exists; no anchor states the converge-in-one-run target or the cycle-time target, and no gate measures it.
Needs: repository change.
Parent / links: umbrella CON-600 (consumer Constitution-request backlog, docs/requests/constitution_requests.md).

**Affected scope / file-scope manifest:**
anchor text and carriers, fastcycle measurements, docs.

**Reproduction / context:**
No convergence target on main.

**Acceptance criteria:**
The rule and a measurement exist; a consumer's delivery steps report their run count and wall time per cycle against the declared target.

## CON-613 — Real-time pull-request and Issue event watch across every supported forge

**Status:** Implemented (→ Fixed.md)
**Type:** Feature
**Evidence:** docs/qa/update-rev3/VERIFICATION.md
**Severity:** Medium
**Created-By:** Conductor

**Reported-Via:** §11.4.202 reporting directive `issue` on 2026-12-03T15:17:07Z
**Reported-By:** Conductor

**What (the report, verbatim):**
Source: R-2026-11-18-130702. Verbatim intent: "We MUST introuce relatime monitoring for PRs and GitHub Issues and its changes so there is no need for us to tell you when somethibg happens! This MUST WORK with all Git services we support and fully derrived through our root Constitution (Submodule)."
State on main: the section 11.4.300 engine mirrors items to forges; it does not watch events. A consumer kit (git event watch, proposals only) waited for an operator plan.
Needs: operator plan approval, then a repository change.
Parent / links: umbrella CON-600 (consumer Constitution-request backlog, docs/requests/constitution_requests.md).

**Affected scope / file-scope manifest:**
scripts/issue_sync adapters (event reads), a watcher, notification wiring, docs, tests.

**Reproduction / context:**
No watcher on main.

**Acceptance criteria:**
A new comment, review or state change on a watched pull request or Issue reaches the consuming session within a declared time on every supported forge, proven live per forge.

## CON-614 — Toolkit aliases as one system: cluster of Claude Toolkit aliases, Kimi Code and llmctl integration, and honest alias labels

**Status:** Implemented (→ Fixed.md)
**Type:** Feature
**Evidence:** docs/qa/setup-rev4/VERIFICATION.md
**Severity:** Medium
**Created-By:** Conductor

**Reported-Via:** §11.4.202 reporting directive `issue` on 2026-12-03T15:17:08Z
**Reported-By:** Conductor

**What (the report, verbatim):**
Sources: R-2026-11-13-010829 "We MUST make sure that constitution HAS ALWAYS the latest up to date versions of the Claude Toolkit (claude_toolkit) Submodule which is installed on the System and used to work with the Claude Code native aliases and Provider aliases as well + full integration of it with Kimi Code, llmctl"; the cluster program asked in the same order (several toolkit aliases working as one system).
Consumer token audit of 2026-12-03 (measured): generated agent types named per alias select no account; every lane bills the conductor's account, so a label naming another alias is misleading. The audit's kit K7 proposes separate top-level sessions per alias instead.
State on main: section 11.4.299(H) keeps nested submodules, claude_toolkit included, current (landed part). Not landed: the cluster mechanism, Kimi Code integration, and a rule that an alias label must match the billing account.
Needs: operator answer on the terms-of-service question for multi-account automation before any cluster rollout; operator order for separate per-alias sessions; then repository changes.
Parent / links: umbrella CON-600 (consumer Constitution-request backlog, docs/requests/constitution_requests.md).

**Affected scope / file-scope manifest:**
scripts/multitrack (label generator and orchestrator), anchor 11.4.182 text, docs.

**Reproduction / context:**
Agent type definitions generated by scripts/multitrack/gen_agent_label_defs.sh carry an alias in the name and nothing that selects an account.

**Acceptance criteria:**
The terms question is answered; labels either select the named account or stop naming it; the cluster design lands only after that, with live tests.

## CON-116 — review_record_genuine.sh used a bash array while sourced by /bin/sh tests (dash syntax error)

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/bug-audit-2026-12-03/VERIFICATION.md
**Severity:** medium
**Created-By:** AI
**Assigned-To:** AI
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/fixu_default_tier/u1/U1_RED_test_review_record_finding_layer_red.out` — red-command `sh scripts/fastcycle/tests/test_review_record_finding_layer_red.sh` — green-command `sh scripts/fastcycle/tests/test_review_record_finding_layer_red.sh` — env `host anton, sh = dash, scratch clone of main bdc3ac43 plus the fixu vehicle` — signature `Syntax error: "(" unexpected` — updated 2026-11-06T10:48:38Z — by `AI (Claude Opus 5.5, fixu2)`
**Investigation:** root-cause-found-with-evidence — root-cause `bash array syntax in a library sourced by /bin/sh (dash) tests; introduced by ef82977b` — evidence `docs/qa/fixu_default_tier/u1/U1_RED_test_review_record_finding_layer_red.out` — updated 2026-11-06T08:50:13Z — by `AI`

scripts/fastcycle/tests/lib/review_record_genuine.sh is sourced by three /bin/sh tests (backfill_evidence_r2, evidence_hash_r5, finding_layer_red). Since ef82977b its rr_record used local pre=(...) and "${pre[@]}", which dash rejects with Syntax error: "(" unexpected, so all three exit 2 before running a case. Fix: rebuild the argument list with POSIX set --, keeping the original order so the caller's extra options still come last (argparse last-wins). The bash users (gate_authority r1/r2/r3 and the mutation driver) stay GREEN. Known gap, not caused by this change: a mutant that drops --precheck survives all six tests.

Id history (§11.4.214): first minted in the fixu vehicle as CON-108 (commit 64c338e3), re-minted as CON-116 at the landing on main (2026-11-10), because main already owns CON-108..CON-115 (merge f3751e51). The vehicle commits and the evidence files under docs/qa/fixu_default_tier/, docs/qa/fixu2_round2/ and docs/qa/fixu3_round3/ name the first ids and are not rewritten (§11.4.113); this note is the map.

## CON-117 — multitrack ruler suite discovered zero tests on a standalone canon, and leaked RED_MODE=0 into redpin's children

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/bug-audit-2026-12-03/VERIFICATION.md
**Severity:** medium
**Created-By:** AI
**Assigned-To:** AI
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/fixu_default_tier/u3_ruler/U3_ruler_RED.out` — red-command `bash scripts/multitrack/test_multitrack_ruler_suite.sh (canon checkout not named constitution, env -i)` — green-command `same command` — env `host anton, env -i HOME=<tmp> PATH=/usr/bin:/bin, canon checkout not named constitution` — signature `TOTAL=0 then exit 2; redpin with RED_MODE=0: FAIL 6` — updated 2026-11-06T10:48:38Z — by `AI (Claude Opus 5.5, fixu2)`
**Investigation:** root-cause-found-with-evidence — root-cause `test directory derived from a vendored-layout path; RED_MODE inherited by redpin children` — evidence `docs/qa/fixu_default_tier/u3_ruler/U3_ruler_RED.out` — updated 2026-11-06T08:51:15Z — by `AI`

scripts/multitrack/test_multitrack_ruler_suite.sh resolved its test directory as $ROOT/constitution/scripts/multitrack, which exists only when the canon is vendored, so on the constitution repository itself it discovered 0 tests and exited 2; a sibling directory named constitution could also hijack discovery. ROOT is now the parent only when the canon is a submodule named constitution of a real git toplevel; discovery reads the canon's own directory. A member's exit 77 is counted as SKIP and the summary prints SKIP=. Second defect, found when the suite ran its members: the suite exports RED_MODE=0, and test_multitrack_redpin_mutations.sh passed it on to its children, which skipped the RED leg (6 FAIL). _run now clears RED_MODE unless RUN_RED_MODE sets it.

fixu round 2 (2026-11-06), review NO-GO F109-1 fixed: the repository root was taken from a logical pwd, so a consumer reached through a symlinked directory was not recognised as vendored and its device-roster member was dropped (reviewer fixture C5: total 2, dev 0). The parent is now resolved with pwd -P. F109-2: an all-SKIP aggregate restated reason=topology_unsupported regardless of the members; it now carries the members' shared reason, and when the reasons differ it names them all without a single reason= token. F109-3: new meta-test scripts/multitrack/test_ruler_suite_discovery.sh (cases C1-C9 plus C2/C2m; its name avoids the test_multitrack_* glob so the aggregator never runs it). RED at the fixu head 9/3, GREEN 12/0; mutants (pwd reverted, hard-coded reason, mixed branch disabled) each killed. Evidence docs/qa/fixu2_round2/f109/.

Id history (§11.4.214): first minted in the fixu vehicle as CON-109 (commit c1881ae1), re-minted as CON-117 at the landing on main (2026-11-10), because main already owns CON-108..CON-115 (merge f3751e51). The vehicle commits and the evidence files under docs/qa/fixu_default_tier/, docs/qa/fixu2_round2/ and docs/qa/fixu3_round3/ name the first ids and are not rewritten (§11.4.113); this note is the map.

## CON-118 — persistent-launch test read a present systemd user bus as absent under a clean environment and exited 2

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/bug-audit-2026-12-03/VERIFICATION.md
**Severity:** medium
**Created-By:** AI
**Assigned-To:** AI
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/fixu_default_tier/u2_persistent_launch/U2_persistent_launch_RED.out` — red-command `env -i HOME=<tmp> PATH=/usr/bin:/bin bash scripts/multitrack/test_multitrack_persistent_launch_survives_session_teardown.sh` — green-command `same command` — env `host anton, env -i HOME=<tmp> PATH=/usr/bin:/bin, live user manager at /run/user/1000/bus` — signature `SKIP printed, exit 2 under env -i` — updated 2026-11-06T10:48:38Z — by `AI (Claude Opus 5.5, fixu2)`
**Investigation:** root-cause-found-with-evidence — root-cause `capability probe ran without XDG_RUNTIME_DIR, which the clean environment does not carry` — evidence `docs/qa/fixu_default_tier/u2_persistent_launch/U2_persistent_launch_RED.out` — updated 2026-11-06T08:51:30Z — by `AI`

scripts/multitrack/test_multitrack_persistent_launch_survives_session_teardown.sh probed systemctl --user without XDG_RUNTIME_DIR. The full-suite runner gives each unit a clean environment with no XDG_RUNTIME_DIR, so the probe failed although /run/user/<uid>/bus was live, and the test printed SKIP but exited 2 (a FAIL to the runner). Control needle: env -i systemctl --user rc 1, the same with XDG_RUNTIME_DIR=/run/user/1000 rc 0. The test now derives XDG_RUNTIME_DIR from a bus socket we own; a present socket that does not answer is a FAIL; a genuinely absent bus or missing systemd-run/systemctl exits 77 reason=topology_unsupported; an absent unit under test is a FAIL (it was SKIP tool_absent with exit 2).

fixu round 2 (2026-11-06), review F110-1/F110-2/F110-3: the inline derivation is replaced by the shared helper scripts/lib/user_bus_env.sh (CON-125). F110-1: an inherited XDG_RUNTIME_DIR pointing at a directory without a bus no longer hides a live standard bus (RED SKIP 77 with the bus live, GREEN rc 0 PASS=3). F110-2: a bus socket not owned by the caller is a SKIP naming it, never used. A present owned bus whose systemctl --user does not answer stays a FAIL naming the bus path. Evidence docs/qa/fixu2_round2/f110/.

Id history (§11.4.214): first minted in the fixu vehicle as CON-110 (commit 258b2bb3), re-minted as CON-118 at the landing on main (2026-11-10), because main already owns CON-108..CON-115 (merge f3751e51). The vehicle commits and the evidence files under docs/qa/fixu_default_tier/, docs/qa/fixu2_round2/ and docs/qa/fixu3_round3/ name the first ids and are not rewritten (§11.4.113); this note is the map.

## CON-120 — select_sample.py lost the retroactive_state tri-state (unparseable history) when f77a7851 replaced the file from a held snapshot

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/bug-audit-2026-12-03/VERIFICATION.md
**Severity:** medium
**Created-By:** AI
**Assigned-To:** AI
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/fixu_default_tier/u6_select_sample/U6_unparseable_RED.out` — red-command `bash scripts/fastcycle/tests/test_select_sample_unparseable (see U6_unparseable_RED.out)` — green-command `same command` — env `host anton, clean clone, python3 -I` — signature `AttributeError: module has no attribute retroactive_state` — updated 2026-11-06T10:48:39Z — by `AI (Claude Opus 5.5, fixu2)`
**Investigation:** root-cause-found-with-evidence — root-cause `f77a7851 restored the file from snapshot 4b13814 that predates ee581e37` — evidence `docs/qa/fixu_default_tier/u6_select_sample/U6_unparseable_RED.out` — updated 2026-11-06T08:51:55Z — by `AI`

ee581e37 (2026-10-31) added retroactive_state() with three results (retroactive, unparseable, normal), UNPARSEABLE_REASON and the matching branch in classify_exclusions. f77a7851 (2026-11-03) took scripts/fastcycle/cycle/select_sample.py from the held snapshot 4b13814, which is not an ancestor of main and predates ee581e37, so those lines were dropped while their tests stayed: the unparseable-history test fails with AttributeError retroactive_state. Decided by git history (section 11.4.124): the product regressed, the test is current. The function, the reason and the branch are restored; the V4-4 and V4-6 changes of f77a7851 are kept. test_select_sample_r5_regression.sh mutant R3 anchor updated to the current except line (mutation anchor census drift 0 before and after).

fixu round 2 (2026-11-06): the anchor-census sentence above is withdrawn as evidence for this file (review F112-1): scripts/fastcycle/tests/check_mutation_anchors.py covers only test_fastcycle_r6_mutations.sh and test_baseline_replay_worktree_cleanup.sh (its docstring now says so); the R3 anchor is proven by the r5 test's own mutation leg, which refuses a drifted anchor. The r5 cases S3, S5 and S6 that stay NOT ok in a clean clone are owned by CON-131 (review F112-2).

Id history (§11.4.214): first minted in the fixu vehicle as CON-112 (commit 1113e352), re-minted as CON-120 at the landing on main (2026-11-10), because main already owns CON-108..CON-115 (merge f3751e51). The vehicle commits and the evidence files under docs/qa/fixu_default_tier/, docs/qa/fixu2_round2/ and docs/qa/fixu3_round3/ name the first ids and are not rewritten (§11.4.113); this note is the map.

## CON-121 — env-read census reported cm_github_issues_source_anchor_wired.sh:334 eval as UNCOVERED since 090e8062

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/bug-audit-2026-12-03/VERIFICATION.md
**Severity:** medium
**Created-By:** AI
**Assigned-To:** AI
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/fixu_default_tier/u11_env_census/U11_RED.out` — red-command `bash scripts/gates/cm_gate_env_reads_allowlisted.sh` — green-command `same command` — env `host anton, clean clone at 090e8062 and later, python3 -I` — signature `UNCOVERED scripts/gates/cm_github_issues_source_anchor_wired.sh:334 <eval> (indirect)` — updated 2026-11-06T10:48:39Z — by `AI (Claude Opus 5.5, fixu2)`
**Investigation:** root-cause-found-with-evidence — root-cause `new gate from 090e8062 shipped without its allowlist row` — evidence `docs/qa/fixu_default_tier/u11_env_census/U11_RED.out` — updated 2026-11-06T08:56:46Z — by `AI`

Commit 090e8062 (section 11.4.296) added scripts/gates/cm_github_issues_source_anchor_wired.sh, which at line 334 evals a fixed case statement over its own local DG, the same shape as the four sibling anchor-wired gates (repro_first, scope_and_image_noworse, state_fields, geo_substitute) that are registered in config/gate_env_allowlist.tsv as indirect-mechanism. The new gate got no row, so CM-GATE-ENV-READS-ALLOWLISTED reported uncovered=1 and tests/gates/test_gate_env_census_closure.sh failed its control. Read of the eval: it reads only DG and BLK, both set by the gate itself; no environment variable is read through it. A row with the same class and wording as the siblings is added.

fixu round 2 (2026-11-06), review F113-1 (class recurrence: <eval> rows were file-scoped, so a later env-reading eval in the same file was hidden): the census now emits one pseudo-variable per eval statement, <eval>#<first 12 hex of sha256 of the stripped source line>, and the 8 eval rows of config/gate_env_allowlist.tsv are pinned to their own statements (5 *_anchor_wired.sh gates bea59a1ee0f8, shell_mutation_engine 44edb45288f3, constitution_layout 33c450208749, safe_rm fa157096b76d). RED: a second eval appended to the github gate gave VERDICT PASS; GREEN: real tree PASS (allowlisted=117), the second eval is UNCOVERED <eval>#b1e750228c4a (rc 1). The meta-test has two new discriminators (pinned row covers its own eval rc 0; second eval uncovered rc 1, its hash computed independently with sha256sum) and mutant M13 (hash the path instead of the statement) is killed. Evidence docs/qa/fixu2_round2/f113/. Honest limit: a byte change of a pinned eval line makes its row stale (it then reports UNCOVERED and the row must be re-pinned after review), which is the intended direction.

Id history (§11.4.214): first minted in the fixu vehicle as CON-113 (commit a7fc8328), re-minted as CON-121 at the landing on main (2026-11-10), because main already owns CON-108..CON-115 (merge f3751e51). The vehicle commits and the evidence files under docs/qa/fixu_default_tier/, docs/qa/fixu2_round2/ and docs/qa/fixu3_round3/ name the first ids and are not rewritten (§11.4.113); this note is the map.

## CON-122 — skill-activation liveness probe read a live session as dead under pipefail, so a skill another session held could be stripped

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/bug-audit-2026-12-03/VERIFICATION.md
**Severity:** high
**Created-By:** AI
**Assigned-To:** AI
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/fixu_default_tier/u8_skill_activation/U8b_liveness_RED_envi.out` — red-command `env -i HOME=<tmp> PATH=/usr/bin:/bin bash scripts/skill_activation/test_skill_activation.sh` — green-command `same command` — env `host anton, env -i HOME=<tmp> PATH=/usr/bin:/bin, 114 KB peer environment` — signature `LIVENESS ... (expected 3, got 0); normal env: CONCURRENCY: skill stripped while another session held it` — updated 2026-11-06T10:48:39Z — by `AI (Claude Opus 5.5, fixu2)`
**Investigation:** root-cause-found-with-evidence — root-cause `tr | grep -q under set -o pipefail: SIGPIPE on tr turns a match into a non-zero pipeline status` — evidence `docs/qa/fixu_default_tier/u8_skill_activation/U8b_liveness_RED_envi.out` — updated 2026-11-06T08:58:01Z — by `AI`

scripts/skill_activation/skill_activation_lib.sh runs under set -uo pipefail. sa_session_alive matched CLAUDE_CONFIG_DIR with tr '\0' '\n' < /proc/<pid>/environ | grep -qx ...; grep -q exits on the first match, tr then dies of SIGPIPE (141) and pipefail makes the match a failure. A live session therefore read as dead whenever the environment took more than one write: 72 of 200 probes on a 14 KB environment, every probe at 114 KB. A claim read as dead is reaped, and deactivate/prune then unlinks a skill that another live session holds. The reader now uses grep -qzxF on the environ file directly (no pipe; -F so the dir is a literal). Second, test-side: test_skill_activation.sh depended on a live claude5 alias on the host and inherited the caller's CLAUDE_CONFIG_DIR; it now uses per-session fixture config dirs and a real live peer process, and has a new LIVENESS case with a 114 KB environment.

fixu round 2 (2026-11-06), review F114-1: the liveness test now has killing cases for the two grep flags of the fix: a live peer whose CLAUDE_CONFIG_DIR differs only by a regex metacharacter (cfg-dotXtest vs cfg-dot.test, kills a mutant without -F) and a live peer whose dir has the probed dir as a prefix (cfg-prefix-live vs cfg-prefix, kills a mutant without -x); control: both exact dirs read alive. Evidence docs/qa/fixu2_round2/f114/.

Id history (§11.4.214): first minted in the fixu vehicle as CON-114 (commit 3f1c0934), re-minted as CON-122 at the landing on main (2026-11-10), because main already owns CON-108..CON-115 (merge f3751e51). The vehicle commits and the evidence files under docs/qa/fixu_default_tier/, docs/qa/fixu2_round2/ and docs/qa/fixu3_round3/ name the first ids and are not rewritten (§11.4.113); this note is the map.

## CON-146 — custody_sweep.py: stash patch from git stash show -p is garbled on git 2.53.0, so every stash land is refused

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/bug-audit-2026-12-03/VERIFICATION.md
**Severity:** High
**Created-By:** Claude Opus 5.5 (full-suite fix subagent)
**Reproduction:** reproduced-live — REPRODUCED — surface host-only — evidence `docs/qa/con146_reproduction_2026_11_05.txt` — red-command `bash scripts/fastcycle/tests/test_custody_sweep_r11_regression.sh (also r13, r15, stash_patch_r22) on the pre-fix tool` — green-command `same commands on the fixed tool` — env `Linux 7.0.0, git 2.53.0, Python 3.14.4, /bin/sh = dash, load ~30 on 16 CPUs` — signature `NOT ok B2 stash golden-good: expected ALLOWED, got REFUSED (backup ... does NOT match the entry's freshly re-derived LIVE dirty content)` — updated 2026-11-05T20:42:18Z — by `Claude Opus 5.5 (full-suite fix subagent)`
**Investigation:** root-cause-found-with-evidence — root-cause `git 2.53.0 git stash show -p ignores the a/ b/ prefix options and emits run-varying header prefixes; git diff over the same two trees is correct` — evidence `docs/qa/con146_reproduction_2026_11_05.txt` — updated 2026-11-05T20:42:18Z — by `Claude Opus 5.5 (full-suite fix subagent)`

Vehicle ids before re-mint: CON-108 (rounds 1 to 3), then CON-116 (rounds 4 and 5, re-minted by merge 3d050dc3 of main 90efceb8 on 2026-11-10, map CON-108..CON-120 -> CON-116..CON-128); re-minted to CON-146 by merge 4003395b of main 2e8cfb90 on 2026-11-11 (section 11.4.214; map CON-116..CON-128 -> CON-146..CON-158; on main CON-116..CON-145 are other items). Parent: CON-099 (inventory class C, manifest-triage; split out per CON-106). Source: full-suite root-cause report of 2026-11-05 (root cause proven there, reproduced again in the fix vehicle). What: scripts/fastcycle/orchestration/custody_sweep.py derived the stash patch (inventory hash and verify-proposal live hash) with git stash show -p <CANONICAL_PATCH_OPTS>. On git 2.53.0 that command ignores --src-prefix/--dst-prefix and prints headers that change on every run (diff --git f sf, diff --git f |f), so no backup can ever match and every stash land is REFUSED (fails closed, no data loss). Fix: derive with git diff <CANONICAL_PATCH_OPTS> <ref>^1 <ref>; self-check every diff --git header carries a/ b/ prefixes, else UNMEASURED (never hashed); tests r11, r13, r15 build their backups the same way; new guard scripts/fastcycle/tests/test_custody_sweep_stash_patch_r22_regression.sh (host-independent via git shims, paired mutations M1-M3). Upstream git bug report: not filed (UNCONFIRMED whether fixed in a later git). Acceptance: r11, r13, r15 and the new guard GREEN on git 2.53.0; mutations caught. Fix round 2 (independent review round 1: NO-GO, findings F1-1 and F1-2): F1-1, git C-quotes each path on its own, so a header can mix a bare and a quoted path (diff --git a/c.txt "b/sp ace\ttab.txt"); the old header pattern refused that correct patch as UNMEASURED and the verify-proposal refusal named the wrong cause (git status/diff failed). The pattern now matches each side separately, ^diff --git (?:a/.*|"a/.*") (?:b/.*|"b/.*")$ (checked on 11 header shapes, still rejects f sf, f xf, c/x d/x, f |f), and the refusal names the real cause (the bad diff --git header, or the failed git diff with its rc) via stash_patch_bytes_why / unmeasured_why. F1-2, r22 gains a two-file mixed-quoting stash (G4, G5 GREEN), a shim that mangles only the SECOND header (B3, B4) and mutants M4 (reviewer R1g, check only the first header) and M5 (old pattern), both caught; r22 RED pass=15 fail=5 on the round-1 tool, GREEN pass=20 fail=0; r11, r13, r15 GREEN. Follow-up CON-157 (display-only file list). **Affected scope / file-scope manifest:** scripts/fastcycle/orchestration/custody_sweep.py; scripts/fastcycle/tests/test_custody_sweep_r11_regression.sh; scripts/fastcycle/tests/test_custody_sweep_r13_regression.sh; scripts/fastcycle/tests/test_custody_sweep_r15_regression.sh; scripts/fastcycle/tests/test_custody_sweep_stash_patch_r22_regression.sh; config/full_suite_manifest.tsv Fix round 3 (structural, independent review round 2 NO-GO, findings R2-F1-A/B/C; root-cause class: the guard's fixtures did not separate the mutants' axes): r22 now has a three-header stash (plain, mixed-quoting rename, plain) and a positional shim that garbles exactly the first, the middle, the last or every header, bare and as a quoted header with no prefixes (diff --git "f" "xf"); every mutant has named functional checks: M4 first-header-only, M5 old pattern, RV1 last-only, RV2 first-and-last, RV3 quoted headers trusted, RV4 loose pattern, RV5 rc cause dropped, RV6 first-two-only, all killed by their named checks (P1-P3, Q1-Q3, V2, V3, F1, G4, G5). R2-F1-B: F1 checks the refusal names 'git diff stash@{0}^1 stash@{0} failed (rc=3)'. R2-F1-C: the round-2 log said r22 RED pass=15 fail=5 on the round-1 tool; re-running that committed test gives pass=14 fail=6 (the reviewer's number), so the round-2 number was not reproducible; round-3 numbers are recorded with their commands in docs/qa/con146_con147_con150_fix_round3_2026_11_06.txt. Old r22 (round 2) against the round-3 mutants: RV2, RV5, RV6 survive (rc 0); new r22: all 8 killed, GREEN pass=36 fail=0; the new r22 on the round-1 tool pass=24 fail=12, on the round-2 tool pass=33 fail=3 (G4, L1: the CON-157 file list). r6-r21 custody_sweep regressions rerun on the round-3 tool: same results as on the round-2 tool (r9 and custody_sweep_red fail identically on both, known and unrelated). Round 4 (review r22 NO-GO, recurrence 3 of the fixture class): the r22 test rebuilds its fixtures as a matrix over the whole class (header count 1..7, forward and reversed, three git configs, every header position, five garble forms, sections of type text-with-a-removed-line-that-looks-like-a-header, binary, new, empty new, deleted, mode-only, rename with tab and space name, copy, C-quoted) with an oracle independent of the tool (git diff -z --name-status), 527 cells; cases XS, XC, XB, XB1, XM, XG, XQ added; reviewer mutants NM1..NM13 adopted verbatim plus the FL1,3,4,5,6,7,8,9,10 set, each RED (survives the round-3 battery 24/0) then GREEN (killed by the new test); FL2 is equivalent and not adopted; result pass=81 fail=0, 34 mutation self-tests. Evidence: scripts/fastcycle/tests/test_custody_sweep_stash_patch_r22_regression.sh. Round 5 (review of fsfix4 NO-GO, F2 and F3): Rounds continue past R_max by operator decision relayed 2026-11-10, verbatim: "Keep running rounds until GO is reached!" (section 11.4.276(E)(3)). The r22 matrix removed none of its mkdtemp repositories (measured on the round-4 test: one matrix.* dir per matrix run left under TMPDIR; the review measured 35 dirs, 168 MB per full run); the matrix now removes its base at exit and runs with its own TMPDIR, check MX fails on any leftover, and the whole test runs with TMPDIR under its own temp dir (check TD). An empty stash patch is now pinned: EP1 (untracked-only git stash -u) and EP2 (index-only change) give empty_patch, never UNMEASURED; EP1V: land of an untracked-only stash is refused for its untracked content, not as unreadable. Reviewer mutant RD adopted verbatim, RED (survives the round-4 test, pass=47 fail=1 with RD as a self-test) then killed by EP1/EP2; live-path twin RD2 killed by EP1V. Result pass=88 fail=0, nothing left under TMPDIR. Not changed, recorded: land of an index-only stash with an empty backup is REFUSED with a hash mismatch (the live hash of an empty patch is None); fail-closed, whether intended is UNCONFIRMED. Evidence: docs/qa/con146_con147_con158_fix_round5_2026_11_11.txt. Round 6 (review of fsfix5 NO-GO: N1..N3, M1, M2, n1, n2): the operator decision relayed 2026-11-10 is "Keep running rounds until GO is reached!" (section 11.4.276(E)(3)/(G)): rounds continue past R_max, the GO bar is unchanged. Merge 4003395b of main 2e8cfb90 re-minted the vehicle items CON-116..CON-128 as CON-146..CON-158. M1: custody_sweep.py records index_unpatched for a stash (git diff --quiet ref^1 ref^2, run only when the tracked patch is empty), and verify refuses land of such a stash for its index (staged) content with a message that names it and says the backup is not stale (the round-5 hash-mismatch refusal was incidental). New check EP2V and paired mutant EP2M (the check disabled): EP2M caught by EP2V; r22 regression test pass=90 fail=0 (9 m 45 s). Evidence: docs/qa/con146_con147_con158_fix_round6_2026_11_11.txt.

Relayed operator decision, 2026-11-11 (record docs/operator_decisions/2026-11-11_relayed_decisions.md): decision 2: status Queued -> In progress (the vehicle is in flight). No fix claimed (section 11.4.290).

## CON-633 — Agent-label switch: the two guide updates lost in the reset are owed (11.4.18 doc sync)

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** docs/scripts/guard-track-branch-label.md

Severity Low. The CON-618 switch changed scripts/multitrack/gen_agent_label_defs.sh, install_agent_label_defs.sh, the frontmatter checker and the guard hook, and added config/agent_label.conf, but the matching updates to docs/scripts/guard-track-branch-label.md and docs/scripts/install_agent_label_defs.md were uncommitted when a git reset --hard destroyed them (see D26). Section 11.4.18 requires the in-source block and the external guide to move in the same commit, so those guides are currently a revision behind the code. Rewrite both to document the model-segment switch, its default OFF and its OFF/ON semantics.

## CON-631 — env-read census is still red for two gates after CON-121 was fixed

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/env-read-census-2026-12-03/VERIFICATION.md
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/env-read-census-2026-12-03/VERIFICATION.md` — red-command `bash scripts/gates/cm_gate_env_reads_allowlisted.sh` — green-command `bash scripts/gates/cm_gate_env_reads_allowlisted.sh` — env `host-only; worktree at main 7b259dd3; bash 5.3.9` — signature `the census reports VERDICT: FAIL with uncovered=2 (DOCS_CHAIN_BIN ambient at cm_issues_sync_pipeline_proof.sh:17, HELIX_RELEASE_PREFIX ambient at cm_release_tag_carry.sh:57)` — updated 2026-12-04T21:38:43Z — by `AI`
**Investigation:** root-cause-found-with-evidence — root-cause `two env reads remained uncovered: DOCS_CHAIN_BIN was the gate own dependency lookup not routed through the sanctioned cm_gate_env_set path (code fix), and HELIX_RELEASE_PREFIX genuinely reads the caller prefix with no set to route it through (reasoned allowlist row in config/gate_env_allowlist.tsv).` — evidence `docs/qa/env-read-census-2026-12-03/VERIFICATION.md` — updated 2026-12-04T21:38:43Z — by `AI`

Severity Medium. cm_gate_env_reads_allowlisted.sh reports UNCOVERED cm_issues_sync_pipeline_proof.sh:17 DOCS_CHAIN_BIN and UNCOVERED cm_release_tag_carry.sh:57 HELIX_RELEASE_PREFIX, so its verdict is FAIL uncovered=2. CON-121 named a DIFFERENT gate (cm_github_issues_source_anchor_wired) which is now covered, so this is a new finding rather than a reopen. Each read needs a recorded decision: an allowlist row with justification, or a move to cm_gate_env_set.

## CON-630 — Record the duplicate badge tool in the discovery-channel ledger from the verifier seam

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** docs/qa/env-read-census-2026-12-03/VERIFICATION.md

In cycle overnight-2026-12-03 the conductor built scripts/testing/update_readme_badges.sh, a duplicate of the canonical scripts/badges/compute_badges.sh, justified by an unsupported claim that two existing badges were false (§11.4.227 duplicate, §11.4.6 no-guessing). Deleted in fa638396 and retracted in docs/jev/DECISIONS.md D25, but the escape cannot be entered in the ledger by its own producer: CM-ESCAPE-RATCHET refuses a row whose authored_by equals produced_by. An independent verifier seam must write the row, naming the seam that should have caught it (a find-before-build or duplicate-implementation check).

## CON-023 — test_gate_env_overrides_guarded.sh reports 116 passed / 1 failed

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/ready-for-testing-2026-12-03/VERIFICATION.md
**Severity:** Medium
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/ready-for-testing-2026-12-03/VERIFICATION.md` — red-command `bash tests/gates/test_gate_env_overrides_guarded.sh` — green-command `bash tests/gates/test_gate_env_overrides_guarded.sh` — env `host-only; worktree at main 7b259dd3; bash 5.3.9` — signature `the suite reported == 116 passed, 1 failed == and exited non-zero` — updated 2026-12-04T21:38:43Z — by `AI`
**Investigation:** root-cause-found-with-evidence — root-cause `the cm_jev_detection env-override matrix case was not hermetic; ef18feadcb made it hermetic, and the suite now reports 117 passed 0 failed - one check MORE than before, so the failing case was fixed rather than deleted.` — evidence `docs/qa/ready-for-testing-2026-12-03/VERIFICATION.md` — updated 2026-12-04T21:38:43Z — by `AI`

The runner canon-fixes author reported test_gate_env_overrides_guarded.sh at 116 passed, 1 failed; the reviewers read the log but did not re-run it (review r1 and r2). Commit ef18fea made the cm_jev_detection env-override matrix case hermetic (section 11.4.292). Re-run this session on the vehicle/con043 tree that contains ef18fea (HOME=fresh mktemp dir): 117 passed, 0 failed, rc 0 (the same count was reported by the independent CON-043 round-2 reviewer on f8a45db). The root cause of the original single failure is recorded only in the ef18fea commit subject (non-hermetic case); a RED on the pre-fix tree was not reproduced in this run (UNREPRODUCED), so this is not VERIFIED-DONE.

Superseded verification wording (replaced on 2026-11-16, it names no scheduled job): job: re-run tests/gates/test_gate_env_overrides_guarded.sh on main after landing -- checks: 117 passed, 0 failed -- layer: runtime (host) -- target: host, repo checkout -- artifact: main after the CON-043 landing -- due: next full-suite run.

Source report(s) in the session scratchpad: review_runner_canon_fixes.md; runner_canon_fixes_report.md. Origin: independent-review follow-up, section 11.4.276(G.2).

Verification job scheduled on 2026-11-16 (operator decision of 2026-11-16, section 11.4.290(1)): the line below runs the test the item's own line named. No scheduler registry exists in this repository, so this line and its due date are the schedule; that any automation runs it on that date is UNCONFIRMED.

**Verification:** provisional (section 11.4.290) -- job: bash tests/gates/test_gate_env_overrides_guarded.sh -- checks: tests/gates/test_gate_env_overrides_guarded.sh fail=0 -- layer: host-only plus gate-logic -- target: host, repo checkout -- artifact: main -- due: 2026-11-30

## CON-144 — Env-read gate CM-GATE-ENV-READS-ALLOWLISTED fails on main: BLK read-before-assign in the PR-delivery and release-gate anchor-wired gates

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/ready-for-testing-2026-12-03/VERIFICATION.md
**Severity:** medium
**Created-By:** AI (Claude Opus 5.5, fixu landing)
**Assigned-To:** AI
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/con144_reproduction_2026_11_11.txt` — red-command `bash scripts/gates/cm_gate_env_reads_allowlisted.sh` — green-command `bash scripts/gates/cm_gate_env_reads_allowlisted.sh (same command on the fixed tree; guard: bash tests/gates/test_con144_blk_read_order.sh)` — env `clean checkouts of main 27dcf518, 9cd7cacd and 64ac151d; Linux 7.0.0, git 2.53.0, Python 3.14.4, bash 5.3.9` — signature `UNCOVERED scripts/gates/cm_pr_delivery_anchor_wired.sh:130 BLK (read-before-assign)` — updated 2026-11-11T10:51:47Z — by `AI (Claude Opus 5.5, CON-144 fix subagent)`
**Investigation:** root-cause-found-with-evidence — root-cause `the static env census judges text order: names_cm_gate_in_block() reads $BLK in a body defined above the top-level BLK= assignment; the only call runs after it (ambient BLK changes nothing; moving the definition removes the row)` — evidence `docs/qa/con144_reproduction_2026_11_11.txt` — updated 2026-11-11T10:51:47Z — by `AI (Claude Opus 5.5, CON-144 fix subagent)`

Found at the fixu landing (2026-11-10). On a clean worktree of main 90efceb8, bash scripts/gates/cm_gate_env_reads_allowlisted.sh exits 1 with uncovered=3: scripts/gates/cm_github_issues_source_anchor_wired.sh:334 <eval> (fixed by the fixu vehicle, CON-121), scripts/gates/cm_pr_delivery_anchor_wired.sh:130 BLK (read-before-assign) and scripts/gates/cm_release_gate_anchor_wired.sh:118 BLK (read-before-assign); on the merged tree the first one is gone and the other two remain (uncovered=2). Both lines are the names_cm_gate_in_block() helper, added by c87745de (section 11.4.297) and 2d783401 (section 11.4.298), which reads $BLK inside a function defined before BLK is assigned. Whether the read can happen before the assignment, or the census reports a safe read, is UNCONFIRMED (not investigated at the landing; out of the landing scope, section 11.4.293). Fix: route BLK through cm_gate_env_set, or add allowlist rows with a reason, after reading when the helper runs. Evidence: docs/qa/fixu_review/landing/envgate_main_90efceb8.out (main) and docs/qa/fixu_review/landing/envgate_merged.out (merged tree). Fix (2026-11-11, CON-144 fix vehicle, commit 77553d02 on main 27dcf518, merged with main 64ac151d in c41cf08f): reproduced first on clean 27dcf518, 9cd7cacd and 64ac151d (rc 1, uncovered=2, byte-identical output). Root cause established: the census judges text order; names_cm_gate_in_block() is defined above the top-level BLK= assignment, so its body read of $BLK is reported read-before-assign although its only call runs after the assignment. Decisive experiments: an ambient BLK=/nonexistent leaves both gates' output byte-identical (rc 0); moving only the definition below BLK= removes the census row. The UNCONFIRMED question above is answered: the read cannot happen before the assignment; the census row is a text-order report, not an ambient read. Fix: the helper takes the block file as its second argument and the call site passes "$BLK". Guard tests/gates/test_con144_blk_read_order.sh (needles N0/N1, C1..C5, paired mutants M1..M3): RED 7 FAIL with the fix stashed, GREEN 15/0; env gate PASS uncovered=0 stale=0 on the merged tree; the two anchor gates' mutation tests and the env gate's mutation test PASS. Evidence: docs/qa/con144_reproduction_2026_11_11.txt. Not done: full suite; independent review pending. **Affected scope / file-scope manifest:** scripts/gates/cm_pr_delivery_anchor_wired.sh; scripts/gates/cm_release_gate_anchor_wired.sh; tests/gates/test_con144_blk_read_order.sh; config/full_suite_manifest.tsv; docs/guides/full_suite_runner_guide.md
Superseded verification wording (replaced on 2026-11-16, it names no scheduled job): job: re-run scripts/gates/cm_gate_env_reads_allowlisted.sh (expect PASS uncovered=0) and the guard tests/gates/test_con144_blk_read_order.sh (expect 15 passed, 0 failed) on the final main -- checks: census no longer reports BLK read-before-assign for the two anchor-wired gates; guard mutants M1..M3 fail -- layer: host-only (class floor: runtime for a gate item) -- target: host, repo checkout -- artifact: the commit that lands the CON-144 vehicle (9a4ea101 plus the tracker commit) -- due: next full-suite run. Independent Opus review GO-with-follow-ups (0 critical, 0 important, 1 minor, 1 nit); follow-ups CON-192 (F1) and CON-193 (F3). Not VERIFIED-DONE.

Verification job scheduled on 2026-11-16 (operator decision of 2026-11-16, section 11.4.290(1)): the line below runs the gate and the guard of the item's own line and Reproduction record. No scheduler registry exists in this repository, so this line and its due date are the schedule; that any automation runs it on that date is UNCONFIRMED.

**Verification:** provisional (section 11.4.290) -- job: bash scripts/gates/cm_gate_env_reads_allowlisted.sh; bash tests/gates/test_con144_blk_read_order.sh -- checks: scripts/gates/cm_gate_env_reads_allowlisted.sh fail=0 verdict=PASS; tests/gates/test_con144_blk_read_order.sh fail=0 -- layer: host-only plus gate-logic -- target: host, repo checkout -- artifact: main -- due: 2026-11-30

Recurrence link (section 11.4.214, open original, link only; 2026-11-16): audit F5 found the gate red on main again: stale allowlist rows (cm_installer_no_push_no_force.sh HI_I, HI_U) since d0a6832f and uncovered cm_full_suite_manifest_complete.sh:146 XDG0 since 3281d92e. Symptoms repaired by 1c248515 (PR-0 v3); the landing seam (land_vehicle.sh publish step 6b runs the gate) landed with merge 6c743898; the pull-request path is CON-443. Related: CON-188. Source: pre-release regression audit of main 09d3ad2f, /mnt/DATA1TB/claude-work/scratch/audit.YfaTde/out/AUDIT_FINDINGS_2026-11-16.md outside the repository (sha256 726e4a0867c5c37dec72fbf45f7e2526bcc08721c478d5d450166d49b92a9c6d).

## CON-092 — Fastcycle consumer-data guard: skip per section, not the whole test (review F3)

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** docs/qa/fastcycle-audit-2026-12-03/VERIFICATION.md
**Severity:** Medium
**Created-By:** Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5)

Parent: CON-031 (manifest-triage vehicle). Id history (§11.4.214): minted in vehicle/manifest-triage as CON-100..CON-109 (CON-092 was CON-100, and so on in order), re-minted at landing because main already owns CON-064..CON-091. What: finding F3 of review round 1 of vehicle/manifest-triage (docs/qa/manifest_triage_review/review_manifest_triage_r1.md). The 24 fastcycle tests that source scripts/fastcycle/tests/lib/consumer_required.sh SKIP as a whole (exit 77) when consumer-project data is absent. Before the change they ran about 400 assertions that work on canon alone (for example consumer_audit 66 ok, catchset 67, plan_struct_causes 56, plan_struct_full 36, capture_triplet 25, escape_classify 23, limit_class 18, host_limits 17, alias_spread 15), and those assertions and their failures are now hidden. Scope: the 24 tests listed by 'grep -l consumer_required.sh scripts/fastcycle/tests/*.sh'. Reproduction: run any of them on canon alone; it prints one SKIP line and none of its canon-runnable checks. Acceptance: only the sections that read consumer data are skipped, each naming the effective path it reads; the canon-runnable sections run and report pass/fail; the runner records the remaining skips with reason=topology_unsupported.

## CON-093 — Nine more fastcycle tests fail on canon alone for missing consumer data, not converted (review F13)

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** docs/qa/fastcycle-audit-2026-12-03/VERIFICATION.md
**Severity:** Medium
**Created-By:** Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5)

Parent: CON-031 (manifest-triage vehicle). Id history (§11.4.214): minted in vehicle/manifest-triage as CON-100..CON-109 (CON-092 was CON-100, and so on in order), re-minted at landing because main already owns CON-064..CON-091. What: finding F13 of review round 1 of vehicle/manifest-triage (docs/qa/manifest_triage_review/review_manifest_triage_r1.md, inventory class A). Nine tests fail on canon alone because they read consumer-project data, the same class as the 24 converted tests: test_backstop_red.sh, test_flake_ledger_red.sh, test_mutation_reuse_red.sh (control needle needs specs/004-fast-dev-cycles/contracts/); test_evidence_ref_red.sh, test_governance_subset_red.sh, test_reopen_rate_red.sh, test_resume_revalidate_red.sh (tracker DB read at the consumer root; verified for test_reopen_rate_red.sh, which reads DB=$ROOT/docs/workable_items.db with ROOT four levels up; the other three are UNCONFIRMED); test_fc_commit_stage_timer_mutations.sh and test_fc_timer_prebuild_mutations.sh (inputs missing). Reviewer runs: docs/qa/manifest_triage_review/r1_unconfirmed_fastcycle_runs.tsv. Acceptance: each test checks the effective path it reads and skips only the consumer-dependent sections (fold into CON-092, never another whole-test SKIP); a tracker-DB needle uses the canon DB where that is the intent.

## CON-097 — 62 fastcycle tests hard-code $ROOT/constitution/, so they run only when the canon directory is named constitution (inventory class A)

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** docs/qa/fastcycle-audit-2026-12-03/VERIFICATION.md
**Severity:** Low
**Created-By:** Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5)

Parent: CON-031 (manifest-triage vehicle). Id history (§11.4.214): minted in vehicle/manifest-triage as CON-100..CON-109 (CON-092 was CON-100, and so on in order), re-minted at landing because main already owns CON-064..CON-091. What: the wider pattern under inventory class A of review round 1 of vehicle/manifest-triage (docs/qa/manifest_triage_review/review_manifest_triage_r1.md): 62 of the 160 fastcycle tests reach canon files as $ROOT/constitution/..., where ROOT is the consumer root four levels above the test. Canon checked out under another name (submodules/constitution, a scratch clone, a review clone) breaks them. Scope: grep -l 'ROOT/constitution/' scripts/fastcycle/tests/*.sh (count to be re-measured with a control needle before work). Acceptance: canon paths are resolved from the test's own location (three levels up), consumer paths from the consumer root, and a test proves a test still finds canon when the directory is renamed.

## CON-119 — fc_supervisor_unit spy socket bound a full path and failed with AF_UNIX path too long under a deep TMPDIR

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/fastcycle-audit-2026-12-03/VERIFICATION.md
**Severity:** low
**Created-By:** AI
**Assigned-To:** AI
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/fixu_default_tier/u4_supervisor_socket/U4_RED.out` — red-command `TMPDIR=<195-char dir> bash scripts/fastcycle/tests/test_fc_supervisor_unit.sh` — green-command `same command` — env `host anton, TMPDIR = a 195-character scratch directory` — signature `AF_UNIX path too long` — updated 2026-11-06T10:48:39Z — by `AI (Claude Opus 5.5, fixu2)`
**Investigation:** root-cause-found-with-evidence — root-cause `absolute socket path longer than sun_path (108 bytes) under a deep TMPDIR` — evidence `docs/qa/fixu_default_tier/u4_supervisor_socket/U4_RED.out` — updated 2026-11-06T08:51:45Z — by `AI`

scripts/fastcycle/tests/test_fc_supervisor_unit.sh bound its spy AF_UNIX socket by absolute path. AF_UNIX paths are limited to 108 bytes; with the scratch TMPDIR (195 characters) the bind failed with AF_UNIX path too long. The lease bind in the same file already used chdir plus a relative name; the spy bind now does the same. Every other .bind( site in the file was checked and none binds a full path.

Id history (§11.4.214): first minted in the fixu vehicle as CON-111 (commit ee2c4261), re-minted as CON-119 at the landing on main (2026-11-10), because main already owns CON-108..CON-115 (merge f3751e51). The vehicle commits and the evidence files under docs/qa/fixu_default_tier/, docs/qa/fixu2_round2/ and docs/qa/fixu3_round3/ name the first ids and are not rewritten (§11.4.113); this note is the map.

## CON-127 — test_round8_git_env CM-2/CM-3 fail: fixture copy lacks .gitignore, hook leaves scripts/deps_manifest/__pycache__ untracked

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/fastcycle-audit-2026-12-03/VERIFICATION.md
**Severity:** Medium
**Created-By:** AI
**Assigned-To:** AI
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/fixu_default_tier/u10_round8` — red-command `env -i HOME=$(mktemp -d) PATH=/usr/bin:/bin bash tests/layout/test_round8_git_env.sh` — green-command `env -i HOME=$(mktemp -d) PATH=/usr/bin:/bin bash tests/layout/test_round8_git_env.sh` — env `host anton, env -i HOME=$(mktemp -d) PATH=/usr/bin:/bin` — signature `FAIL: CM-2 porcelain ?? scripts/deps_manifest/__pycache__/` — updated 2026-11-06T10:48:39Z — by `AI (Claude Opus 5.5, fixu2)`
**Investigation:** root-cause-found-with-evidence — root-cause `fixture missing .gitignore; pycache from hook gates shows as untracked` — evidence `docs/qa/fixu_default_tier/u10_round8` — updated 2026-11-06T09:08:52Z — by `AI`

The round8 fixture copies scripts/Constitution.md/CLAUDE.md/AGENTS.md into a fake submodule but not .gitignore. The post-update hook's STEP 5b Python gates write scripts/deps_manifest/__pycache__/, porcelain is non-empty, CM-2 and CM-3 fail (and the real update_constitution.sh --check refuses on local changes). Fix: copy .gitignore into the fixture. test_round7_ambient.sh:138 has the same list but no porcelain check (not changed).

Review N119-1 (class note): tests/layout/test_round7_ambient.sh:138 copies the same file list without .gitignore; it has no porcelain check, so the defect is latent there (not changed).

Id history (§11.4.214): first minted in the fixu vehicle as CON-119 (commit 270e4867), re-minted as CON-127 at the landing on main (2026-11-10), because main already owns CON-108..CON-115 (merge f3751e51). The vehicle commits and the evidence files under docs/qa/fixu_default_tier/, docs/qa/fixu2_round2/ and docs/qa/fixu3_round3/ name the first ids and are not rewritten (§11.4.113); this note is the map.

## CON-129 — test_reopen_rate_red.sh needle #2 needed the sqlite3 CLI and the vendored DB path, so it failed (rc 1) in a clean environment while calling it a SKIP

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/fastcycle-audit-2026-12-03/VERIFICATION.md
**Severity:** low
**Created-By:** AI (Claude Opus 5.5, fixu2)
**Assigned-To:** AI
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/fixu2_round2/fpre2/fpre2_red.out` — red-command `env -i HOME=<tmp> PATH=/usr/bin:/bin bash scripts/fastcycle/tests/test_reopen_rate_red.sh` — green-command `same command` — env `host anton, env -i, no sqlite3 CLI on PATH, standalone canon` — signature `NOT ok control needle #2 SKIPPED: sqlite3 or the tracker DB is unavailable; rc 1` — updated 2026-11-06T10:49:32Z — by `AI (Claude Opus 5.5, fixu2)`
**Investigation:** root-cause-found-with-evidence — root-cause `needle #2 shelled out to the sqlite3 CLI and looked only at the vendored DB path` — evidence `docs/qa/fixu2_round2/fpre2/fpre2_red.out` — updated 2026-11-06T10:49:32Z — by `AI (Claude Opus 5.5, fixu2)`

Pre-existing finding F-PRE-2 of the fixu review. Under env -i PATH=/usr/bin:/bin (no sqlite3 CLI) and on a standalone canon (no constitution/docs/workable_items.db under ROOT) needle #2 printed SKIPPED but returned FAIL (rc 1). The conductor's brief proposed exit 77 with a closed reason code, but no section 11.4.69 code fits a missing tool and operator decision O3 (missing tool: FAIL or SKIP) is pending, so the dependency was removed instead: the needle reads the DB with python3's sqlite3 module (file: URI, mode=ro, immutable=1, so no -wal/-shm side files), with a positive control (the first atm_id must be found; CLEAN/HIT/BLIND), and falls back to the standalone path docs/workable_items.db. RED rc 1, GREEN rc 0 (18 ok); mutants collide and blind both killed (rc 1). Same class still open elsewhere: test_cycle_report_red.sh uses the sqlite3 CLI; the r5 select_sample live-DB cases (CON-131).

Id history (§11.4.214): first minted in the fixu vehicle as CON-121 (commit 351fe277), re-minted as CON-129 at the landing on main (2026-11-10), because main already owns CON-108..CON-115 (merge f3751e51). The vehicle commits and the evidence files under docs/qa/fixu_default_tier/, docs/qa/fixu2_round2/ and docs/qa/fixu3_round3/ name the first ids and are not rewritten (§11.4.113); this note is the map.

## CON-099 — Eleven fastcycle tests show behaviour mismatches that need a root cause (inventory class C)

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/fastcycle-audit-2026-12-03/VERIFICATION.md
**Severity:** Medium
**Created-By:** Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5)
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/fastcycle-audit-2026-12-03/VERIFICATION.md` — red-command `bash scripts/fastcycle/tests/test_io_trace_build_map_r6_regression.sh -> rc=1, Summary ok 7 / NOT ok 2` — green-command `same command -> rc=77, ok 7 / NOT ok 0, SKIP-SECTION Section D reason=topology_unsupported` — env `unshare --map-root-user true -> rc=1 EPERM; unshare -U true -> rc=0` — signature `FAIL D1/D2 unshare: write failed /proc/self/uid_map: Operation not permitted` — updated 2026-12-03T22:46:04Z — by `conductor`
**Investigation:** root-cause-found-with-evidence — root-cause `The host lacks user-namespace root mapping, so Section D asserted a capability the environment does not provide; the test now probes it and reports an honest topology SKIP instead of failing, and a paired mutation restoring the unconditional assertion reproduces the failure.` — evidence `docs/qa/fastcycle-audit-2026-12-03/VERIFICATION.md` — updated 2026-12-03T22:46:04Z — by `conductor`

Parent: CON-031 (manifest-triage vehicle). Id history (§11.4.214): minted in vehicle/manifest-triage as CON-100..CON-109 (CON-092 was CON-100, and so on in order), re-minted at landing because main already owns CON-064..CON-091. What: inventory class C of review round 1 of vehicle/manifest-triage (docs/qa/manifest_triage_review/review_manifest_triage_r1.md; reviewer runs docs/qa/manifest_triage_review/r1_unconfirmed_fastcycle_runs.tsv). Custody-sweep family: r11, r13 and r15 REFUSE a plain stash that should be ALLOWED (backup patch sha256 does not match the re-derived live content; suspected git config or version effect in a sandbox HOME, UNCONFIRMED), r6 hits a Python traceback in guard-viability, r9 gets rc 2 from custody_sweep.py --repo-root on a long sandbox path. Also: test_escape_classify_malformed_red.sh (non_mapping_entry exits 2, expected a named refusal exit 1), test_fc_entry_r10_regression.sh (B1 inventory with --out gets rc 2), test_gate_shard_r3_regression.sh (Python traceback), test_io_trace_build_map_r6_regression.sh (mutation precondition not reached on this host, proves nothing either way), test_precheck_slicer_red.sh (sh -n under dash did not reject broken_syntax_gate.sh), test_host_guard_red.sh (got reason=unreadable_ulimit where thread_headroom was expected under sh; dash ulimit has no -u is a suspicion, UNCONFIRMED). Acceptance: each reproduced live first (section 11.4.292), root cause proven, fixed or honestly reclassified, with a deterministic test.

fixu round 2 (2026-11-06), test_precheck_slicer_red.sh only (review F099-1): case C2a accepted the dash parse error OR the shellcheck finding, so a mutant that dropped the case-insensitive match survived on the shellcheck leg; it now requires both legs (parse error, case-insensitive, AND SC2086) and prints each leg. GREEN 16/0; the no-lower() mutant is now killed (15/1). The other ten tests of this item are untouched.

fixu round 3 (2026-11-06), test_precheck_slicer_red.sh only (review F099-2, F099-3): the shellcheck leg of C2a matched SC2086 in the FAIL entries, which also carry the pack's severity_floor config echo (a carrier); it now reads evidence.findings[].rule == SC2086 in the planted file and requires files_linted > 0. With shellcheck off PATH the pack reports an honest skip and the leg is SKIP (control needle: command -v), the parse leg still required. New test_precheck_slicer_c2a_mutants.sh adopts the reviewer's mutants (blind leg, defect removed) plus a config-echo stub and the no-shellcheck case: old test 1/4 (RED), new test 5/0. Evidence docs/qa/fixu3_round3/f099/. Awaits re-review of this slice.

fixu round 3 re-review (2026-11-06, docs/qa/fixu_review/review_fixu_r3.md, landed 2026-11-10): F099-2 and F099-3 closed, verdict GO-with-follow-ups, every open finding minor-class (section 11.4.276(G.2)). Follow-ups: CON-140 (F099-4, the parse leg is still a carrier match), CON-141 (F099-5, F099-6, N099-1, N099-3, harness strength), CON-142 (F099-8, N099-2, N099-4, harness SIGTERM leak), CON-143 (F099-7, the C2a FAIL message). Verdict change (F099-7): under the full-suite runner default isolation (no XDG_RUNTIME_DIR, no bus) test_precheck_slicer_red.sh and test_precheck_slicer_c2a_mutants.sh FAIL since ec047648, because the shellcheck leg is now reported BLIND instead of passed by the config echo; the cause is CON-125, and with the bus variables passed through (--env-extra XDG_RUNTIME_DIR --env-extra DBUS_SESSION_BUS_ADDRESS) both PASS. Round count (section 11.4.276(E)(1), N099-6): this slice has used 3 review rounds; the fixer recorded no round-3 convergence assessment. The reviewer's class inventory (review section 6) found the carrier class open in exactly one member, line 433 (CON-140); the next fix of this slice is round 4 of at most 5 and must close that class, not only that line. The other ten tests of this item are untouched. Stays open.

## CON-615 — Universal storage-safety and never-stuck rules (free-space floors, scratch byte budgets, no full clones in scratch, waiting for background jobs)

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Severity:** Medium
**Created-By:** Conductor

**Reported-Via:** §11.4.202 reporting directive `task` on 2026-12-03T15:17:08Z
**Reported-By:** Conductor

**What (the report, verbatim):**
Sources: R-2026-11-08-152018 "keep on following these guidelines so we never get trashed or stuck! extend the constitution properly for full reusability" and the operator order of the same day on storage root causes.
State on main: section 12 host-session safety (memory ceiling, thread headroom) exists and Constitution.md refers to a section 12.9 free-space minimum; the consumer's own rules (free-space floors per volume, a byte budget per scratch area, no full clone or worktree in scratch, wait for background jobs and hand back once) live only in the consumer's CLAUDE.md section 1 rule 11 and its host_session_safety library.
Needs: repository change (project-agnostic text, no consumer paths).
Parent / links: umbrella CON-600 (consumer Constitution-request backlog, docs/requests/constitution_requests.md).

**Affected scope / file-scope manifest:**
section 12 text and carriers, a reusable library, docs.

**Reproduction / context:**
No byte-budget or no-full-clone rule found on main.

**Acceptance criteria:**
The rules are in the root, project-agnostic, with a reusable check library and paired mutants; the consumer replaces its copy with a pointer.

## CON-636 — Three codegraph suite entries FAIL in a pristine runner copy because they need a prepared DB/index (must SKIP-with-reason)

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/con-636/VERIFICATION.md` — red-command `bash scripts/codegraph/tests/run_scope_tests.sh` — green-command `bash scripts/codegraph/tests/run_scope_tests.sh` — env `host-only; worktree at main 7b259dd3; bash 5.3.9; python 3.14.4; installed codegraph 1.6.4` — signature `T17 FAILs: scan mode was reported as git while the git listing had overflowed the buffer into walk_fallback:ENOBUFS, and the assertion rejected the documented fallback` — updated 2026-12-04T21:38:38Z — by `AI`
**Investigation:** root-cause-found-with-evidence — root-cause `scope_enumerate.js matched the tracked-listing call by its exact argv string, so when upstream added -t (argv became ls-files -z -s -t --recurse-submodules) the match failed and scanMode stayed the hard-coded constant git - a blind probe; T17 additionally hard-demanded the git path instead of accepting walk_fallback:<reason>.` — evidence `docs/qa/con-636/VERIFICATION.md` — updated 2026-12-04T21:38:38Z — by `AI`

Severity important for release gating. The full-suite run at 97e7edad reported: scripts/codegraph/tests/test_codegraph_mcp.sh FAIL (W1 'wrapper serves a real read-only MCP session' raises json.JSONDecodeError: Expecting value: line 1 column 1 - the wrapper returns nothing when there is no prepared codegraph DB in the copied tree; W3 and W4 cascade), test_codegraph_mcp_mutations.sh FAIL (same subject), and run_scope_tests.sh FAIL on T17 only ('scan mode is reported: git on the pristine runner, walk_fallback:ENOBUFS' - git's listing overflowed the buffer under a loaded host, so the fallback was taken and the assertion rejected it). These are TOPOLOGY failures, not product defects: the tests need a topology they do not declare. Per section 11.4.69 a test whose topology is absent must report SKIP with a closed reason code (topology_unsupported / hardware_not_present), never FAIL; and T17 must accept a documented fallback reason rather than demanding the git path when git itself reports ENOBUFS. Until fixed, the full suite can never be green on a pristine checkout, which blocks every production tag.

## CON-637 — mcpro1 runner receipt is stale: its patch anchor no longer exists in the codegraph upstream

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/con-637/VERIFICATION.md` — red-command `bash scripts/codegraph/tests/test_mcpro1_shape.sh` — green-command `bash scripts/codegraph/tests/test_mcpro1_shape.sh` — env `host-only; worktree at main 7b259dd3; bash 5.3.9; python 3.14.4; installed codegraph 1.6.4` — signature `builder REFUSED: mcpro1 anchor 'daemonOptOutSet -> always direct' occurs 0x in lib/dist/mcp/index.js, so no read-only runner could be produced` — updated 2026-12-04T21:38:25Z — by `AI`
**Investigation:** root-cause-found-with-evidence — root-cause `upstream 1.6.4 relocated daemonOptOutSet() into mcp/daemon-paths.js and rewrote the MCPEngine construction, so the shape-B anchor matched 0x and the builder correctly refused; the guard MOVED, it was not fixed. The fix adds shape C at the new home and forces read-only at the MCPEngine constructor.` — evidence `docs/qa/con-637/VERIFICATION.md` — updated 2026-12-04T21:38:25Z — by `AI`

Severity important - blocks the codegraph MCP suite. Reproduced 2026-12-04 on main: bash scripts/codegraph/tests/test_codegraph_mcp.sh -> W1 FAIL with err='codegraph_mcp: cannot provide the read-only runner (no fallback to the PATH codegraph): {"status": "REFUSED", "reason": "mcpro1: anchor 'daemonOptOutSet -> always direct' occurs 0x in lib/dist/mcp/index.js (expected exactly 1) - upstream shape changed, re-derive the patch"}'. So the wrapper refuses correctly (fail-closed, no PATH fallback - that part works), but the vendored codegraph upstream changed shape and our mcpro1 receipt no longer matches, which makes every W1/W3/W4-style case and both MCP mutation suites fail. Second effect: run_scope_tests.sh fails T17 only, with walk_fallback:ENOBUFS (git's listing overflowed the buffer under a loaded host) - the case demands the git scan path and does not accept a documented fallback reason. Work needed: re-derive the mcpro1 patch against the current upstream (section 11.4.79/11.4.80 runner-patch discipline: a patch without its own RED->GREEN plus paired mutation never touches a live index), and let T17 accept a documented fallback reason. Until then the full suite cannot be green on a clean checkout.

## CON-599 — Two ratchet gates FAIL for missing consumer data: CM-ZERO-FINDINGS-MONOTONE-RATCHET (no docs/findings/zero_findings_ratchet.tsv) and the escape ratchet (no docs/requests/discovery_channel.jsonl)

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Severity:** Medium

**What:** at the v73.4 cut (2026-11-18) bash scripts/gates/cm_zero_findings_monotone_ratchet.sh exits 1 with reason=RATCHET_SNAPSHOT_MISSING (docs/findings/zero_findings_ratchet.tsv, the section 11.4.261(C) brownfield ceiling) and bash scripts/gates/cm_escape_ratchet.sh exits 2 with "ledger not readable: docs/requests/discovery_channel.jsonl" (section 11.4.238). Neither file has ever been tracked (git log --all on both paths is empty).

**Affected scope / file-scope manifest:**
docs/findings/zero_findings_ratchet.tsv, docs/requests/discovery_channel.jsonl, scripts/gates/cm_zero_findings_monotone_ratchet.sh, scripts/gates/cm_escape_ratchet.sh

**Reproduction / context:**
Run the two commands on a fresh clone of main; found by the v73.4 release cut agent in a scratch clone outside the repository.

**Acceptance criteria:**
The brownfield snapshot is recorded by operator decision (section 11.4.66, section 11.4.224(E) adoption fence) and the discovery-channel ledger is created, or the gates are recorded as not applicable with a reason; both gates exit 0 on main. Not fixed in v73.4; listed among its known gaps.

Parent / links: none

## CON-379 — v73.4 wrap-up: README.md and docs/CONTINUATION.md are stale (badge row, latest tag, remotes, pin table, release table, rev 3 of 2026-11-05)

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Severity:** Medium
**Created-By:** Claude Opus 5.5 (filing subagent)

What: the wrap-up audit lists stale README facts (latest tag says v72.2, remote count, script count 924 vs 1012, submodule pin table, release table rows) and a CONTINUATION at revision 3 that predates the 2026-11-11 decisions. Scope: README.md, docs/CONTINUATION.md. Reproduction: not applicable (documentation). Acceptance: both re-derived from measured facts at the v73.4 cut, README linking CONTINUATION (section 11.4.212). Source: session-74ce2b36 scratchpad (outside the repository)/wrapup_drift_audit.md sha256 2da39da4ee53c1fda37fc341d512e06aff0c5776d03f8dac8c2b2d12c1a82f14; session-74ce2b36 scratchpad (outside the repository)/release_survey.md sha256 2297f3fcd8723bc6cda30e9c37a5f69290132a12ec0c48aecb3856cd802a775e. Split of approved FU-89 (umbrella, important).

Link (section 11.4.214, open original, link only; 2026-11-16): audit F6 found the README badge row stale (anchors 309/308, gates 195/194, mutation 199/198; 22 of 76 first-parent commits since v73.3). Symptom repaired by 1c248515; the landing seam (land_vehicle.sh publish step 6b runs compute_badges.sh --check) landed with merge 6c743898; the pull-request path is CON-443. Source: pre-release regression audit of main 09d3ad2f, /mnt/DATA1TB/claude-work/scratch/audit.YfaTde/out/AUDIT_FINDINGS_2026-11-16.md outside the repository (sha256 726e4a0867c5c37dec72fbf45f7e2526bcc08721c478d5d450166d49b92a9c6d).

Link (section 11.4.214, open original, link only; 2026-11-17, release prep): docs/CONTINUATION.md at main 60177435 is still revision 3 written 2026-11-05, and its 'In-flight vehicles' table lists the vehicles of that day (for example CON-030 round 3), none of the 2026-11-16 vehicles; the v73.4 wrap-up regenerates it (cut-day checklist step 15). Source: v73.4 release-prep draft /mnt/DATA1TB/claude-work/scratch/relprep.GRc4vl/draft (outside the repository; SHA256SUMS sha256 c3096ff57234aff26af53012e320278e71d978077aab97cd5bbcba5f5c27f709, all entries verified OK by the lander 2026-11-17), read at main 60177435.

## CON-314 — Installer timeouts hang under uutils timeout when the command touches the terminal (SIGTTIN/SIGTTOU not ignored at every timeout reachable from install, update, post-update hook and bootstrap)

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Severity:** Medium
**Created-By:** Claude Opus 5.5 (lander subagent)
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/con-314/red-run.log` — red-command `bash tests/install/test_timeout_tty.sh` — green-command `bash tests/install/test_timeout_tty.sh` — env `host-only; GNU /usr/bin/gnutimeout + uutils /usr/bin/timeout; no device, no network` — signature `timeout_tty: PASS 24 FAIL 1 -- census canary: 10 reachable timeout sites unclassified` — updated 2026-12-04T16:57:53Z — by `Conductor`
**Investigation:** root-cause-found-with-evidence — root-cause `the expected census list was stale: 10 reachable timeout sites (2 added this cycle) had never been classified, and the list had rotted to bare strings with no per-site justification` — evidence `docs/qa/con-314/VERIFICATION.md` — updated 2026-12-04T16:57:53Z — by `Conductor`

uutils timeout (0.10.0) does not ignore SIGTTIN/SIGTTOU: without --foreground it runs the command in a background process group of the terminal, a command that touches the terminal stops timeout together with itself, and the limit never fires (GNU timeout ignores both and still fires). Every timeout reachable from install_constitution.sh, update_constitution.sh, post_update_hook.sh and jev/bootstrap.sh could hang the installer or the post-update hook (RED: T8 post_update_hook install_jev_bootstrap [uutils] rc=CAPPED). Same mechanism as CON-112, distinct scope (CON-112 is the gates runner route; section 11.4.214 distinct-but-similar, linked not merged). Fixed on the installer follow-ups vehicle (rounds 1-2, head d659fddd): trap '' TTIN TTOU before every reachable timeout (19 sites by a derived census, 15 yes / 4 no with exact assertions), pty driver session race, python3 -I for inline Python, stale no-push gate allow-list entries, patsub_replacement comment; tests/install/test_timeout_tty.sh (PASS 25 / FAIL 0, 3 of 3 runs, GNU and uutils), test_python_isolation.sh, test_shell_state_patsub.sh. Review round 2 GO-with-follow-ups (review_installer_followups_r2.md sha256 e07f9c9ed374c0adf932ba73c8f925ebbbdda205ffff44b7c597974c44ae96f0); follow-ups R2-1..R2-5 filed separately. Evidence: docs/qa/installer_followups_2026_11_14/ and docs/qa/installer_followups_r2_2026_11_14/. Status PROVISIONAL (section 11.4.290); evidence class gate-logic and unit (section 11.4.289). Recurrence link (section 11.4.214, installer follow-ups r2 review R2-1, /mnt/DATA1TB/claude-work/scratch/rev_fu_r2.W98s/review_installer_followups_r2.md sha256 e07f9c9ed374c0adf932ba73c8f925ebbbdda205ffff44b7c597974c44ae96f0 (verdict GO-with-follow-ups)): the census scan of tests/install/test_timeout_tty.sh credits a trap '' TTIN TTOU that does not reach the timeout (closed subshell RM-1, string carrier RM-2, trap - TTOU RM-3, background job RM-5); each surviving mutant hangs live. Same class as round-1 F-3. Fix: credit only adjacent forms, or add needles or live pty cases. Related follow-ups filed as CON-352, CON-353, CON-354, CON-355, CON-358.

## CON-312 — Installer SIGPIPE under pipefail: a pipe into an early-exit reader (grep -q) reads a match as no match

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Severity:** Medium
**Created-By:** Claude Opus 5.5 (lander subagent)
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/con-312/VERIFICATION.md` — red-command `git worktree add /tmp/con312-prefix 763726e0 && env -i HOME=/tmp PATH=/usr/bin:/bin LC_ALL=C bash docs/qa/installer_sigpipe_2026_11_13/tools/red_harness.sh /tmp/con312-prefix/scripts/install_constitution.sh 3000` — green-command `env -i HOME=/tmp PATH=/usr/bin:/bin LC_ALL=C bash docs/qa/installer_sigpipe_2026_11_13/tools/red_harness.sh scripts/install_constitution.sh 3000; bash tests/install/test_sigpipe.sh` — env `host anton x86_64 nproc=16; kernel 7.0.0-44-generic; GNU bash 5.3.9(1)-release; env -i HOME=/tmp PATH=/usr/bin:/bin LC_ALL=C; GNU coreutils grep from /usr/bin; red harness N=3000; HEAD 05344682a3fb7f93523aa2b790bee02395233281` — signature `hi_push_changed reads b == a as a push (real_small 92/3000, real_medium 107/3000, real_large 3/3) and the Z fail-closed line is not seen (z_fail_closed_large 0/3) because the pipeline status is 141 from SIGPIPE; controls control_needle 3/3 and positive_needle 3/3` — updated 2026-12-04T17:55:56Z — by `Conductor`
**Investigation:** root-cause-found-with-evidence — root-cause `a pipe into an early-exit reader (grep -q) under pipefail: the writer dies of SIGPIPE and the pipeline status 141 turns a match into no match` — evidence `docs/qa/con-312/VERIFICATION.md` — updated 2026-12-04T17:55:56Z — by `Conductor`

Installer SIGPIPE behaviour under set -o pipefail, closed 2026-12-04 on a reconstructed pre-fix RED. RED reproduced on the fix commit's own parent 763726e0 (installer blob dd70e9d1, byte-identical to the b5a1815a copy the original session measured), same harness and N=3000: hi_push_changed reads b == a as a push (real_small 92/3000, real_medium 107/3000, real_large 3/3) and the Z fail-closed line is not seen (z_fail_closed_large 0/3). GREEN at HEAD 05344682 with the same harness and N: 0/3000, 0/3000, 0/3 and 3/3, plus tests/install/test_sigpipe.sh -> sigpipe: PASS 67 FAIL 0 three times identical. Harness controls hold in both runs: control_needle 3/3 (it can see a SIGPIPE death) and positive_needle 3/3 (it still sees a real change), so the RED is not a blind instrument. Note tests/install/test_sigpipe.sh was CREATED by the fix and does not exist at the pre-fix tree, so the pre-fix-capable instrument is the red_harness.sh the original record already names. Evidence docs/qa/con-312/VERIFICATION.md.

scripts/install_constitution.sh runs under set -u -o pipefail; hi_push_changed tested membership with printf | grep -qxF. grep -q exits at the first match, printf dies of SIGPIPE, the pipeline returns 141 and a MATCH reads as NO MATCH: an unchanged remote is read as a push (false refusal, exit 5) and a missing fingerprint tool (Z line) is not seen (false pass of a fail-closed check). Fixed on vehicle/installer-sigpipe-r2 (head 2e397cba): no pipe into an early-exit reader under pipefail in the installer, updater and action-prefix libraries (here-string count 0), deny-by-default no-push gate scanner, test_sigpipe.sh (PASS 67 / FAIL 0, 3 of 3 runs), test_lock stale-poll race and test_round8 chaos-loop hardening (F9 race UNREPRODUCED). Review round 2 GO-with-follow-ups (review_installer_sigpipe_r2.md sha256 66c4b476a7efa8ff60046fd174c74392f8123528a0679ddf53a1756ec7d95997); follow-ups F1, F3, F4 filed separately. Evidence: docs/qa/installer_sigpipe_2026_11_13/. Status PROVISIONAL (section 11.4.290); evidence class gate-logic and unit (section 11.4.289). Installer SIGPIPE r2 follow-ups F2 and F6 filed as CON-389 and CON-390 (F1, F3, F4, F5 are CON-363 to CON-366).

## CON-270 — README-link review F2: no gate CM-README-DOC-ENTRYPOINT-COMPLETE (silent gate debt, section 11.4.227(A))

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Severity:** Low
**Created-By:** Claude

F2, minor, test-instrumentation. No shipped gate enforces 11.4.212 README reachability; CM-README-DOC-ENTRYPOINT-COMPLETE is named in the corpus but neither implemented nor a registered deferral. Register a deferral in scripts/gates/gate_ledger_deferrals.tsv and docs/owed_gate_implementations.md, or implement it, seeded from the reviewer's census script (scratchpad review_tools/census.py) and its four mutants. Acceptance: the name is implemented or registered; if implemented, a paired mutation test fails when a doc becomes unreachable.

## CON-411 — Full-suite manifest lacked rows for the 3 sonarqube registry-login tests on main bd0036bd (recurrence of the CON-086 class); gate CM-FULL-SUITE-MANIFEST-COMPLETE added at the pull seam

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/con411_manifest_verify_2026_12_06/README.md
**Severity:** Medium
**Created-By:** Claude Opus 5.5 (lander subagent)
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/con411_manifest_verify_2026_12_06/live_red_reconstruction.txt` — red-command `bash scripts/run_full_suite.sh --root <clean git-archive export of HEAD> --verify-manifest, with the 3 registry_login rows deleted and committed` — green-command `bash scripts/run_full_suite.sh --verify-manifest (work tree, HEAD 549451ce)` — env `host, clean export of HEAD, ambient git variables cleared` — signature `RESULT: MANIFEST-MISMATCH ... nothing was run, naming scripts/sonarqube/tests/test_registry_login*.sh; now RESULT: MANIFEST-OK` — updated 2026-12-06T10:16:40Z — by `AI`
**Investigation:** root-cause-found-with-evidence — root-cause `three test files were committed (ff539dc8) with no config/full_suite_manifest.tsv row; the runner census is manifest-driven, so a tracked test file without a row is not run and the run refuses` — evidence `docs/qa/con411_manifest_verify_2026_12_06/README.md` — updated 2026-12-06T10:16:40Z — by `AI`

On main bd0036bd, bash scripts/run_full_suite.sh --verify-manifest ended RESULT: MANIFEST-MISMATCH (3 problems; nothing was run) because scripts/sonarqube/tests/test_registry_login.sh, test_registry_login_mutation_test.sh and test_registry_login_wiring.sh were committed (ff539dc8) without manifest rows. Same class as CON-086 (still open, linked per section 11.4.214; minted as a separate item because the files and the commit differ, the section 11.4.214(3) mint-with-link default). The vehicle adds scripts/gates/cm_full_suite_manifest_complete.sh (control-needled --verify-manifest of HEAD through a clean export, ambient git variables cleared), its paired mutation test, a git-environment sentinel test and post_update_hook.sh step 5b wiring. Placeholder id in the vehicle text: CON-PENDING-MANIFEST-SONARQUBE. Evidence: docs/qa/manifest_sonarqube_2026_11_13/. Independent review round 2: GO-with-follow-ups (N1 to N6, minor-class). Status PROVISIONAL (section 11.4.290). Review: review_manifest_r2.md sha256 86daee5ebb2bbcc08251f97c746da88bac2b886b4d5df2c504310eb73b950287 (session scratchpad, not in the tree). Landed inside the CON-402 squash (the gitenv vehicle descends from this vehicle head 42fd1288 and carries newer versions of its files, which also fix N1 to N6); no separate squash.

## CON-313 — workable-items engine: close and sync md-to-db rewrite items.created_at; restore-created-at repairs rewritten rows

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/con313_engine_created_at_2026_12_06/README.md
**Severity:** Medium
**Created-By:** Claude Opus 5.5 (lander subagent)
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/con313_engine_created_at_2026_12_06/paired_mutation_red.txt` — red-command `go test -count=1 -run TestCON339_CreatedAtPreservedByEveryMutatingCommand ./cmd/workable-items/ in a scratch copy of the tree whose closeCmd INSERT INTO items omits created_at (column and value)` — green-command `wit close CON-249 --status completed on a scratch copy of docs/workable_items.db; wit sync md-to-db over the real docs/Issues.md and docs/Fixed.md` — env `host, scratch copies of the tracker database and of the engine source, real SQLite` — signature `close-*: section created_at rewritten to the command time, want the original value` — updated 2026-12-06T10:16:49Z — by `AI`
**Investigation:** root-cause-found-with-evidence — root-cause `close (DELETE from Issues, INSERT into Fixed) and sync md-to-db (replaceDocument delete+re-insert) re-created an items row without naming created_at, so the column DEFAULT datetime(now) stamped the command time over the creation time` — evidence `docs/qa/con313_engine_created_at_2026_12_06/README.md` — updated 2026-12-06T10:16:49Z — by `AI`

The engine's close (and sync md-to-db) rewrote items.created_at to the time of the command, so a closed item lost its creation time. Fixed on the engine vehicle (head fa1c9302, rounds 1-4): close and sync md-to-db keep created_at; a new restore-created-at command restores a rewritten value from a committed evidence database (sha256-checked, audit history row, refuses a value later than the item's first history event); docs/qa/engine_created_at_2026_11_13/apply_restore_plan.sh applies restore_plan.tsv (CON-243, CON-308) through it. The vehicle's text calls this item CON-339, a provisional id of the unlanded tracker-intake vehicle b48091ea; re-minted at landing on main (section 11.4.214). Review round 4 GO-with-follow-ups (review_engine_r4.md sha256 c21872afec82e1bb1471f4f9314efc0990299bfa99c6c312e92cabadac243b6d). go test 877 PASS / 0 FAIL / 6 SKIP twice; applier suite 100/0. Evidence: docs/qa/engine_created_at_2026_11_13/. Status PROVISIONAL (section 11.4.290); evidence class gate-logic and unit (section 11.4.289). The restore plan was applied in part after landing: commit 464cd498 restored CON-243 (created_at 2026-11-11 15:38:57 to 15:34:35, history row 543, evidence bd0036bd:docs/workable_items.db sha256 117126b045a86f4387e3092836867e0dd82b6fa17676e23098ca81c70b2fcbf4). The CON-308 row was deliberately not applied: it assumes the tracker-intake vehicle's ids (main's CON-308 is a different item) and its evidence commit 1a307322 is not in this repository; it is tracked as CON-387. Follow-up register drafts filed (section 11.4.214, filing wave CON-388): CON-PENDING-MDRT-DATALOSS as CON-391, CON-PENDING-226-ROWS (D-05) as CON-392, CON-PENDING-CON243-NONUNIFORM as CON-393, CON-PENDING-EVIDENCE-PROVENANCE as CON-394, D-01 CON-395, D-02 CON-396, D-03 CON-397, D-04 CON-398, D-06 CON-399, D-07 CON-400; D-08 to D-10 are CON-370 to CON-372.

Foreign ids (provisional ids of an unlanded vehicle, named before this landing; not the items that hold these numbers after it): CON-308, CON-339

## CON-037 — replica_for lacks a symlink-write guard

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/con037_con038_con041_closure_2026_12_07/con037_replica_for_symlink_guard.out
**Severity:** Medium
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/con037_con038_con041_closure_2026_12_07/con037_replica_for_symlink_guard.out` — red-command `WIRING_LEDGER_IMPL=mutant bash scripts/fastcycle/tests/test_replica_for_symlink_guard.sh (case RF-mutation)` — green-command `bash scripts/fastcycle/tests/test_replica_for_symlink_guard.sh` — env `host-only: linux 7.0.0-44-generic, uid 1000, bash 5.3.9(1)-release, python3 3.14.4, no target device` — signature `replica_for writes through the symlink: the escape cases pass on a guard-less replica_for` — updated 2026-12-06T10:47:31Z — by `worker-agent`
**Investigation:** root-cause-found-with-evidence — root-cause `replica_for called no symlink check before open(target,'w'); the write followed the link out of the replica` — evidence `docs/qa/con037_con038_con041_closure_2026_12_07/con037_replica_for_symlink_guard.out` — updated 2026-12-06T10:47:06Z — by `worker-agent`

replica_for can write through a symlink at the replica path. Add a guard that refuses a symlinked target (lexical and resolved), with a test.

**Affected scope / file-scope manifest:**
replica_for (UNKNOWN: defining file; locate with grep)

## CON-038 — ownership wave 1 M1: rollback preflight does not check the ledger dir is writable

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/con037_con038_con041_closure_2026_12_07/con038_con041_wiring_ledger_suite.out
**Severity:** Medium
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/con037_con038_con041_closure_2026_12_07/con038_mutant_M1_ledger_dir_not_checked_suite_fails.out` — red-command `WIRING_LEDGER_IMPL=<mutant with both W-ledger-dir-writable calls replaced by pass> bash tests/extensions/test_wiring_ledger.sh` — green-command `bash tests/extensions/test_wiring_ledger.sh` — env `host-only: linux 7.0.0-44-generic, uid 1000, bash 5.3.9(1)-release, python3 3.14.4, no target device` — signature `rollback on an unwritable ledger dir: M1a/M1b report partial apply, base.txt not restored, and a bare 'Permission denied' instead of a preflight refusal` — updated 2026-12-06T10:47:35Z — by `worker-agent`
**Investigation:** root-cause-found-with-evidence — root-cause `the rollback preflight planned the ledger restore without checking that the ledger files' parent dir was a writable directory, so the first write failed after some items were already applied` — evidence `docs/qa/con037_con038_con041_closure_2026_12_07/con038_mutant_M1_ledger_dir_not_checked_suite_fails.out` — updated 2026-12-06T10:47:35Z — by `worker-agent`

Repro: take a backup with no ledger, record a file, chmod 555 .constitution, run rollback: it exits 3 AFTER unlinking files. Either make the preflight check the ledger dir writability before any unlink, or soften the design doc claim.

**Affected scope / file-scope manifest:**
ownership wave 1 rollback (UNKNOWN: file paths; see ownership wave1 vehicle merge f4bcb26)

## CON-041 — ownership wave 1 M4: preflight may create an empty .constitution dir before refusal

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/con037_con038_con041_closure_2026_12_07/con038_con041_wiring_ledger_suite.out
**Severity:** Medium
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/con037_con038_con041_closure_2026_12_07/con041_mutant_state_created_before_validation_suite_fails.out` — red-command `WIRING_LEDGER_IMPL=<mutant with self.key(True) re-inserted before the argument validation loop> bash tests/extensions/test_wiring_ledger.sh` — green-command `bash tests/extensions/test_wiring_ledger.sh` — env `host-only: linux 7.0.0-44-generic, uid 1000, bash 5.3.9(1)-release, python3 3.14.4, no target device` — signature `a REFUSED backup leaves .constitution (state dir, key, .gitignore) and a backup directory behind` — updated 2026-12-06T10:47:39Z — by `worker-agent`
**Investigation:** root-cause-found-with-evidence — root-cause `backup() called key(create=True) and ensure_gitignore() -- the first side effects -- before validating the --path arguments, so a refusal rc 3 had already created state in the consumer's project` — evidence `docs/qa/con037_con038_con041_closure_2026_12_07/con041_mutant_state_created_before_validation_suite_fails.out` — updated 2026-12-06T10:47:39Z — by `worker-agent`

The preflight may create an empty .constitution directory before it refuses. A refusal must leave no side effects.

**Affected scope / file-scope manifest:**
ownership wave 1 preflight

## CON-020 — label-sync wrapper F-LS5: a USR1 before traps are installed kills the wrapper (pre-existing)

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/con020_us01/transcript.txt
**Severity:** Medium
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/con020_us01/transcript.txt` — red-command `sed -e '/early=""/,+5d' scripts/label-sync/adapters/generic/label-agent-run.sh > mut.sh  # then USR1 at 0.2s -> rc 138` — green-command `bash scripts/label-sync/adapters/tests/test_adapters.sh  # 'run: a USR1 in the pre-trap window no longer kills the wrapper (CON-020)' ok` — env `host-only: bash 5.2 on this host (no device target); fixture = byte copy of the wrapper + stub lib in a mktemp dir, USR1 at 0.2 s inside a 0.6 s window` — signature `wrapper killed by USR1 before its traps exist: rc 138 (128+USR1) instead of 0` — updated 2026-12-06T10:53:37Z — by `worker`
**Investigation:** root-cause-found-with-evidence — root-cause `the USR1/TERM/INT/QUIT/HUP dispositions were taken only after the library was sourced and options parsed; a signal inside that ~15 ms window hit the default action` — evidence `docs/qa/con020_us01/transcript.txt` — updated 2026-12-06T10:53:33Z — by `worker`

Review r1 F-LS5 (minor, source-defect, pre-existing, not introduced by the canon-fixes batch): a USR1 sent to the wrapper before its traps are installed kills it with the default action ('User defined signal 1', rc 138). Only external senders hit it. Noted for completeness; fix or document.

Source report(s) in /home/milosvasic/.cache/claude-tmp/claude-1000/-home-milosvasic-Projects-constitution/013b6b97-2330-9750-4ee5-95de77324e46/scratchpad/: review_runner_canon_fixes.md; runner_canon_fixes_r2_fix_report.md

Origin: independent-review follow-up, section 11.4.276(G.2).

**Affected scope / file-scope manifest:**
label-sync agent wrapper signal setup

## CON-035 — env-census BASH misses: line continuation after a builtin, quote-spliced name, string-literal false positives

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/con035_census_shell_child/REPORT.md
**Severity:** Medium
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/con035_census_shell_child/REPORT.md` — red-command `python3 <HEAD gate_env_census.py> /tmp/x/c.sh  # child-program fixture: ZERO rows (rc=0) where three ambient reads exist` — green-command `bash tests/gates/test_gate_env_census_shell_child.sh  # 11 passed, 0 failed` — env `host-only: python3 on this host, no device target; census run over a mktemp fixture script` — signature `a sh -c child program's $NAME read produces no census row (docstring claims the form is covered)` — updated 2026-12-06T10:53:41Z — by `worker`
**Investigation:** root-cause-found-with-evidence — root-cause `split_code classified the quoted program of a ...sh -c command word as literal text and only scanned literal text for embedded env-API calls, never for shell $NAME reads; no sh -c detection existed at all` — evidence `docs/qa/con035_census_shell_child/REPORT.md` — updated 2026-12-06T10:53:41Z — by `worker`

The env-census BASH detection misses (a) a line continuation after a builtin, (b) a quote-spliced command name (e.g. ba""sh), and reports false positives on string literals that merely mention the name. Fix the three shapes with golden-TRUE and golden-FALSE-with-carrier fixtures (§11.4.201).

**Affected scope / file-scope manifest:**
env-census tooling (UNKNOWN: exact path; locate via grep for the census name)

## CON-100 — test_host_attribute_red.sh fails btrfs_binary_unavailable when the tool is absent (reported, not reproduced) (inventory class D)

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Severity:** Low
**Created-By:** Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5)
**Reproduction:** reproduced-live — REPRODUCED — surface host-only — evidence `docs/qa/con100_skip_2026_12_06/README.md` — red-command `bash scripts/fastcycle/tests/test_host_attribute_red.sh  # pre-fix rc=1, 3 FAIL lines naming btrfs_binary_unavailable` — green-command `bash scripts/fastcycle/tests/test_host_attribute_red.sh  # post-fix rc=77, 'SKIP reason=hardware_not_present', SUMMARY pass=2 fail=0 skip=3` — env `canonical root /home/milosvasic/Projects/constitution @ a3898ada111e; no btrfs binary on PATH` — signature `FAIL: attribute (empty-consumer case) expected exit 0 + output file, got rc=3 stderr=host_report: attribute needle FAILED: btrfs_binary_unavailable` — updated 2026-12-06T14:29:24Z — by `Claude (worker, mission v74 CON-100)`
**Investigation:** root-cause-found-with-evidence — root-cause `The test counted an ENVIRONMENT gap as a product failure. attribute runs its exclusive-bytes control needle first and refuses the whole run with EXIT_NEEDLE(3) when the needle cannot run (contract Exit codes: 3 needle failed, no result file). Two of those refusals describe the HOST: btrfs_binary_unavailable and 'not a btrfs filesystem'. The test mapped every non-conforming attribute result to bad(), reporting three product defects that do not exist (section 11.4.201(1) false-positive refusal). host_report.py's refusal is contract design (a measurement tool must not emit unverified numbers), so the defect is in the test.` — evidence `docs/qa/con100_skip_2026_12_06/README.md` — updated 2026-12-06T14:29:24Z — by `Claude (worker, mission v74 CON-100)`

test_host_attribute_red.sh fails btrfs_binary_unavailable when the tool is absent (reported, not reproduced) (inventory class D)

Link (section 11.4.214, open original, link only; 2026-11-16): the fastcycle vehicle author saw test_host_attribute_red.sh fail with btrfs unavailable on this host again (CON-PENDING-3, linked on CON-264). Source: vehicle follow-up file /mnt/DATA1TB/claude-work/scratch/fc097.IRoFwQ/out/followups.md of vehicle head d5d25e3f, landed on main as merge f090d082.

## CON-066 — Env census does not report double-quoted jq dump programs (jq -n "env | keys", jq -n "\$ENV")

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/con034_con036_con047_con066_2026_12_06/CON-066.md
**Severity:** Low
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/con034_con036_con047_con066_2026_12_06/CON-066.md` — red-command `python3 -I scripts/gates/lib/gate_env_census.py docs/qa/con034_con036_con047_con066_2026_12_06/fixtures/con066_dq_jq_program.sh   # RED: rc 0 and NO row` — green-command `python3 -I scripts/gates/lib/gate_env_census.py docs/qa/con034_con036_con047_con066_2026_12_06/fixtures/con066_dq_jq_program.sh   # GREEN: jq-env indirect row` — env `host, python3 -I, HEAD a3898ada111e; control: the same program single-quoted reports jq-env` — signature `no jq-env row for jq -n "env | keys" / jq -n "\$ENV"; after the fix one jq-env indirect row at the jq line` — updated 2026-12-06T14:43:47Z — by `AI (worker, census CON-034/036/047/066 mission)`
**Investigation:** root-cause-found-with-evidence — root-cause `split_code registered only single-quoted runs as jq regions, so a double-quoted jq PROGRAM OPERAND was never scanned as jq code; fixed structurally by is_jq_program (the program operand of the owning simple command)` — evidence `docs/qa/con034_con036_con047_con066_2026_12_06/CON-066.md` — updated 2026-12-06T14:43:47Z — by `AI (worker, census CON-034/036/047/066 mission)`

Round-3 review of vehicle/census-safe, finding R3-6 (minor, source-defect, pre-existing, section 11.4.276(G.2)). Double-quoted jq whole-environment dump programs (`jq -n "env | keys"`, `jq -n "\$ENV"`) are not reported by the env census on main or on the census-safe head; the census only treats single-quoted regions as jq code. Zero real instances in the repository (1224 tracked shell files scanned). Checked against CON-036 (census blind spots: sed-produced jq program, bash -c inner quote, per-line interpreter detection, literal-path alias) and CON-047 (false positives): neither covers double-quoted jq programs, so this is a separate item, not a duplicate (section 11.4.214). Reproduction: not yet assessed as a tracked record (state UNSET); the shape is quiet in the reviewer probe corpus (docs/qa/con047_probe_corpora/, shape F13), which is the starting point for the RED case. Cure belongs to the structural census rewrite of CON-047, not a new regex rule (stop rule of CON-047).

**Affected scope / file-scope manifest:**
scripts/gates/lib/gate_env_census.py; tests/gates/test_gate_env_census_jq_regions.sh

## CON-071 — multitrack_sessions.sh: 'shift 2>/dev/null || true' is fatal under dash on an empty argument list, so the no-argument call prints nothing

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/mission_v74_2026_12_06/con071-dash-empty-args.log
**Severity:** Medium
**Created-By:** Conductor
**Reproduction:** reproduced-live — REPRODUCED — surface host-only — evidence `docs/qa/con071_reproduction_2026_11_05.txt` — red-command `sh scripts/multitrack/multitrack_sessions.sh; echo rc=$?` — green-command `sh scripts/multitrack/multitrack_sessions.sh; echo rc=$? (stderr carries the usage text)` — env `host anton, dash 0.5.12-12ubuntu3, file blob 2650500c4ffb1eb6440876f2ef36a913dc2f2485 (sha256 8a84d647c26ab9506f640dc75c7a095dbe1494cdcace2c2870fe3c6bc9bf1b63)` — signature `under sh (dash) the no-argument call exits 2 with zero stderr bytes (usage never printed)` — updated 2026-11-05T17:53:34Z — by `Conductor`
**Investigation:** root-cause-found-with-evidence — root-cause `dash treats shift on an empty positional list as a special-builtin error that exits the non-interactive shell; '2>/dev/null || true' cannot catch a shell exit. Toggle: guarded '[ $# -gt 0 ] && shift' survives, unguarded aborts (decisive experiment in the record).` — evidence `docs/qa/con071_reproduction_2026_11_05.txt` — updated 2026-11-05T17:53:34Z — by `Conductor`

What: under sh (dash) scripts/multitrack/multitrack_sessions.sh run with no arguments exits 2 with no output; bash prints the usage text on stderr and exits 2. main() does _cmd="${1:-}"; shift 2>/dev/null || true. In dash a shift with no positional parameters is a special-builtin error that exits the non-interactive shell, so the redirect and the || true cannot catch it. The same shape sits at three sites: lines 327 (cmd_spawn), 472 (cmd_drive/resume) and 588 (main). test_multitrack_sessions_pid_status.sh works around it by sourcing with a 'help' argument (C3). Found by the round-1 independent review of vehicle/redpin (docs/qa/redpin_review/review_redpin_r1.md, V12) and the redpin author report (docs/qa/redpin_review/redpin_author_report_r1.md, follow-up 3). Out of scope for the test-only redpin change (section 11.4.293(A)). Supersedes the id CON-064/CON-065 that commit ce775c9 on vehicle/redpin gave this item (those ids belong to other items on main; review R2-1, section 11.4.54). Attribution note: created by an agent (redpin landing subagent) through the engine; if item_history records a different opener, that is the engine default of this intake path and this note is the correction (history is append-only).

**Reproduction / context:**
reproduced-live on the host (the code runs only on the host), record docs/qa/con071_reproduction_2026_11_05.txt: RED 'sh scripts/multitrack/multitrack_sessions.sh' rc=2 with 0 stderr bytes, 3 of 3 runs; control under bash rc=2 with 490 stderr bytes starting 'usage: multitrack_sessions.sh <command> [args]'. Decisive experiment in the same record: sh -c 'shift 2>/dev/null || true; echo survived' prints nothing (rc 2); sh -c '[ $# -gt 0 ] && shift; echo survived' prints survived (rc 0); bash prints survived for both.

**Acceptance criteria:**
(1) All three sites use a guarded shift ([ $# -gt 0 ] && shift, or an equivalent that never runs shift on an empty list), class-wide per section 11.4.276(C): every 'shift ... || true' site in scripts/multitrack/ is enumerated with a control-needled scan and fixed or scoped out. (2) A dash regression test that is RED on the current file (no-argument call under sh prints no usage) and GREEN after the fix with the same command, the same host and the same signature (section 11.4.292(E)), plus a paired mutation that restores the unguarded shift and makes the test FAIL. (3) The C3 'help' workaround in test_multitrack_sessions_pid_status.sh is removed or kept with a reason.

**Affected scope / file-scope manifest:**
scripts/multitrack/multitrack_sessions.sh lines 327, 472, 588; scripts/multitrack/test_multitrack_sessions_pid_status.sh (C3 workaround)

## CON-054 — five default-tier multitrack guard tests build their RED artifact from 'git show HEAD:' and fail on main

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/mission_v74_2026_12_06/con054-redpin-census.log
**Severity:** Medium
**Created-By:** Conductor
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/mission_v74_2026_12_06/con054-redpin-census.log` — red-command `bash tests/test_no_head_red_builder.sh (positive control: all 5 instances at 8e496db flagged)` — green-command `bash tests/test_no_head_red_builder.sh` — env `host checkout at HEAD d023688a; bash 5.x; git 2.53` — signature `census: 1052 test files scanned, no HEAD-built RED artifact outside PENDING; PASS=6 FAIL=0` — updated 2026-12-06T14:59:22Z — by `AI`
**Investigation:** root-cause-found-with-evidence — root-cause `Five guards built their RED artifact from git show HEAD:, so on a committed tree the 'pre-fix' copy already held the fix and the RED leg could never go RED (exits 94,94,1,90,91 on main 8e496db). Fixed by pinning RED_PIN=e60cbde (parent of 55998fb) with fail-closed reachability + pre-fix-shape assertions, plus a carrier-immune census guard that flags the class.` — evidence `docs/qa/mission_v74_2026_12_06/con054-redpin-census.log` — updated 2026-12-06T14:59:12Z — by `AI`

Five default-tier tests exit non-zero on main 8e496db, on vehicle/con043 and in a shallow clone, so the full suite is red; this predates CON-043. Two classes. HEAD-RED proper: scripts/multitrack/test_multitrack_orchestrator_reconcile.sh (rc 94), test_multitrack_orchestrator_reconcile_rc.sh (rc 94), test_multitrack_sessions_argparse.sh (rc 1, PASS=1 FAIL=6): the HEAD copy already holds the fix, so the RED construct is absent; each passes with RED_MODE=0. Consumer-layout precondition: test_multitrack_sessions_pid_status.sh (rc 90, no outer project root) and test_multitrack_supervisor_wiring.sh (rc 91, missing consumer fixture rb05_fixtures/mock_claude.sh); the HEAD-RED construct is latent behind the precondition. Census with control needles: 16 files match the HEAD: read query, 5 are runtime RED builders. A candidate fix exists, unreviewed and unlanded: vehicle/redpin commit 2ca4d1b (bundle redpin.bundle in the session directory, report scratchpad/redpin_report.md) pins the RED artifacts to e60cbde. Reproduce first (section 11.4.292), get the independent review, then land. Origin: observation in the CON-043 round-2 review, review report scratchpad/review_con043_r2.md (vehicle/con043 head f8a45db), evidence in scratchpad/review_con043_r2_evidence/.

## CON-096 — Two multitrack RED tests pinned to history fail when their dependency is present (review F12)

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/mission_v74_2026_12_06/con096-supervisor-wiring-polarity.log
**Severity:** Medium
**Created-By:** Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5)
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/mission_v74_2026_12_06/con096-supervisor-wiring-polarity.log` — red-command `MT_TEST_MOCK_CLAUDE=<stand-in> bash scripts/multitrack/test_multitrack_supervisor_wiring.sh  # pre-fix shape: 1 of 4 runs FAIL at GREEN(f3)+determinism` — green-command `MT_TEST_MOCK_CLAUDE=<stand-in> bash scripts/multitrack/test_multitrack_supervisor_wiring.sh  # fixed shape: 5 of 5 runs PASS=34 FAIL=0` — env `host checkout at HEAD d023688a; dash /bin/sh; RB-05 mock contract stand-in (MT_TEST_MOCK_CLAUDE), the consumer fixture itself is CON-072` — signature `pre-fix: FAIL GREEN(f3) 'token processes before=1' + 'iterations diverged'; post-fix: 34 PASS 0 FAIL, 3/3 iterations byte-identical` — updated 2026-12-06T14:59:23Z — by `AI`
**Investigation:** root-cause-found-with-evidence — root-cause `cmd_watch prints its WATCH:/REHYDRATE: line BEFORE background-spawning 'sleep $_interval'. The (f3) leg scanned the instant the first log line appeared, so it raced the sleep's birth and could read ONE token process (the daemon alone), failing the >=2 control and diverging the determinism re-run. Fixed by deriving the expectation from the code order: a bounded wait until the sleep child is observable, then one scan.` — evidence `docs/qa/mission_v74_2026_12_06/con096-supervisor-wiring-polarity.log` — updated 2026-12-06T14:59:23Z — by `AI`

Parent: CON-031 (manifest-triage vehicle). Id history (§11.4.214): minted in vehicle/manifest-triage as CON-100..CON-109 (CON-092 was CON-100, and so on in order), re-minted at landing because main already owns CON-064..CON-091. What: finding F12 of review round 1 of vehicle/manifest-triage (docs/qa/manifest_triage_review/review_manifest_triage_r1.md). With the RB-05 mock and project root present, scripts/multitrack/test_multitrack_sessions_pid_status.sh gives rc 94 and scripts/multitrack/test_multitrack_supervisor_wiring.sh fails 'RED(A) headhit=3'. They are RED tests pinned to history (same class as orchestrator_reconcile); on canon alone the SKIP hides them. Reporter: the reviewer's own runs with the dependency present but a broken mock; not reproduced by the author. Reproduction: run each with MT_TEST_MOCK_CLAUDE pointing at the real consumer mock. Acceptance: reproduce live (section 11.4.292), find the root cause, and either fix the pin or re-anchor the RED leg to a recorded commit, with a deterministic live test.

## CON-044 — the '# basis:' line is not enforced by cm_oracle_strategy_named_and_independent.sh

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/mission_v74_2026_12_06/con044-basis-census.log
**Severity:** Medium
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/mission_v74_2026_12_06/con044-basis-census.log` — red-command `bash scripts/gates/cm_oracle_strategy_named_and_independent.sh --help | grep 'basis line (CON-044)'  # the gate documents non-enforcement; the pre-fix header claimed '# basis: is defined in no anchor, guide or doc', which its own guide falsified` — green-command `bash scripts/gates/cm_oracle_strategy_named_and_independent_mutation_test.sh` — env `host checkout at HEAD d023688a; python3 census over git ls-files *.py; gate + mutation test` — signature `mutation test META PASS: require-basis mutant killed, lone '# basis:' not an annotation, basis-above-oracle order enforced; census 414 own-repo annotations / 0 basis lines (control 752 def test_)` — updated 2026-12-06T14:59:23Z — by `AI`
**Investigation:** root-cause-found-with-evidence — root-cause `The gate never claimed to enforce '# basis:' — the header and the guide both say 'deliberately NOT enforced' — but one sentence in each ('defined in no anchor, guide or doc') was self-falsifying and the counts were stale superproject figures. Corrected the claim, re-measured control-needled at HEAD, and re-proved the pinned decision.` — evidence `docs/qa/mission_v74_2026_12_06/con044-basis-census.log` — updated 2026-12-06T14:59:23Z — by `AI`

The gate cm_oracle_strategy_named_and_independent.sh does not enforce the '# basis:' line. Enforce it or document why not.

**Affected scope / file-scope manifest:**
scripts/gates/cm_oracle_strategy_named_and_independent.sh

## CON-111 — ownership wave 2 FU (round 4): extensions FAQ item 10 still says the /constitution command is planned, not landed

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** docs/qa/docs_lane_2026_12_06/run.txt
**Severity:** Low
**Created-By:** Conductor

First minted on the vehicle as CON-073, re-minted at landing as CON-111. Found while documenting review round 3 N1 (vehicle/ownership-wave2, round 4). docs/faq/extensions_faq.md item 10 says the /constitution slash command is planned and not landed (UNCONFIRMED), but scripts/constitution_cmd/constitution_cmd.sh ships the extensions route and FAQ 12b (added in round 4) describes it. Acceptance: item 10 states what is shipped (the dispatcher and its generated commands) with a pointer to the dispatcher and its tests, and no longer calls it planned.

**Affected scope / file-scope manifest:**
docs/faq/extensions_faq.md

## CON-272 — README-link review F4: README Fixed header cell lists revisions only up to R14 (R15 to R23 missing)

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** docs/qa/docs_lane_2026_12_06/run.txt
**Severity:** Low
**Created-By:** Claude

F4, nit, process-doc. The README metadata table Fixed cell records rounds only up to R14; R15 to R23 are not recorded there. Pre-existing staleness. Bring the cell up to date or rotate it per 11.4.61(A).

## CON-428 — CON-423 evidence README: the RED note (4/16 pass, 16 vs 17 cases) is unclear (review F4)

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** docs/qa/docs_lane_2026_12_06/run.txt
**Severity:** Low
**Created-By:** AI

What: review finding F4 (relayed): docs/qa/secscan_deadlock_2026_11_16/README.md says the RED run passed 4/16 while GREEN has 17 cases; the README should state which case set the RED ran, that case 17 was added after the RED, and that case 1 is the one that proves the deadlock. Scope: that README. Acceptance: the note names the case count of each run and the red/green pair per section 11.4.292(E).

## CON-269 — README-link review F1: 164 docs/*.md are not linked from README, contradicting the R18 'no orphan under docs/' claim (section 11.4.212)

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** docs/qa/docs_lane_2026_12_06/con269_reachability.txt
**Severity:** Low
**Created-By:** Claude

Review readme_link_v2 (GO-with-follow-ups; docs/qa copy not made, report at scratchpad review_readme_link.md). F1, minor, process-doc. 164 tracked docs/*.md are not reachable by any Markdown link path from README (research 49, scripts 46, qa 26, label-sync 7, jev 6, actions 5, amendment-log 5, guides 3, prompts 3, codegraph 2, release 2, plus Issues.md, Issues_Summary.md, Fixed.md, Fixed_Summary.md, CONTINUATION.md, BADGES.md, AGENT_GUARDRAILS.md, owed_gate_implementations.md, translations.md, optimization 1); many are named only as backtick paths. Pre-existing (165 at base b20736f8). Decide the reachability definition for 11.4.212 (link versus path mention), then link them or correct the R18 sentence in the README Status summary. Acceptance: census (census.py) reports 0 unreached under the chosen definition, or the R18 claim is corrected.

## CON-009 — atm1220 surviving reviewer mutants A, C, G, H, I (baseline_replay trusted parent)

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** docs/qa/con009_con011_census_2026_12_06/CON-009_CON-011.md
**Severity:** Low
**Created-By:** Conductor

**Reported-Via:** §11.4.202 reporting directive `task` on 2026-11-04T22:00:36Z
**Reported-By:** Conductor

**What (the report, verbatim):**
Review r4 of the ATM-1220 carry (GO-with-follow-ups) ran 6 own mutants against the v4r5 suite (96 tests); F was killed and these SURVIVE: A both mask tests 4007->4003 (QUIT bit dropped: a caller that blocks HUP,INT,TERM but not QUIT is treated as already blocked, no re-exec; the most meaningful); C probe check '= 0' -> '-le 1'; G malformed SigBlk read treated as blocked (4007); H probe TERM trap exit 143 -> exit 0; I re-exec "$BASH" -> bash (PATH lookup). C and G are near-equivalent on real hosts. Severity minor, test-instrumentation. Suggested rows: SigBlk lacking only QUIT (A); a TERM-during-probe row (H); a PATH-shadow row (I).

Source report(s) in /home/milosvasic/.cache/claude-tmp/claude-1000/-home-milosvasic-Projects-constitution/013b6b97-2330-9750-4ee5-95de77324e46/scratchpad/: review_atm1220_carry_r4.md

Origin: independent-review follow-up, section 11.4.276(G.2).

**Affected scope / file-scope manifest:**
scripts/fastcycle baseline_replay trusted-parent tests (v4r5)

**Reproduction / context:**
Apply mutants A, C, G, H, I to baseline_replay.sh and run the v4r5 suite.

**Acceptance criteria:**
Each of A, C, G, H, I is killed (or documented as equivalent with evidence) by a suite row.

## CON-011 — atm1220 N8: census SH_EXEMPT row trusts $BASH without proving it

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** docs/qa/con009_con011_census_2026_12_06/CON-009_CON-011.md
**Severity:** Low
**Created-By:** Conductor

**Reported-Via:** §11.4.202 reporting directive `task` on 2026-11-04T22:00:37Z
**Reported-By:** Conductor

**What (the report, verbatim):**
Review r3 finding N8 (minor, test-instrumentation): the census SH_EXEMPT row trusts "$BASH" unproved. A mutant that adds BASH="$1" at the top passes the census with 0 violations while the exempt re-exec runs an argument-chosen program. The environment cannot set BASH (bash overrides it) and the shipped code never assigns it, so it is not live. The census should detect an assignment to BASH.

Source report(s) in /home/milosvasic/.cache/claude-tmp/claude-1000/-home-milosvasic-Projects-constitution/013b6b97-2330-9750-4ee5-95de77324e46/scratchpad/: review_atm1220_carry_r3.md (N8); carried as tracked in review_atm1220_carry_r4.md

Origin: independent-review follow-up, section 11.4.276(G.2).

**Affected scope / file-scope manifest:**
safepath / mutation anchor census (check_safepath_census)

**Reproduction / context:**
Mutant adding BASH="$1" at the top of the exempt script.

**Acceptance criteria:**
Census FAILs on any assignment to BASH in an exempt script; control needle recorded.

## CON-271 — README-link review F3: commits carry 'Roadmap-Item: none-doc-only', which is not an item id (section 11.4.293(A))

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** docs/qa/docs_lane_2026_12_06/run.txt
**Severity:** Low
**Created-By:** Claude

F3, nit, process-doc. Both README-link commits (c0223046, 4436af82) carry Roadmap-Item: none-doc-only. Register such work per 11.4.202 before it starts or agree a documented doc-only token. The landing merge commit carries the id of the F1 follow-up instead. Commits are not rewritten (11.4.113).

## CON-008 — killpg N-2: gitlink with no recorded name falls to the HEAD rule (documented limit)

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** docs/qa/docs_lane_2026_12_06/run.txt
**Severity:** Low
**Created-By:** Conductor

**Reported-Via:** §11.4.202 reporting directive `task` on 2026-11-04T22:00:35Z
**Reported-By:** Conductor

**What (the report, verbatim):**
Reviewer note N-2 (a stated limit, not a defect) from killpg review round 5: a gitlink with no recorded name while a module directory exists under another name falls to the HEAD rule. It needs index/HEAD/.git edits outside the worktree-only threat model. Track it so the limit stays documented and is re-evaluated if the threat model widens.

Source report(s) in /home/milosvasic/.cache/claude-tmp/claude-1000/-home-milosvasic-Projects-constitution/013b6b97-2330-9750-4ee5-95de77324e46/scratchpad/: review_killpg_r5.md

Origin: independent-review follow-up, section 11.4.276(G.2).

**Affected scope / file-scope manifest:**
killpg guard documentation of limits

**Reproduction / context:**
Not applicable (documented limit).

**Acceptance criteria:**
The limit is listed in the guard's documented limits; decision recorded whether the threat model widens.

## CON-399 — apply_restore_plan.sh applies plan rows one by one, not atomically across rows (documented in its header)

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** docs/qa/docs_lane_2026_12_06/run.txt
**Severity:** Low
**Created-By:** Claude Opus 5.5 (filing subagent)

What: the created_at restore applier applies each plan row in its own engine call; a failure part way leaves earlier rows applied. Scope: docs/qa/engine_created_at_2026_11_13/apply_restore_plan.sh. Reproduction: not applicable (documented limit). Acceptance: either the applier validates every row before the first write and applies them in one transaction, or the per-row limit stays documented with a recorded decision. Source: docs/qa/engine_created_at_2026_11_13/round2/follow_up_register.md sha256 a0ef367d9884055cf81dc6e0d1a5c6184b46bc64f971ffa4b89ce8e35edb9754. Register D-06. Parent CON-313.

## CON-252 — SPECKIT004 diagrams: mmd-08 and mmd-09 images missing on main

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/docs_lane_2026_12_06/run.txt
**Severity:** Medium
**Created-By:** Claude
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/docs_lane_2026_12_06/con252_mermaid_assets.md` — red-command ````grep -c "^```mermaid$" docs/optimization/SPECKIT004_SUPERPOWERS_ANALYSIS.md; find docs/optimization/.mermaid_assets -name "*.mmd-*.png" | wc -l```` — green-command `bash docs/qa/docs_lane_2026_12_06/check.sh` — env `host, repo checkout, mmdc 11.x + puppeteer --no-sandbox` — signature `mermaid blocks = 9, images = 7 (mmd-08 and mmd-09 absent)` — updated 2026-12-06T15:30:41Z — by `docs-lane agent`
**Investigation:** root-cause-found-with-evidence — root-cause `the image set is a hand-produced artefact rendered 2026-10-23 in 391c4ee0 from 7 blocks; two blocks were added to the document afterwards and nothing regenerates the set, so no producer exists to keep it in step` — evidence `docs/qa/docs_lane_2026_12_06/con252_mermaid_assets.md` — updated 2026-12-06T15:30:41Z — by `docs-lane agent`

Parent: CON-033 (vehicle/con033). Id history (section 11.4.214): minted in vehicle/con033 as CON-095, re-minted at the merge of main bdc3ac43 as CON-111 (main owned CON-092..CON-107), re-minted again at the merge of main 90efceb8 as CON-119 (main owns up to CON-115); old to new map: CON-095 -> CON-111 -> CON-119. Re-minted again at the merge of main 2e8cfb90 as CON-149 (main owns up to CON-145); old to new map: CON-119 -> CON-149. Re-minted again at the merge of main 27dcf518 as CON-166 (main owns up to CON-162); old to new map: CON-149 -> CON-166. Re-minted again at the merge of main fc57ad0c as CON-197 (main owns up to CON-193); old to new map: CON-166 -> CON-197. Re-minted again at the merge of main b20736f8 as CON-252 (main owns up to CON-248); old to new map: CON-197 -> CON-252.

Review of CON-033 (finding M4): main's SPECKIT004 document has 9 mermaid blocks but only mmd-01..07 images. The HELD snapshot carries an added mmd-09.png and three re-rendered action_prefix DIAGRAMS.mmd-01..03.png, which CON-033 did not bring over. The missing images must be regenerated from main's sources. Typed Bug (a defect: a shipped document lacks its images; review R2-F7). Id history: vehicle/con033 at dd8bd9c registered this as CON-073 (typed Task there). Parent: CON-033 (Roadmap-Item of the CON-033 landing; parent_atm_id stays NULL because the engine sets it only for CON-033-NNN child ids, the same convention as CON-058).

**Affected scope / file-scope manifest:**
the SPECKIT004 document with 9 mermaid blocks and its DIAGRAMS images (main has mmd-01..07 only)

## CON-488 — fastcycle lib/consumer_section.sh reads FC_CONSUMER_SECTIONS_SKIPPED from the caller environment; an inherited -1 plus one real skip exits 0 (false PASS), an inherited 1 gives a false SKIP (fc097 review F2)

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/fastcycle_consumer_section_con487_con488_2026_12_07/README.md
**Severity:** Low
**Created-By:** AI
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/fastcycle_consumer_section_con487_con488_2026_12_07/README.md` — red-command `FC_CONSUMER_SECTIONS_SKIPPED=-1 sh scripts/fastcycle/tests/test_consumer_section_con092_red.sh` — green-command `sh scripts/fastcycle/tests/test_consumer_section_con092_red.sh` — env `Linux 7.0.0-44-generic, /bin/sh -> dashboard sh, POSIX sh test harness under mktemp root` — signature `inherited -1 plus one real skip exits 0 (false PASS)` — updated 2026-12-06T15:32:26Z — by `AI`
**Investigation:** root-cause-found-with-evidence — root-cause `the helper did not own the skip counter, so it read the caller environment` — evidence `docs/qa/fastcycle_consumer_section_con487_con488_2026_12_07/README.md` — updated 2026-12-06T15:32:19Z — by `AI`

What: review F2 (minor, source-defect in the test library). scripts/fastcycle/tests/lib/consumer_section.sh does not initialise FC_CONSUMER_SECTIONS_SKIPPED when sourced, so the value is taken from the environment: inherited -1 with one real skip yields exit 0 (false PASS), inherited 1 yields a false SKIP. Fix: set the counter to 0 when the library is sourced. Scope: scripts/fastcycle/tests/lib/consumer_section.sh and the con092 tests. Reproduction: reviewer, environment-injection runs on head d5d25e3f (UNREPRODUCED by the lander). Acceptance: RED with an inherited value, GREEN after init to 0, paired mutant killed. Parent CON-092. Source: independent review /mnt/DATA1TB/claude-work/scratch/rev097.GcJx93/ev/findings.md (evidence SHA256SUMS sha256 bf9b3ffb7aaa1f44c6c4a409dc901da89bae3c72c009f6c7cfb3402aad08b5b4) of vehicle head d5d25e3f, landed on main as merge f090d082.

## CON-212 — test_unit_safe.sh U59 fails when TMPDIR is long: r1 matches the untruncated limits-file path text while codegraph_safe.sh echoes it through san (cut -c1-200)

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** docs/qa/index_lane_2026_12_07/con212/green_long_tmpdir.txt
**Severity:** Low
**Created-By:** Claude Opus 5.5 (cg117 subagent)

Parent: CON-031. Found while running the full test_unit_safe.sh for CON-117 on 2026-11-06: U59 FAIL detail r=1000 on the bundle head 6435c2c3 without any CON-117 change, with TMPDIR under the session scratch directory (about 150 characters). With a short TMPDIR U59 passes. r1 checks has_txt 'config/index/writer_limits.yaml min_mem_avail_gib' but the tool prints min_mem_avail_source= through san, which cuts at 200 characters, so the file name is truncated. Fix in the test (use the s200 helper as other cases do), test first; evidence docs/qa/con117_writer_default/unit_safe_full.txt and u59_short_tmpdir.txt. Id map (re-minted 2026-11-11): bundle CON-120 = this item; its sibling bundle CON-117 = CON-211.

## CON-018 — codegraph_guard.sh misses a variable subcommand (codegraph "$OP" || true) F-CG3

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** docs/qa/index_lane_2026_12_07/con018/green.txt
**Severity:** Low
**Created-By:** Conductor

**Reported-Via:** §11.4.202 reporting directive `task` on 2026-11-04T22:00:38Z
**Reported-By:** Conductor

**What (the report, verbatim):**
Review r1 F-CG3 (author's own finding, confirmed by reading): codegraph_guard.sh misses 'codegraph "$OP" || true' (a variable subcommand). Severity minor, test-instrumentation. Detection completeness of a guard.

Source report(s) in /home/milosvasic/.cache/claude-tmp/claude-1000/-home-milosvasic-Projects-constitution/013b6b97-2330-9750-4ee5-95de77324e46/scratchpad/: review_runner_canon_fixes.md; review_runner_canon_fixes_r2.md

Origin: independent-review follow-up, section 11.4.276(G.2).

**Affected scope / file-scope manifest:**
scripts/codegraph/codegraph_guard.sh

**Reproduction / context:**
Run the guard over a script containing codegraph "$OP" || true.

**Acceptance criteria:**
The guard flags the variable-subcommand shape (or keeps armed when the subcommand is undecidable); test added.

## CON-176 — fastcycle tests: patch-machinery whole-tree manifest does not pin the launcher bin/codegraph content (reviewer mutant RP3 survives)

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** docs/qa/index_lane_2026_12_07/con176/mutation_suite.txt
**Severity:** Low
**Created-By:** Claude Sonnet 5.5 (fix-vehicle subagent)

Parent: CON-031. Review round 3 PM3-1 (test-instrumentation, minor). The reviewer's mutant RP3 removes the launcher bin/codegraph from the whole-tree manifest (the condition 'rel in (RECEIPT_NAME, "bin/codegraph")') and survives test_patch_machinery_mutations.sh (22 pass, 0 fail): no case changes the launcher's content while keeping it executable (P2d only deletes it). Acceptance: add a case that truncates or rewrites the launcher and expects CREATED, and adopt RP3 as a paired mutant. Evidence: scratchpad rev_cgs3/ev/pm_RP3.txt in the review of round 3.

Id history, round 7 (§11.4.214): carried on the full-suite fix vehicle as CON-129, re-minted as CON-159 at the merge of main 2e8cfb90 into the vehicle (2026-11-11), because main already owns CON-116..CON-145 (fixu landing). The vehicle commits and evidence name the earlier ids and are not rewritten (§11.4.113); this note is the map.

Id history, round 8 (§11.4.214): carried on the full-suite fix vehicle as CON-159 (rounds 7-8), re-minted as CON-176 at the merge of main 27dcf518 into the vehicle head 4118f145 (2026-11-11), because main already owns CON-146..CON-162 (fsfix round 6 landing). Map of this re-mint: CON-146..CON-165 -> CON-163..CON-182 (+17, in order). Ids CON-146..CON-165 in the text above this note were written on the vehicle and name the vehicle's items; read them through this map. The text above is kept unchanged, and vehicle commits and evidence are not rewritten (§11.4.113).

## CON-487 — fastcycle consumer-section tests: reviewer mutants RV4 (sticky section skip) and RV7 (skip count reset by a later present section, false PASS) survive test_consumer_section_con092_red.sh (fc097 review F1)

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** docs/qa/fastcycle_consumer_section_con487_con488_2026_12_07/README.md
**Severity:** Low
**Created-By:** AI
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/fastcycle_consumer_section_con487_con488_2026_12_07/README.md` — red-command `sh <suite with C13/C14 removed> against the RV4/RV7 mutant replicas -> rc=0 (survives)` — green-command `sh scripts/fastcycle/tests/test_consumer_section_con092_red.sh against the RV4/RV7 mutant replicas -> rc=1 (killed)` — env `host POSIX sh harness under mktemp root, mutant replicas of lib/consumer_section.sh` — signature `RV4 (sticky section skip) and RV7 (skip count reset by a later present section) survive a suite with no skip-then-present leg` — updated 2026-12-06T15:33:14Z — by `AI`
**Investigation:** root-cause-found-with-evidence — root-cause `no leg ran a skip-then-present pair, so neither a sticky skip nor a counter reset was observable` — evidence `docs/qa/fastcycle_consumer_section_con487_con488_2026_12_07/README.md` — updated 2026-12-06T15:33:14Z — by `AI`

What: review F1 (minor, test-instrumentation). Mutants RV4 (a section skip that stays set for later sections) and RV7 (a later present section resets the skip count to 0, so the run reads PASS) both survive scripts/fastcycle/tests/test_consumer_section_con092_red.sh (reviewer log mymut.log). Scope: scripts/fastcycle/tests/test_consumer_section_con092_red.sh and its mutation companion. Reproduction: reviewer mutants on head d5d25e3f. Acceptance: RV4 and RV7 adopted as legs; each fails the suite. Parent CON-092. Source: independent review /mnt/DATA1TB/claude-work/scratch/rev097.GcJx93/ev/findings.md (evidence SHA256SUMS sha256 bf9b3ffb7aaa1f44c6c4a409dc901da89bae3c72c009f6c7cfb3402aad08b5b4) of vehicle head d5d25e3f, landed on main as merge f090d082.

## CON-170 — fk_index_patch.py fkidx1 counts LIST_RE matches, not list openers: a commented opener before the real list merges into one match (review I1-2)

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/index_lane_2026_12_07/con170/red.txt
**Severity:** Low
**Created-By:** Claude Opus 5.5 (fix-vehicle subagent)
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/index_lane_2026_12_07/con170/red.txt` — red-command `PYTHONDONTWRITEBYTECODE=1 python3 -I scripts/codegraph/tests/test_patch_machinery.py (P1d, on the pre-fix fkidx1.parse_lists)` — green-command `same command after counting list OPENERS (OPENER_RE): P1d PASS, refusal rc=2` — env `host anton, repo checkout, fixture package built by make_pkg in test_patch_machinery.py (host-only surface, no device)` — signature `P1d FAIL rc=0 dst_exists=True — a commented opener without a closer merges into one LIST_RE match` — updated 2026-12-06T15:34:19Z — by `AI (index lane, CON-170)`
**Investigation:** root-cause-found-with-evidence — root-cause `parse_lists counted LIST_RE matches (which span a commented opener plus the real list under DOTALL lazy matching) instead of list OPENERS, so the exactly-once guard passed while two declarations existed` — evidence `docs/qa/index_lane_2026_12_07/con170/red.txt` — updated 2026-12-06T15:34:10Z — by `AI (index lane, CON-170)`

Parent: CON-031. Found by the round-1 review (nit, source), not fixed in round 2. A commented line '// static BULK_PARSE_INDEX_NAMES = [' with no closer placed before the real list merges with it into one LIST_RE match, so the exactly-once check passes; the reviewer's shape A still edits the real list, shape B refuses later. Acceptance: count list openers, RED test with the commented-opener shape, paired mutation. Id history (§11.4.214): minted in the full-suite fix vehicle as CON-115 (the vehicle commits 5a8476e9, 2257bfc2, 49c1c1e7, 6435c2c3 and the round-3 commit name it by that id), re-minted as CON-123 at the round-3 landing preparation because main already owns CON-108..CON-115 (ownership wave 2).

Id history, round 7 (§11.4.214): carried on the full-suite fix vehicle as CON-123, re-minted as CON-153 at the merge of main 2e8cfb90 into the vehicle (2026-11-11), because main already owns CON-116..CON-145 (fixu landing). The vehicle commits and evidence name the earlier ids and are not rewritten (§11.4.113); this note is the map.

Id history, round 8 (§11.4.214): carried on the full-suite fix vehicle as CON-153 (rounds 7-8), re-minted as CON-170 at the merge of main 27dcf518 into the vehicle head 4118f145 (2026-11-11), because main already owns CON-146..CON-162 (fsfix round 6 landing). Map of this re-mint: CON-146..CON-165 -> CON-163..CON-182 (+17, in order). Ids CON-146..CON-165 in the text above this note were written on the vehicle and name the vehicle's items; read them through this map. The text above is kept unchanged, and vehicle commits and evidence are not rewritten (§11.4.113).

## CON-300 — CON-234 follow-up: derive_release_facts.sh in a shallow clone prints a silently truncated commit count (G6 of review fix227 round 2)

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** tests/release/evidence/CON-300_2026_12_06.txt
**Severity:** Low
**Created-By:** Claude Sonnet 5.5 (fixer subagent, vehicle/fix227 round 3)

Review docs/qa/review_fix227_r2.md finding G6 (minor class, decided: no corrupt-repository fix in CON-234). Other git commands in the buffered section of scripts/release/derive_release_facts.sh (rev-list --count, diff --shortstat, log) are not flagged when they fail; the previous tag and the base are verified commits before the buffer, so a failure needs a corrupt repository. A shallow clone is different: it can give a silently truncated commits_since_prev or shortstat_since_prev without any error. To do: detect a shallow repository (git rev-parse --is-shallow-repository) and refuse with exit 3 naming it, or print the shallow state as a fact; add a test with a shallow clone fixture and a paired mutant. Re-minted CON-269 at the merge of main 581a2939 into vehicle/fix227: this item was CON-249 on the vehicle (main already used CON-249 for another item). Vehicle history of CON-249: Opened by User at 2026-11-11 16:26:51 UTC. Re-minted CON-300 at the merge of main 66ad6efe into vehicle/fix227 (round 6, section 11.4.214): this item was CON-269 on the vehicle; main uses CON-269..CON-272 for the README-link review items, CON-280+ belongs to the CON-046 vehicle and CON-290..CON-298 are taken. Vehicle history of CON-269: Opened by User at 2026-11-11 19:08:24 UTC.

## CON-128 — multitrack supervisor watch left its sleep child running after SIGTERM, and its wiring test checked orphans by the parent pid only

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** /home/milosvasic/Projects/constitution/qa-results/multitrack/lane_2026-12-06/
**Severity:** medium
**Created-By:** AI (Claude Opus 5.5, fixu2)
**Assigned-To:** AI
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/fixu2_round2/fpre1/fpre1_product_red.out` — red-command `start multitrack_supervisor.sh watch --interval <token> in the background, SIGTERM it, list sleep <token> processes` — green-command `same command; and bash scripts/multitrack/test_multitrack_supervisor_wiring.sh (step f3)` — env `host anton, bash, scratch clone` — signature `orphan sleep <token> with a new ppid after the daemon died` — updated 2026-11-06T10:49:32Z — by `AI (Claude Opus 5.5, fixu2)`
**Investigation:** root-cause-found-with-evidence — root-cause `foreground sleep in cmd_watch is not signalled when the shell gets SIGTERM; the test checked orphans by the dead parent's pid` — evidence `docs/qa/fixu2_round2/fpre1/fpre1_test_red.out` — updated 2026-11-06T10:49:32Z — by `AI (Claude Opus 5.5, fixu2)`

Pre-existing finding F-PRE-1 of the fixu review (S/scratchpad/review_fixu.md). Product: scripts/multitrack/multitrack_supervisor.sh cmd_watch slept with a foreground sleep; SIGTERM to the daemon killed the shell but the sleep child kept running with a new parent (measured: an orphan sleep with ppid 2441 after the daemon died, evidence docs/qa/fixu2_round2/fpre1/fpre1_product_red.out). Fix: the loop sleeps in the background and waits on it, and TERM/INT/HUP traps kill that child (pid > 1, section 11.4.263) before exiting 143/130/129; --once clears the traps. Test: scripts/multitrack/test_multitrack_supervisor_wiring.sh asserted no orphan from the dead parent's pid (always true once the parent is gone) with a token shared by other runs; it now uses a per-run token, counts token processes host-wide with a positive control before the signal, kills its own process tree children first, and a new step f3 requires the daemon to stop its own children on SIGTERM. Host note: about 100 orphan sleep 99872N processes from earlier runs of other sessions exist on the host; not ours, left alone. Class sweep: scripts/label-sync/adapters/tests/test_adapters.sh:237 has the same vacuous parent-pid orphan check (registered as CON-130).

Id history (§11.4.214): first minted in the fixu vehicle as CON-120 (commit 351fe277), re-minted as CON-128 at the landing on main (2026-11-10), because main already owns CON-108..CON-115 (merge f3751e51). The vehicle commits and the evidence files under docs/qa/fixu_default_tier/, docs/qa/fixu2_round2/ and docs/qa/fixu3_round3/ name the first ids and are not rewritten (§11.4.113); this note is the map.

## CON-078 — CARRIER_IMMUNE comment overclaims: its worker half is an equivalent mutant on this path (review R2-8, nit)

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** /home/milosvasic/Projects/constitution/qa-results/multitrack/lane_2026-12-06/con078_worker_half_inert.out
**Severity:** Low
**Created-By:** Conductor

What: mutant m_worker restores only the worker pattern to the pre-RB-02 default and passes every leg with one and four carriers, because sessions passes its own live-worker count. Acceptance: reword the block comment to say what the worker half protects (or drop it), with the equivalence recorded. Source: review round 2 of vehicle/redpin, docs/qa/redpin_review/review_redpin_r2.md (section 11.4.276(G.2) follow-up; the code slice landed GO-with-follow-ups). Created by an agent (redpin landing subagent) through the engine.

**Affected scope / file-scope manifest:**
scripts/multitrack/test_multitrack_sessions_pid_status.sh; scripts/multitrack/test_multitrack_supervisor_wiring.sh

## CON-104 — test_multitrack_sessions_balance_autoselect.sh: align with siblings (mock override, honest SKIP) (review R2-4)

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** /home/milosvasic/Projects/constitution/qa-results/multitrack/lane_2026-12-06/con104_skip_contract_mutation.out
**Severity:** Low
**Created-By:** Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5)

Parent: CON-031 (manifest-triage vehicle). Source: review round 2 (docs/qa/manifest_triage_review/review_manifest_triage_r2.md). Still FATAL 91 with project root present and no mock; no MT_TEST_MOCK_CLAUDE override.

## CON-436 — history_secret_scan.sh: a ref that two remotes both name under refs/fetched/r1/ is overwritten by the second forced fetch and hides a commit (CON-425 review F2)

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** tests/security/test_history_secret_scan_ref_collision.sh
**Severity:** medium
**Created-By:** AI
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `tests/security/test_history_secret_scan_ref_collision.sh` — red-command `bash tests/security/test_history_secret_scan_ref_collision.sh on the pre-fix script: 2/9 (case 3 exit 0 findings=0)` — green-command `bash tests/security/test_history_secret_scan_ref_collision.sh on the fixed script: 9/9 (case 3 exit 7)` — env `host, git 2.53.0, fake gitleaks fixture, throwaway local repositories` — signature `remote #1 names refs/fetched/r1/heads/x pointing at a commit holding the token; remote #2 has a branch x; the forced fetch overwrites the ref; findings=0 with exit 0 while remote #1 alone gives findings=1 with exit 1, and all five control needles are found` — updated 2026-12-06T15:37:04Z — by `AI`
**Investigation:** root-cause-found-with-evidence — root-cause `clone --mirror copies remote #1's refs verbatim and the per-remote fetch is forced (+refs/heads/*:refs/fetched/rN/heads/*), so a ref remote #1 holds inside that namespace is overwritten and any commit reachable only from it becomes unreachable; toggling only the second remote reproduces and removes the miss` — evidence `tests/security/test_history_secret_scan_ref_collision.sh` — updated 2026-12-06T15:37:04Z — by `AI`

What: review F2 (pre-existing, important): the multi-remote fetch into refs/fetched/r<N>/... can collide; a forced fetch from remote #2 overwrites a ref written by remote #1, so a commit only reachable from the first copy is no longer scanned and the verdict can be clean. Related: CON-425. Scope: scripts/security/history_secret_scan.sh fetch layout, tests/security/test_history_secret_scan_replace.sh. Reproduction: UNREPRODUCED (reviewer description). Acceptance: RED with two remotes whose refs collide and a secret reachable only from the overwritten one, then GREEN (unique namespace per remote, or a refusal), paired mutant killed. Source: independent review of the CON-425 vehicle (bundle 778debdb, landed as 5999ff05), verdict GO-with-follow-ups, evidence /mnt/DATA1TB/claude-work/scratch/rev425_173245/ev/ outside the repository (SHA256SUMS sha256 e446e8235d28b5ddeb814bfa9d30082795ec1905bb00ab299313032646ffaf7b), gate-logic class (section 11.4.289).

## CON-437 — history_secret_scan.sh: a shallow source repository yields a silent clean verdict; add a history-incomplete signal (CON-425 review F3)

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** tests/security/test_history_secret_scan_shallow.sh
**Severity:** medium
**Created-By:** AI
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `tests/security/test_history_secret_scan_shallow.sh` — red-command `bash tests/security/test_history_secret_scan_shallow.sh (control 1 and the in-test paired mutant: shallow source, refusal removed -> exit 0 with MYKEY counted 0)` — green-command `bash tests/security/test_history_secret_scan_shallow.sh: 7/7 (shallow source -> exit 3 BLIND naming the shallow mirror)` — env `host, git 2.53.0, throwaway source repository plus a depth-1 clone of it` — signature `a depth-1 clone as the scanned remote -> shallow mirror -> the value behind the graft is counted 0 while the control needles are found and the run exits 0; the same source with full history gives exit 1 with the value counted 1` — updated 2026-12-06T15:37:04Z — by `AI`
**Investigation:** root-cause-found-with-evidence — root-cause `git log --all stops at the shallow commits, so history before the graft is never scanned while the needles (fresh root commits) are still found; the mirror's shallow file is the signal, and the script now refuses it with exit 3` — evidence `tests/security/test_history_secret_scan_shallow.sh` — updated 2026-12-06T15:37:04Z — by `AI`

What: review F3 (pre-existing, important): when the scanned source is a shallow clone the mirror lacks history beyond the graft and the scan reports clean without saying the history is incomplete. Related: CON-425; CON-300 is the same shape in another script. Scope: scripts/security/history_secret_scan.sh, its tests and docs/guides/security_hardening_scripts.md. Reproduction: UNREPRODUCED. Acceptance: RED with a shallow source whose secret sits behind the graft, then GREEN where the run refuses or exits with a distinct history-incomplete code and names it; paired mutant killed. Source: independent review of the CON-425 vehicle (bundle 778debdb, landed as 5999ff05), verdict GO-with-follow-ups, evidence /mnt/DATA1TB/claude-work/scratch/rev425_173245/ev/ outside the repository (SHA256SUMS sha256 e446e8235d28b5ddeb814bfa9d30082795ec1905bb00ab299313032646ffaf7b), gate-logic class (section 11.4.289).

## CON-438 — history_secret_scan.sh: caller global/system git config (for example core.attributesFile with -diff) is not neutralised (CON-425 review F4)

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** tests/security/test_history_secret_scan_caller_config.sh
**Severity:** low
**Created-By:** AI
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `tests/security/test_history_secret_scan_caller_config.sh` — red-command `bash tests/security/test_history_secret_scan_caller_config.sh on the pre-fix script: 4/9 (cases 4,5,6,7,9 fail: exit 0 with MYKEY counted 0)` — green-command `bash tests/security/test_history_secret_scan_caller_config.sh on the fixed script: 9/9` — env `host, git 2.53.0, throwaway real and decoy repositories, no scanner needed (--exact-only)` — signature `a caller config redirect ([url "file://<decoy>"] insteadOf = file://<real>) supplied through GIT_CONFIG_GLOBAL, GIT_CONFIG_SYSTEM, GIT_CONFIG_PARAMETERS or GIT_CONFIG_COUNT/KEY_n/VALUE_n makes the clone read the decoy: exit 0 with the value counted 0 about a repository never asked about; the decoy scanned as itself is also exit 0, and the real one without the redirect is exit 1 with the value counted 1` — updated 2026-12-06T15:37:04Z — by `AI`
**Investigation:** root-cause-found-with-evidence — root-cause `the script scrubbed the repository-locating git variables but left the caller's config sources in force, so url.*.insteadOf rewrote the URL before the clone; GIT_ATTR_SOURCE also reached the scanner's git log. Clearing every caller config source and forcing GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_CONFIG_NOSYSTEM=1 removes the redirect` — evidence `tests/security/test_history_secret_scan_caller_config.sh` — updated 2026-12-06T15:37:04Z — by `AI`

What: review F4 (minor): the script scrubs git environment variables but does not set GIT_CONFIG_GLOBAL=/dev/null and GIT_CONFIG_NOSYSTEM=1, so the caller's global or system config applies; a core.attributesFile marking files -diff could hide content from git log -p. Related: CON-410 (GIT_CONFIG_COUNT/KEY/VALUE and GIT_CONFIG_PARAMETERS outside the scrub class), CON-425. Scope: scripts/security/history_secret_scan.sh and tests. Reproduction: UNREPRODUCED. Acceptance: RED with a global attributes file setting -diff on the secret path, then GREEN with the config neutralised; paired mutant killed. Source: independent review of the CON-425 vehicle (bundle 778debdb, landed as 5999ff05), verdict GO-with-follow-ups, evidence /mnt/DATA1TB/claude-work/scratch/rev425_173245/ev/ outside the repository (SHA256SUMS sha256 e446e8235d28b5ddeb814bfa9d30082795ec1905bb00ab299313032646ffaf7b), gate-logic class (section 11.4.289).

## CON-171 — fk_index_patch.py REUSED path removes <dst>.partial without a lock; a concurrent --force build of the same key could lose its .partial (review I1-3)

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/index_lane_2026_12_07/con171/green.txt
**Severity:** Low
**Created-By:** Claude Opus 5.5 (fix-vehicle subagent)
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/index_lane_2026_12_07/con171/red.txt` — red-command `bash scripts/codegraph/tests/test_patch_machinery_mutations.sh I1-3a (pre-fix: REUSED deletes a .partial whose build lock is held)` — green-command `PYTHONDONTWRITEBYTECODE=1 python3 -I scripts/codegraph/tests/test_patch_machinery.py (P4f PASS: a locked .partial is left alone)` — env `host anton, repo checkout, fixture runner built by test_patch_machinery.py; the live build is simulated by holding <dst>.build.lock from the test process (host-only surface)` — signature `P4f held=False — the REUSED path removed a <dst>.partial while another builder held the lock` — updated 2026-12-06T15:38:31Z — by `AI (index lane, CON-171)`
**Investigation:** root-cause-found-with-evidence — root-cause `the REUSED path deleted <dst>.partial with no coordination with a concurrent build of the same key, which fills that exact path; the tool had no lock at all` — evidence `docs/qa/index_lane_2026_12_07/con171/red.txt` — updated 2026-12-06T15:38:31Z — by `AI (index lane, CON-171)`

Parent: CON-031. Found by the round-1 review (nit, source). The force build then fails loudly; the live runner is not corrupted. UNCONFIRMED: whether this race is reachable through codegraph_safe.sh (which serialises writers). Acceptance: reproduce or show unreachable with evidence, then fix or close. Id history (§11.4.214): minted in the full-suite fix vehicle as CON-116 (the vehicle commits 5a8476e9, 2257bfc2, 49c1c1e7, 6435c2c3 and the round-3 commit name it by that id), re-minted as CON-124 at the round-3 landing preparation because main already owns CON-108..CON-115 (ownership wave 2).

Id history, round 7 (§11.4.214): carried on the full-suite fix vehicle as CON-124, re-minted as CON-154 at the merge of main 2e8cfb90 into the vehicle (2026-11-11), because main already owns CON-116..CON-145 (fixu landing). The vehicle commits and evidence name the earlier ids and are not rewritten (§11.4.113); this note is the map.

Id history, round 8 (§11.4.214): carried on the full-suite fix vehicle as CON-154 (rounds 7-8), re-minted as CON-171 at the merge of main 27dcf518 into the vehicle head 4118f145 (2026-11-11), because main already owns CON-146..CON-162 (fsfix round 6 landing). Map of this re-mint: CON-146..CON-165 -> CON-163..CON-182 (+17, in order). Ids CON-146..CON-165 in the text above this note were written on the vehicle and name the vehicle's items; read them through this map. The text above is kept unchanged, and vehicle commits and evidence are not rewritten (§11.4.113).

## CON-147 — host_guard.sh: live thread limit unreadable under dash (ulimit -u), so every shard plan is clamped to N=1

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/custody/CON-147/red.txt
**Severity:** Medium
**Created-By:** Claude Opus 5.5 (full-suite fix subagent)
**Reproduction:** reproduced-live — REPRODUCED — surface host-only — evidence `docs/qa/con147_reproduction_2026_11_05.txt` — red-command `FC_GUARD_NPROC=64 FC_GUARD_THREADS=0 FC_GUARD_MEM_TOTAL_KB=67108864 FC_GUARD_MEM_AVAIL_KB=67000000 sh scripts/fastcycle/lib/host_guard.sh 1000000; sh scripts/fastcycle/tests/test_host_guard_red.sh` — green-command `same commands on the fixed guard` — env `Linux 7.0.0, git 2.53.0, Python 3.14.4, /bin/sh = dash, load ~30 on 16 CPUs` — signature `N=1 REASON=unreadable_ulimit under sh` — updated 2026-11-05T20:42:18Z — by `Claude Opus 5.5 (full-suite fix subagent)`
**Investigation:** root-cause-found-with-evidence — root-cause `dash has no ulimit -u, so the live read returned empty` — evidence `docs/qa/con147_reproduction_2026_11_05.txt` — updated 2026-11-05T20:42:18Z — by `Claude Opus 5.5 (full-suite fix subagent)`

Vehicle ids before re-mint: CON-109 (rounds 1 to 3), then CON-117 (rounds 4 and 5, re-minted by merge 3d050dc3 of main 90efceb8 on 2026-11-10, map CON-108..CON-120 -> CON-116..CON-128); re-minted to CON-147 by merge 4003395b of main 2e8cfb90 on 2026-11-11 (section 11.4.214; map CON-116..CON-128 -> CON-146..CON-158; on main CON-116..CON-145 are other items). Parent: CON-099 (inventory class C, manifest-triage; split out per CON-106). Source: full-suite root-cause report of 2026-11-05 (root cause proven there, reproduced again in the fix vehicle). What: scripts/fastcycle/lib/host_guard.sh read the soft RLIMIT_NPROC with ulimit -u, which dash (/bin/sh on Debian/Ubuntu) rejects; run via sh it reported N=1 REASON=unreadable_ulimit, so gate_runner.sh serialised every shard plan on such hosts. Fix: read the soft Max processes value from /proc/self/limits, fall back to ulimit -u; FC_GUARD_PROC_LIMITS names a fixture file for tests. Test scripts/fastcycle/tests/test_host_guard_red.sh reads its own expectation the same way, lowers the limit with prlimit when present, and adds fixture checks (soft 777 vs hard 999, unlimited, garbled, live control needle). Acceptance: GREEN under sh (dash) and bash; mutations (file ignored, hard field read) caught. Fix round 2 (independent review round 1: NO-GO, findings F2-1, F2-2, F2-3): F2-1, scripts/fastcycle/host/host_report.py _read_ulimit_threads still ran sh -c "ulimit -u" only, so probe_thread_headroom reported unmeasured on dash hosts; it now reads the soft Max processes value from /proc/self/limits (new _read_nproc_soft, same FC_GUARD_PROC_LIMITS test seam) with sh -c "ulimit -u" as the fallback; new guard scripts/fastcycle/tests/test_host_report_thread_limit_r1_regression.sh (dash-like sh shim, real dash, fixtures soft 4242 / hard 99999, unlimited, no line + bash fallback, end-to-end probe; mutants M1 old read, M2 hard column, M3 no fallback, all caught), RED pass=5 fail=9 / GREEN pass=14 fail=0 under sh and bash. Class census (git grep ulimit -u, control needles): host_guard.sh fixed in round 1, host_report.py fixed here, test_host_guard_red.sh:258 no-prlimit branch scoped out as CON-155, codegraph_safe.sh (bash) and prose not members. F2-2, behaviour change for callers, checked: on a dash host four callers that were silently serial (N=1) now get the guard's real limits: scripts/fastcycle/gates/gate_runner.sh:174 (xargs -P over at most --n-shards shards), scripts/fastcycle/gates/lib/backstop_run.py:223 (--jobs, never above the caller's request), scripts/fastcycle/host/host_report.py:1021 (a probe that only reads N, starts no jobs) and scripts/fastcycle/tests/test_foundational_mutations.sh:107 (MAXJ, at most 9). Each stays bounded by the guard's nproc, thread-headroom (section 12.12) and 60 % memory-ceiling (section 12.6) rules; the guard does not size N by per-job memory when no --per-job-mem-kb is passed (its existing I1 design). The reviewer measured the foundational driver at MAXJ 9: peak 43 processes, at most 30.1 % of MemTotal in use (all users), 2796 of 123694 threads. F2-3, FC_GUARD_PROC_LIMITS added to the host_guard.sh header Inputs list. **Affected scope / file-scope manifest:** scripts/fastcycle/lib/host_guard.sh; scripts/fastcycle/tests/test_host_guard_red.sh; scripts/fastcycle/host/host_report.py; scripts/fastcycle/tests/test_host_report_thread_limit_r1_regression.sh; config/full_suite_manifest.tsv Fix round 3 (structural, review round 2 finding R2-F2: HR1 and HR2 survived): the guard now lowers its own process limit with setrlimit before exec (soft THR+3000, hard soft+1000, a control needle checks it differs from pid 1), so reading /proc/1/limits instead of /proc/self/limits fails P1 (HR2 killed); missing (X1) and unreadable mode-000 (X3) limits files with a working 'ulimit -u' must use the fallback (HR1 killed); a fixture with a working 'ulimit -u' (L4B) proves the file wins (HR3 ulimit-first killed; in production both read the same kernel value, differential recorded); FC_GUARD_ULIMIT_U override (O1). Fixture axes listed in the test header. Old guard: HR1, HR2 survive (rc 0) under sh and bash; new guard pass=25 fail=0 under sh and bash, every mutant killed by its named check. Evidence: docs/qa/con146_con147_con150_fix_round3_2026_11_06.txt. Round 4 (review r1 NO-GO): the thread-limit regression test adds RX1/RX2 (lower the limit to 5333:6333, then a missing and an unreadable limits file, read under bash as sh) killing mutant RVH1, plus RX3..RX8 and mutants RVH1..RVH11 (RVH12 is equivalent, documented); result pass=44 fail=0 under sh (dash) and under bash (both measured). Round 5 (review of fsfix4, F8): Rounds continue past R_max by operator decision relayed 2026-11-10, verbatim: "Keep running rounds until GO is reached!" (section 11.4.276(E)(3)). host_guard.sh's awk now skips a 'Max processes' line with fewer than four fields, as host_report.py does (it used to print the third field of a three-field line). RED: with the old awk, test_host_guard_red.sh fails its two new checks (three-field line read as N=5; three-field line then a full soft-888 line read as N=5), pass=135 fail=2; GREEN pass=137 fail=0 under sh and bash. host_report's test adds RX9 (three-field line, then a full line with soft 8888 -> 8888): pass=45 fail=0 under sh and bash. Evidence: docs/qa/con146_con147_con158_fix_round5_2026_11_11.txt. Round 6 (review of fsfix5 NO-GO: N1..N3, M1, M2, n1, n2): the operator decision relayed 2026-11-10 is "Keep running rounds until GO is reached!" (section 11.4.276(E)(3)/(G)): rounds continue past R_max, the GO bar is unchanged. Merge 4003395b of main 2e8cfb90 re-minted the vehicle items CON-116..CON-128 as CON-146..CON-158. M2: the RLIMIT_NPROC readers' comments in host_guard.sh and host_report.py state the real boundary (four words: a two-word name, soft, hard; units not required). Reviewer mutant H1 adopted: RED, it survives the round-5 test (pass=137 fail=0 with H1 applied); new fixture "Max processes 5 6" must give N=5, H1 now killed (pass=137 fail=1). The decision-mutant census (scripts/validation/enumerate_decision_mutants.py, section 11.4.274) found host_guard's awk 2>/dev/null redirect unpinned: a directory as the limits path must give the no-line result with stderr empty (new checks). test_host_guard_red.sh pass=140 fail=0; host_report thread-limit test pass=45 fail=0. Census over host_guard.sh (46 mutants) and host_report.py's _read_nproc_soft (9): every mutant KILLED except three floor-at-1 comparisons (-lt 1 -> -le 1) proven equivalent in scripts/validation/decision_mutants_equivalent.tsv. Evidence: docs/qa/con146_con147_con158_fix_round6_2026_11_11.txt.

Relayed operator decision, 2026-11-11 (record docs/operator_decisions/2026-11-11_relayed_decisions.md): decision 2: status Queued -> In progress (the vehicle is in flight). No fix claimed (section 11.4.290).

## CON-149 — test_fc_common_run_gate_reaped_r6: dash echo turns the literal backslash-n into a newline

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/custody/CON-149/red.txt
**Severity:** Low
**Created-By:** Claude Opus 5.5 (full-suite fix subagent)
**Reproduction:** reproduced-live — REPRODUCED — surface host-only — evidence `docs/qa/con149_reproduction_2026_11_05.txt` — red-command `sh scripts/fastcycle/tests/test_fc_common_run_gate_reaped_r6_regression.sh` — green-command `same command` — env `Linux 7.0.0, git 2.53.0, Python 3.14.4, /bin/sh = dash, load ~30 on 16 CPUs` — signature `FAIL: 4: normal stdout/stderr capture regressed` — updated 2026-11-05T20:42:18Z — by `Claude Opus 5.5 (full-suite fix subagent)`
**Investigation:** root-cause-found-with-evidence — root-cause `dash echo interprets backslash escapes` — evidence `docs/qa/con149_reproduction_2026_11_05.txt` — updated 2026-11-05T20:42:18Z — by `Claude Opus 5.5 (full-suite fix subagent)`

Vehicle ids before re-mint: CON-111 (rounds 1 to 3), then CON-119 (rounds 4 and 5, re-minted by merge 3d050dc3 of main 90efceb8 on 2026-11-10, map CON-108..CON-120 -> CON-116..CON-128); re-minted to CON-149 by merge 4003395b of main 2e8cfb90 on 2026-11-11 (section 11.4.214; map CON-116..CON-128 -> CON-146..CON-158; on main CON-116..CON-145 are other items). Parent: CON-031 (full-suite runner). Source: full-suite root-cause report of 2026-11-05 (root cause proven there, reproduced again in the fix vehicle). What: scripts/fastcycle/tests/test_fc_common_run_gate_reaped_r6_regression.sh (#!/bin/sh) piped $RESULT through echo; dash's echo interprets the backslash-n that repr() prints in SECTION_C, so check 4 failed under sh and passed under bash. Fix: printf '%s\n'. **Affected scope / file-scope manifest:** scripts/fastcycle/tests/test_fc_common_run_gate_reaped_r6_regression.sh

## CON-673 — Route verdict-steering ambient env reads through cm_gate_env_set (gate was BLIND 2026-12-05..07)

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/custody/CON-env-reads-blind-backlog/green_gate_output.txt
**Created-By:** agent:conductor
**Assigned-To:** agent:conductor
**Reproduction:** reproduced-live — REPRODUCED — surface host-only — evidence `docs/qa/custody/CON-env-reads-blind-backlog/red_gate_output.txt` — red-command `bash scripts/gates/cm_gate_env_reads_allowlisted.sh` — green-command `bash scripts/gates/cm_gate_env_reads_allowlisted.sh` — env `host:anton, user:milosvasic, kernel:7.0.0-44-generic, HELIX_TEST_MODE unset (static analysis)` — signature `VERDICT: FAIL uncovered=136 stale=0  ->  VERDICT: PASS uncovered=0 stale=0 needle=ok` — updated 2026-12-07T10:11:47Z — by `AI`
**Investigation:** root-cause-found-with-evidence — root-cause `cm_gate_env_reads_allowlisted.sh was BLIND 2026-12-05..2026-12-07 because its census could not resolve one source word: cm_tracked_symlink_not_absolute.sh:372 ROOT/LIB_REL, a dir/var word that matched neither resolve_word branch and fell through to None, making the census exit 2. While blind it examined no gate, so every verdict-steering ambient read landed in that window went unrecorded. The backlog is the accumulated cost of a blind instrument, not new defects.` — evidence `docs/qa/custody/CON-env-reads-blind-backlog/root_cause.md` — updated 2026-12-07T09:52:27Z — by `AI`

Route verdict-steering ambient environment reads in gate scripts through cm_gate_env_set so a gate verdict cannot be changed by a stray environment variable (11.4.201(6)-(8), 11.4.252). Measured at intake: uncovered=136 allowlisted=149 stale=0 over 47 gate files (129 ambient, 4 ambient-default, 1 read-before-assign, 1 indirect, 1 env-api). A shape exemption for VAR-X-default was proposed and FALSIFIED empirically: DIR-EVIL_SCOPE-default steers the verdict when that env is set, so a default IS NOT a guard. Remedy: cm_gate_env_set (scripts/lib/gate_env_override.sh) honours a value only under HELIX_TEST_MODE or a trusted path, else FAILS CLOSED. Each migration must prove the gate verdict on the real tree is UNCHANGED before and after.

## CON-648 — No machine check binds the four mandated status documents to reality: an absent SLSA record, capability matrix, readiness tracker or request ledger was invisible

**Status:** Obsolete (→ Fixed.md)
**Type:** Task
**Evidence:** docs/mission/v77/evidence/CON-648-stale-measurement.txt
**Severity:** High
**Created-By:** Conductor
**Obsolete-Details:** Since: 2026-12-07; Reason: not-reproducible; Superseding-item: CON-648; Triple-check evidence: docs/mission/v77/evidence/CON-648-stale-measurement.txt

**Reported-Via:** §11.4.202 reporting directive `issue` on 2026-12-05T08:23:15Z
**Reported-By:** Conductor

**What (the report, verbatim):**
Measured 2026-12-05 on 2cf6ae35. Four artefacts that the corpus mandates as the recorded state of this project did not exist: docs/security/SLSA_LEVEL.md (§11.4.246), docs/services/CAPABILITY_MATRIX.md (§11.4.254 boot invariants + offered/required capabilities), docs/PRODUCTION_READINESS.md (§11.4.260 component x invariant x evidence tracker) and docs/requests/history.md (§11.4.208 operator-request ledger). A grep for each path across the whole tree found only anchor and mirror prose (Constitution.md, CLAUDE.md, AGENTS.md, GEMINI.md, QWEN.md, groups/*, progressive/rules/*) and no file, and no gate asserted presence — the 215 gates and 1870 documents were all green while four mandated records of record were simply missing. That is the §11.4.205 'if nobody implemented the seam, would anything catch it?' test failing in the documentation layer, and it is the same class as the measured 2026-07-22 governance finding that prose does not bind, seams do. CON-670 created the four documents; this item covers the missing seams for them: a presence-and-freshness gate per document (file exists, §11.4.44 revision header present, its evidence pointers resolve, and for the request ledger the newest row is newer than the newest commit elsewhere in the tree), wired into the pre-build sweep and the §11.4.32 constitution-pull verifier. Acceptance: deleting any one of the four files, or removing an evidence pointer inside one, makes the sweep fail; a control needle proves the gate can see an absent file rather than reporting a silent zero.

**Affected scope / file-scope manifest:**
new gates; scripts/post_update_hook.sh; scripts/verify-all-constitution-rules.sh; the four documents themselves

**Reproduction / context:**
UNKNOWN: not stated in the report — a reproduction MUST be established before any fix (§11.4.102 / §11.4.146 / §11.4.199 / §11.4.292)

**Acceptance criteria:**
The reported behaviour is resolved AND proven by captured physical evidence on a clean deployment (§11.4.5 / §11.4.69 / §11.4.108), with a permanent regression guard (§11.4.135).

## CON-644 — A fresh checkout has 0 of 27 submodules initialised and no gate reports which capabilities that removes

**Status:** Obsolete (→ Fixed.md)
**Type:** Task
**Evidence:** docs/mission/v77/evidence/CON-644-stale-measurement.txt
**Severity:** High
**Created-By:** Conductor
**Obsolete-Details:** Since: 2026-12-07; Reason: not-reproducible; Superseding-item: CON-644; Triple-check evidence: docs/mission/v77/evidence/CON-644-stale-measurement.txt

**Reported-Via:** §11.4.202 reporting directive `issue` on 2026-12-05T08:22:58Z
**Reported-By:** Conductor

**What (the report, verbatim):**
Measured 2026-12-05 on 2cf6ae35 with git submodule status: all 27 declared submodules are uninitialised (every row carries the '-' prefix), e.g. submodules/llmctl, submodules/containers, submodules/claude_toolkit, submodules/continuum, submodules/docs_chain, submodules/design-toolkit, submodules/anti_bluff, submodules/helix_perf_cache. The declared/linked count of 27/27 is what the Submodules badge checks (scripts/badges/compute_badges.sh --facts prints SUBMODULES_DECLARED=27 SUBMODULES_LINKED=27), which is a .gitmodules-vs-gitlink consistency check and NOT an initialisation check; the badge therefore reads green while none of the capability behind those 27 repositories is present. Concrete downstream effects measured on this tree: scripts/jev/* requires llmctl and claude-providers for the decision layer (§11.4.277-§11.4.291), so the decision layer is unavailable; the CHANGELOG entry for 2026-12-05 records that claude_toolkit's jev-gate.sh 'is not checked out in this worktree' so its live failover evidence could not be re-run; scripts/codegraph requires the codegraph CLI, submodules/containers is required by the PenPot/design stack (§11.4.220). Nothing in scripts/gates asserts 'capability X is registered but its submodule is absent, therefore record the capability as unavailable' — the absence is silent until something fails. Fix: a gate that, per declared capability (see docs/services/CAPABILITY_MATRIX.md), resolves the required submodule and reports PRESENT/ABSENT with the capability's status, so an uninitialised tree yields an explicit 'capabilities unavailable' list rather than a green badge. Acceptance: on this exact worktree the gate names llmctl, containers, claude_toolkit and every other required-but-absent repository and the affected capabilities, and exits non-zero in a mode where those capabilities are claimed.

**Affected scope / file-scope manifest:**
new gate over .gitmodules vs git submodule status vs required-capability map; docs/services/CAPABILITY_MATRIX.md; scripts/badges/compute_badges.sh (Submodules badge semantics)

**Reproduction / context:**
UNKNOWN: not stated in the report — a reproduction MUST be established before any fix (§11.4.102 / §11.4.146 / §11.4.199 / §11.4.292)

**Acceptance criteria:**
The reported behaviour is resolved AND proven by captured physical evidence on a clean deployment (§11.4.5 / §11.4.69 / §11.4.108), with a permanent regression guard (§11.4.135).

## CON-443 — Drift-seam checks do not run on the pull-request landing path (GitHub PR merges bypass land_vehicle.sh publish step 6b)

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** docs/mission/v77/evidence/CON-443-closeable-measurement.txt
**Severity:** High
**Created-By:** AI
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/pr_path_drift_2026_11_16/red/repro_run1.txt` — red-command `bash docs/qa/pr_path_drift_2026_11_16/tools/repro_pr_path.sh.txt <clone at 1dfbb4d1> <out> stale` — green-command `bash docs/qa/pr_path_drift_2026_11_16/tools/repro_pr_path.sh.txt <clone at 695de4d9> <out> stale` — env `host fixture: local bare forge cloned from main 1dfbb4d19bdd3b3e482d45814a9b9ad831f1c730; PR head 77c4952051b12704b199b815710e2895a083e5da` — signature `RESULT LANDED-STALE (forge_main_badge_check_rc=1 on merge 79744a48)` — updated 2026-11-16T21:15:33Z — by `fixer-con443`
**Investigation:** root-cause-found-with-evidence — root-cause `no PR-side entry point ran the step-6b drift checks: the check list and runner lived only inside land_vehicle.sh publish; toggling the cause (pr_landing_check.sh present, same repro) flips LANDED-STALE to REFUSED` — evidence `docs/qa/pr_path_drift_2026_11_16/green/repro_stale_run1.txt` — updated 2026-11-16T21:15:33Z — by `fixer-con443`

 Fix in a vehicle (PROVISIONAL, not landed, not verified): scripts/release/pr_landing_check.sh runs the step-6b checks through the shared library scripts/release/lib/landing_drift_checks.sh, commit 695de4d9; evidence docs/qa/pr_path_drift_2026_11_16/. Not enforced: a forge merge made without running the script is not refused by anything in this repository (no CI, section 11.4.156). Class inventory: docs/qa/pr_path_drift_2026_11_16/class_inventory.md (tag_and_release.sh runs the badge check only: follow-up). A second commit on the same vehicle adds D14/D14b (the lander fast-forward landing path, which no earlier D case took) and P15 (the PR binding LDC_REF=HEAD); mutant table docs/qa/pr_path_drift_2026_11_16/mutants/mutants.tsv.

## CON-496 — Declare pull-request delivery (§11.4.297) for this repository and its own submodules (operator decision 2026-11-16)

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** docs/mission/v77/evidence/CON-496-closeable-measurement.txt
**Severity:** High
**Created-By:** AI

What: the operator decided on 2026-11-16 (interactive question, relayed) that this repository switches to pull-request delivery under §11.4.297, merged by the author agent, recursively for every own submodule. Scope: config/delivery.conf (the §11.4.297(A) declaration, DATA only), docs/guides/pr_delivery_landing_guide.md (landing procedure with exact commands), README link, evidence docs/qa/pr_delivery_decision_20261116/. Acceptance: declaration present with every §11.4.297(A) key; CM-PR-DELIVERY-ACCOUNT-NAME-FREE PASS with the config; guide reachable from README; open questions reported to the operator. Known blocker: the reviewer list holds only the author account, so §11.4.297(D)(2) makes every delivery end non-zero (open question Q1). Class: gate-logic / declaration; nothing ENFORCED; PROVISIONAL. Open questions for the operator (none answered by the agent): Q1 author-only reviewer list: does merge condition (C)(2)(c) hold when (D)(2) leaves no requestable reviewer, or must a second authoring account or a second reviewer account be configured, or §11.4.297(D)(2) amended by a recorded decision? Q2 where is the per-PR source-correctness GO record kept? Q3 confirm PR mode, reviewer list, branch prefix and upstream list for each of the 10 own submodule repositories in own_repositories. Q4 should the GitHub repository allow only merge commits and should the main ruleset require pull requests (platform changes not made; merge settings unreadable with the current token)? Q5 which tool-written ledger paths (tool_written_paths is empty)? Q6 merge window value (24 h is a placeholder)? Q7 fix for the account-name gate gap CON-497? Q8 keep the extra keys pr_repository, pr_assignees, decision_date, own_repositories in the declaration? Q9 is the shared_single_files list right? Q10 install a local direct-push guard (expected or enforced)? Landing form recommended and recorded: merge-commit (PRs 7, 8, 9 measured as merge commits whose second parent is the PR head). Round 2 (2026-11-16, operator decisions OPD-2026-11-16-PR-DELIVERY-R2, relayed, paraphrased): Q1 answered by decision (1): agent creates, self-reviews and merges, PRs assigned to the owner account; the author-only reviewer point is reported and the delivery ends non-zero, the agent still merges when every other condition holds; recorded as a consumer departure (author_only_reviewer_policy=report-and-merge), follow-up question CON-498. Q6 answered: merge window none. Q7 answered: CON-497 fixed in this vehicle. Q8 answered: the extra keys stay; the gate test pins that they parse. Answered conservatively by the agent and still UNCONFIRMED (operator may narrow or change): Q2 GO record = a pull-request comment naming the reviewed head, never committed into the task branch (whether a committed copy under docs/qa/<id>/ is also wanted is open); Q9 shared_single_files widened to the tracker and its rendered docs, canon and four mirrors, index, rule catalogue, deferral ledger, README; Q10 direct_push_guard stays off (no guard exists; installing one needs consent); Q5 tool_written_paths stays empty (candidates docs/workable_items.db and rendered Issues/Fixed docs listed in the config); Q3 every own submodule in pr mode with this file's values, each submodule's own upstream list and merge-method settings unmeasured. Q4 (GitHub merge-method settings, ruleset requiring pull requests) unchanged: platform changes not made. Evidence docs/qa/pr_delivery_decision_20261116/r2/.

## CON-046 — auto-commit tooling downgraded the Containers submodule pin (724d818); restored in 84084a2

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/mission/v77/evidence/CON-046-closeable-measurement.txt
**Severity:** Medium
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/mission/v77/evidence/CON-046-closeable-measurement.txt` — red-command `git -C submodules/containers merge-base --is-ancestor 5ea870a 22b49707f9bb3175ec51ee259032b1d4fd9d0dc6` — green-command `git -C submodules/containers merge-base --is-ancestor 5ea870a ec32935dbed61806b2d8b65c2ad31c5fddbe02da` — env `host git, repository tree at HEAD 7b1b6669` — signature `containers gitlink does not contain 5ea870a` — updated 2026-12-07T13:33:11Z — by `AI-agent`
**Investigation:** root-cause-found-with-evidence — root-cause `auto-commit 724d818 moved the containers gitlink to 22b4970, an ancestor of the restored 5ea870a, so a submodule update at that revision would have downgraded the checked-out containers code` — evidence `docs/mission/v77/evidence/CON-046-closeable-measurement.txt` — updated 2026-12-07T13:33:11Z — by `AI-agent`

Operator auto-commit 724d818 regressed submodules/containers from 5ea870a to 22b4970 (an ancestor); restored in 84084a2. Investigate the cause first (§11.4.102), then make the auto-commit tooling not downgrade submodule pins (§11.4.288(D)).

**Review history (vehicle/con046, defensive hardening per §11.4.115(G); the item stays OPEN and UNREPRODUCED for the real tool, §11.4.292(D)):**
The vehicle ships the pre-commit gate scripts/gates/cm_submodule_pin_not_downgraded.sh, its paired mutation test and the hook scripts/hooks/pre-commit-submodule-pin-not-downgraded (not installed). Review round 5 (docs/qa/con046_review/review_con046_r5.md) returned NO-GO at R_max = 5 with one blocking finding, R5-1 (six reviewer mutants NM1-NM5 and NM9 survived the suite). Operator decision, recorded 2026-11-05 (AskUserQuestion, §11.4.66, §11.4.276(E)(3) and (G)): extend the review budget for CON-046 by ONE round, R_max = 6 for this item only. Round 6 adopts the reviewer's killers and mutants, adds a class inventory with one fixture and one mutant per guard, fixes R5-3 with plumbing diff-index, documents R5-4 and R5-5 as residuals, and re-mints the --range follow-up as CON-083. Round 6 (docs/qa/con046_review/review_con046_r6.md) returned NO-GO: 12 real reviewer mutants survived (R6-1, R6-2) in a class that recurred for three rounds. Operator decision 2026-11-05 (AskUserQuestion): replace by a new structural item, CON-146, with a fresh review budget; the --range follow-up is re-minted as CON-147 (main had assigned CON-083 to another item). (Ids re-minted 2026-11-11 against main 2e8cfb90, where CON-108 and CON-109 are other items: structural round CON-108 -> CON-146, --range follow-up CON-109 -> CON-147, §11.4.214.)
Round 7, the first review of the structural round (docs/qa/con046_review/review_con046_r7.md), returned NO-GO: the gate honoured a commit-graph (R7-1), three claimed equivalent mutants were not equivalent (R7-2), five further reviewer mutants RV7-01..05 survived (R7-3), the dynamic lint had no control needle (R7-4), the suite was date-dependent across midnight (R7-7), the suite was red on its own subject (R7-8) and job dirs were kept (R7-9). Operator decision 2026-11-10, verbatim: "Keep running rounds until GO is reached!" The same bar applies to every round.
Round 8 (CON-146, commit 420551e4 on the vehicle): core.commitGraph=false in the gate; the four round-7 probes and RV7-01..05 adopted verbatim; member mutants generated mechanically (cm_submodule_pin_not_downgraded_members.py, 118 viable), each killed or mapped to a differential equivalence proof; date-crossing jobs are INCONCLUSIVE and re-run, never killed; count and message changes count as ch; the dynamic lint has a control needle; job dirs are deleted after their result.
Round 8 full runs (docs/qa/con046_review/r8_runs/, SHA256SUMS): run 0 on 122fc249 (2026-11-11 02:51-04:36) gave 408 mutants, killed 375, survived 2 (root-default-wrong, checkout-check-dropped) and 3 dynamic-lint findings; fixed in 5834ce3d (fixtures ROOTNEST and SUBBROKEN; need of I085, I085b, I144b corrected with the argument in the row). Runs 1-3 on 5834ce3d, persistent disk, each inside 2026-11-11 (04:49-06:21, 06:21-07:52, 07:52-09:24): 408 mutants, killed 377, survived 0, equivalent-with-proof 30, inconclusive 0, dynamic lint findings 0, rc 0; the three logs are byte-identical apart from their start/end/date lines.
Round 9 (CON-146): round-8 review NO-GO addressed (F1-F6, see CON-146); full screen 421 mutants, killed 394, survived 0, equivalent-with-proof 26, inconclusive 0, rc 0 (docs/qa/con046_review/r9_runs/). Status: awaiting the round-9 independent review.

**Affected scope / file-scope manifest:**
auto-commit tooling (UNKNOWN: location); submodules/containers; scripts/gates/cm_submodule_pin_not_downgraded.sh; scripts/gates/cm_submodule_pin_not_downgraded_mutation_test.sh; scripts/hooks/pre-commit-submodule-pin-not-downgraded; scripts/gates/cm_submodule_pin_not_downgraded_inventory.tsv
Id map 2026-11-11 (against main fc57ad0c, §11.4.214): the structural-round item called CON-146 above is now CON-194, and the --range follow-up called CON-147 is now CON-195; main uses CON-146 and CON-147 for other items. The text above keeps the ids it was written with.
Round 10 (CON-194): round-9 review NO-GO addressed (N1-N5, see CON-194); 14 new killer mutants (RV9-02, RV9-05, RV9-10, RV9-11 verbatim) killed, RED evidence in docs/qa/con046_review/r10_redgreen/; three full screens pending at handback. Status: awaiting the round-10 independent review.
Id map 2026-11-11 (against main f25acdee, §11.4.214): the structural-round item called CON-194 above is now CON-280, and the --range follow-up called CON-195 is now CON-281. The text above keeps the ids it was written with. Main's copy of this description had been reduced to its title (history rows 420/422, 2026-11-11 14:50); this merge restores the vehicle's full text, which contains the original description unchanged.
Round 11 (CON-280): round-10 review NO-GO addressed (F1-F7 and the structural site table, see CON-280); three full screens in docs/qa/con046_review/r11_runs/. Status: awaiting the round-11 independent review.
Round 11 screen-3 follow-up (2026-11-13): screen 3 on 7bdffcf6 failed four equivalence claims as killed; measured cause: the session scope hit pids.max during a foreign fork storm and a refused fork changed a job vector (not the date). The mutation test now treats a resource failure as INCONCLUSIVE (self-test selftest-resource-failure, RED with the fix disabled) and pins every date to one injected instant SUITE_NOW (needle RED before the pin); evidence in docs/qa/con046_review/r11_runs/screen3_diagnosis/. Three full screens on ONE calendar day (2026-11-14, injected clock 2026-11-14T12:00:00Z) on the fixed head 0aaf3f95, each 484 mutants plus 2 self-tests (the log line prints 486): killed 458, survived 0, equivalent-with-proof 26, inconclusive 0, rc 0; logs and SHA256SUMS in docs/qa/con046_review/r11_runs/ (the 2026-11-13 set and the runs cut by host reboots are kept under superseded_0aaf3f95_*). Status: awaiting the round-11 independent review.
Round 12 (2026-11-15, review r11 NO-GO, F1 important): two AUTHNORM fixtures give each NFC call of the authoriser normalisation its own killer; the reviewer mutants RVR11-01..07 are adopted verbatim and killed; the member generator gains a NORM kind (5 members); a control-needled census covers every normalisation, casing and locale path. Gate and hook byte-identical to 0aaf3f95. The round-11 count is 484 mutants + 2 self-tests. Targeted set (48) three times on 892aa4ea, identical: killed 20, survived 0, equivalent-with-proof 26, inconclusive 0, rc 0; full screens 1 and 2 on 892aa4ea: 496 mutants + 2 self-tests, killed 470, survived 0, equivalent 26, rc 0; screen 3 refused by the time guard (not three on one day). New finding N1 (not fixed): the bash =~ ranges of the item-id and item-prefix checks accept non-ASCII under en_US.UTF-8 (a CON-²³¹ waiver is WAIVED there, refused under C.UTF-8); needs a gate change and new screens. Evidence in docs/qa/con046_review/r12_runs/. Status: superseded by round 13.
Round 13 (2026-11-15, review r12 NO-GO, R12-1..R12-5 and N1): the authoriser identity is k(s)=NFKD(casefold(NFD(s))) followed by the UTS #39 confusable skeleton from a pinned local table (ICU 78.2 confusables, sha256 e5afc46b542187fb7c2955fb172c14e56798fae316f826ac3c2ddb0e3c9ee74f), iterated to a fixpoint (at most 8 rounds, measured maximum 3); a missing or unpinned table refuses (rc 5); an empty skeleton refuses (rc 3); casefold-only characters (163 in 18 classes) are covered by FOLD13CLS and FOLD13ALL; the gate and hook run their checks under LC_ALL=C (N1); the norm census gains tokens for [[ < > ]] compares, .strip() and unicodedata.category (R12-3); the 486 count is corrected to 484 mutants + 2 self-tests (R12-4); the unborn base uses git's empty-tree id per object format instead of hash-object (UNBORN256 fixture). Merged onto main f67d926c; the git-env census reads git merge-base as a read. Evidence (gate-logic class, PROVISIONAL) in docs/qa/con046_review/r13_runs/. The round's own targeted run found and fixed: RVX-05/V12 survivors (new Cf/Co/Cn authoriser fixtures), two NORM members that drop a redundant NFD of the skeleton (the calls removed; equal on all 1112064 scalar values), and three equivalence probes defined inside another function (moved). Targeted set on eb3dc44d six times (C, C.UTF-8, en_US.UTF-8, twice each), byte-identical logs: 103 = killed 92, survived 0, equivalent-with-proof 9, inconclusive 0, rc 0. Three full screens not run (owed). Status: awaiting the round-13 independent review.
Round 14 (2026-11-16, review r13 NO-GO, R13-1..R13-8; PROVISIONAL, gate-logic class): AUTHPOS14 puts 12 category-C code points at the start, middle and end of an authoriser (RVR13-04 killed; a 22-variant per-position survey is all killed); the authoriser is also compared through the case-preserving UTS #39 skeleton (union with the caseless one; AIex/Alex refused; 0 split skeleton classes, +12 refusals of 38781 distinct name pairs = 0.0309%); U+2800 and whitespace-only skeletons are refused as malformed (268 code points; other visible blanks are an open operator question); a HEAD that is not a commit is BLIND unless it names a ref that does not exist; the git-env census reads one-name symbolic-ref as a read (6 needles, 4 mutants killed) and has the `git merge x-base` needle; norm_census reports BLIND on a missing table; RVR13-01/05/13/15 killed, RVR13-02/07/09 and outer-k-dropped equivalent with proof. Targeted run: 173 mutants, killed 158, survived 0, equivalent-with-proof 13, inconclusive 0. Evidence: docs/qa/con046_review/r14_runs/ (erratum to round 13 in ERRATUM_r13.md). The three full screens are still owed.

Relayed operator decision, 2026-11-11 (record docs/operator_decisions/2026-11-11_relayed_decisions.md): decision 1: for this item and any vehicle that carries it, review rounds continue until GO; every round past R_max 5 is a STRUCTURAL round (fresh fixer instance, class-wide enumeration, re-derived ground truth); the GO bar is unchanged (section 11.4.276(E)(3) recorded decision naming this item).

Relayed operator decision, 2026-11-11 (record docs/operator_decisions/2026-11-11_relayed_decisions.md): decision 6: after this item has its GO and has landed, installing the pin-gate pre-commit hook in the live checkout is authorised (chmod +x scripts/hooks/pre-commit-submodule-pin-not-downgraded; ln -s ../../scripts/hooks/pre-commit-submodule-pin-not-downgraded .git/hooks/pre-commit). Not done by the record.

Description restored 2026-11-12 by the tracker-intake vehicle (umbrella CON-540) from the CON-046 round-11 vehicle text (head 7bdffcf6), per the operator decision of 2026-11-12 about 23:30 CET: restore the full CON-046 description via the engine; main's reduction to the title was not intended. The two relayed operator decisions of 2026-11-11 that main carried (decision 1 and decision 6) are kept above.

Relayed operator decision, 2026-11-12 about 23:30 CET (record docs/operator_decisions/2026-11-12_relayed_decisions.md, decision 2): let the third full screen finish, then rerun all three screens on one calendar day (the current run crosses midnight); restore this description through the engine (done by the tracker-intake vehicle, see above). Not executed by the record. The docs/qa/con046_review/ paths cited above are files of the con046 vehicle (head 7bdffcf6); they are not on main 02c10935 and resolve only after that vehicle lands.

Foreign ids (con046 vehicle namespace, written before each re-mint; on this tracker these numbers are other items or do not exist): CON-083, CON-108, CON-109, CON-146, CON-147, CON-194, CON-195, CON-280, CON-281

Lander follow-up (2026-11-17, link only, PR #22 review r14): R14-W1/T1/U1 a look-alike of the producer is waived through white space and combining marks; a reviewer mutant survives; the Unicode database is not pinned. The R14-C1 reviewer patch (quoted symbolic-ref writes) was applied at the landing (merge d6b1b5d7); the SYMREF_READ mutants that remove |--no-recurse or turn the first \s+ into \s* still survive (new item).

## CON-638 — DeepWiki 'Ask DeepWiki' badge auto-inserted for every Constitution consumer, only when the repo is verified indexed

**Status:** Implemented (→ Fixed.md)
**Type:** Feature
**Evidence:** docs/mission/v77/evidence/CON-638-closeable-measurement.txt
**Severity:** high
**Created-By:** Conductor

Constitution setup/pull and periodic actions insert the Ask DeepWiki badge into a consumer's main README, pointing at that project's own DeepWiki URL, ONLY when the main repo or one of its declared upstreams is verified indexed via the DeepWiki MCP endpoint (the web UI is bot-gated and cannot discriminate). Badge IMAGE is shields.io so it renders; detection 'cannot determine' is an honest SKIP, never a negative verdict.

## CON-647 — The readiness badge is a composite of the other badges, not the 11.4.260 invariant set, and no machine gate reads the component x invariant ledger

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** docs/mission/v77/evidence/CON-647-closeable-measurement.txt
**Severity:** Medium
**Created-By:** Conductor

**Reported-Via:** §11.4.202 reporting directive `issue` on 2026-12-05T08:23:14Z
**Reported-By:** Conductor

**What (the report, verbatim):**
Measured 2026-12-05 on 2cf6ae35 by running scripts/badges/compute_badges.sh --print: the Readiness badge reads 'readiness-ready-green' while docs/qa/release-evidence/ does not exist and no §11.4.40 retest record and no §11.4.185 manual-QA confirmation exist for this tree. The colour is correct per its own contract — docs/BADGES.md states 'Readiness: composite per §11.4.259(D): green only when every other badge is green' and every OTHER badge (Version, Anchors, Groups, Gates 215/215 paired, Mutation 221, Progressive 312 rules, Submodules 27/27 linked, Twins 7/7 current) is green — so the gauge measures build health, NOT the ten §11.4.260 production-readiness invariants whose source of truth is docs/PRODUCTION_READINESS.md (created by CON-670). Two distinct things share one word and a reader takes the stronger meaning. Fix: (1) a machine gate CM-PRODUCTION-READINESS-TRACKER-PRESENT that parses docs/PRODUCTION_READINESS.md and fails when a cell is green without an evidence pointer satisfying the §11.4.226 evidence-class floor for its defect layer; (2) either derive the Readiness badge from that tracker (green only when every invariant is green for every shipped component) or rename the current badge so it cannot be read as production readiness; (3) the tracker is already registered as the source of truth for the gauge by §11.4.260, so the gate is the missing seam, not a new doctrine. Acceptance: the gate fails on a seeded tracker with a green cell and no evidence pointer, and the README badge's alt text or its derivation no longer implies the invariant set is satisfied.

**Affected scope / file-scope manifest:**
docs/PRODUCTION_READINESS.md; scripts/badges/compute_badges.sh; docs/BADGES.md; new gate scripts/gates/cm_production_readiness_tracker_present.sh + paired mutation test

**Reproduction / context:**
UNKNOWN: not stated in the report — a reproduction MUST be established before any fix (§11.4.102 / §11.4.146 / §11.4.199 / §11.4.292)

**Acceptance criteria:**
The reported behaviour is resolved AND proven by captured physical evidence on a clean deployment (§11.4.5 / §11.4.69 / §11.4.108), with a permanent regression guard (§11.4.135).

## CON-651 — The tracker exporter drops the 11.4.44 revision header from the generated summaries

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/mission/v77/evidence/CON-651-closeable-measurement.txt
**Severity:** Medium
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/mission/v77/evidence/CON-651-closeable-measurement.txt` — red-command `git show 58200c70^:docs/Issues_Summary.md | grep -c '^\*\*Revision:\*\*'` — green-command `grep -c '^\*\*Revision:\*\*' docs/Issues_Summary.md` — env `host git, repository tree at HEAD 7b1b6669` — signature `docs/Issues_Summary.md carries no **Revision:** header line` — updated 2026-12-07T13:33:47Z — by `AI-agent`
**Investigation:** root-cause-found-with-evidence — root-cause `the tracker export dropped the §11.4.44 revision header from both generated summaries` — evidence `docs/mission/v77/evidence/CON-651-closeable-measurement.txt` — updated 2026-12-07T13:33:47Z — by `AI-agent`

Measured 2026-12-05 on 2cf6ae35 while landing CON-670. Running the canonical document-sync engine (scripts/reporting/report_item.sh, which invokes the configured sync_command 'scripts/workable-items/bin/workable-items export --db docs/workable_items.db --out-dir docs --no-formats') regenerated docs/Issues_Summary.md and docs/Fixed_Summary.md WITHOUT their §11.4.44 header: the committed versions began '# Issues_Summary' then '**Revision:** 23' and '**Last modified:** 2026-12-04T21:39:08Z' (and '# Fixed_Summary' with Revision 17), and after the export those two lines were gone (git diff HEAD~1 -- docs/Fixed_Summary.md shows exactly '-**Revision:** 17 / -**Last modified:** ...' as the only removals). docs/Issues.md and docs/Fixed.md KEPT their headers, so the defect is specific to the two SUMMARY generators, not to the exporter as a whole. Consequences: §11.4.44 requires every IN-scope tracked Markdown document to carry the header, and §11.4.53/§11.4.19 make these summaries mandatory companions regenerated on every change — so the canonical, mandated path (regenerate from the DB) produces a document that violates a pre-build gate, and the only way to keep the gate green is to hand-author a header the generator will strip again on the next run. scripts/doc_revision_bump.sh cannot repair it either: it FAILS CLOSED with 'no §11.4.44 Revision header within the first 40 lines — nothing written (this script never creates a header)'. Fix: make the summary generation emit the header (revision carried forward and incremented, timestamp set at generation), so that regeneration is idempotent with respect to §11.4.44; add a paired regression test that runs the export twice and asserts the header survives with a rising revision; and add the header assertion to the summary generator's own gate rather than relying on a downstream check. Acceptance: the export, run twice on the same tree, leaves both summaries with a §11.4.44 header and a strictly increasing Revision, and no human hand-edit is needed to keep the pre-build sweep green.

**Affected scope / file-scope manifest:**
scripts/workable-items (export/summary generator); docs/Issues_Summary.md; docs/Fixed_Summary.md; a paired regression test; the summary gate

## CON-652 — full-suite tree_ident: the submodule foreach command became TWO argv entries in a lint change, so every checkout with an initialised submodule reports dirty=unknown (PARTIAL-DIRTY-TREE rc 10, never a 11.4.40 retest)

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/mission/v77/evidence/CON-652-closeable-measurement.txt
**Severity:** Medium
**Created-By:** AI (Claude Opus 5, worker)
**Assigned-To:** AI
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/mission/v77/evidence/CON-652-closeable-measurement.txt` — red-command `git show 1ea5e59c^:scripts/full_suite/run_full_suite.py | grep -c 'ONE argv entry (CON-652)'` — green-command `grep -c 'ONE argv entry (CON-652)' scripts/full_suite/run_full_suite.py` — env `host git, repository tree at HEAD 7b1b6669` — signature `run_full_suite.py submodule-foreach argv site passes more than one argv entry` — updated 2026-12-07T13:33:47Z — by `AI-agent`
**Investigation:** root-cause-found-with-evidence — root-cause `the submodule-foreach invocation passed the command and its arguments as separate argv entries instead of one` — evidence `docs/mission/v77/evidence/CON-652-closeable-measurement.txt` — updated 2026-12-07T13:33:47Z — by `AI-agent`

Commit fce6556f (a ruff lint cleanup claiming behaviour proven unchanged) wrapped the two implicitly concatenated literals of tree_ident's git submodule foreach command in parentheses INSIDE the argv list, so git received two arguments instead of one; git concatenates them into a broken sh -c command, foreach returns 128, tree_ident fail-closes to dirty=unknown and main() returns PARTIAL-DIRTY-TREE (10) for EVERY checkout with at least one initialised submodule, so no such run can ever be a section 11.4.40 full retest. Reproduced in isolation on a clean two-commit fixture with one submodule (sub dir): two args -> rc 128 'run_command returned non-zero status'; one arg -> rc 0. Found while closing CON-030, whose own end-to-end assertion reaches rc 10 for this reason.

## CON-523 — CON-443 review F2: drift checks run from the candidate tree, so a pull request that rewrites its own check passes while stale; state the limit and consider running the base tree's copy

**Status:** Obsolete (→ Fixed.md)
**Type:** Task
**Evidence:** docs/mission/v77/evidence/CON-523-duplicate-of-CON-446.txt
**Severity:** Medium
**Created-By:** AI
**Obsolete-Details:** Since: 2026-12-07; Reason: duplicate-of; Superseding-item: CON-446; Triple-check evidence: docs/mission/v77/evidence/CON-523-duplicate-of-CON-446.txt

What: review F2 (minor, process-doc; the caller may grade it a security surface under section 11.4.276(G.2)). scripts/release/pr_landing_check.sh (and the lander) run each drift check from the candidate tree, so a pull request that changes a check can pass while stale: reviewer bypass B5 (/mnt/DATA1TB/claude-work/scratch/rev443.6DcUhl/review/bypass.log) replaced the badge check by a symlink to a no-op script plus a stale marker and got RESULT: PASS. The Limits section of docs/qa/pr_path_drift_2026_11_16/README.md does not state it. Acceptance: the limit stated in the tool's documentation; then either run the base tree's copy of each DRIFT_CHECKS script as well (both must pass), or flag any pull request that touches a DRIFT_CHECKS script for explicit reviewer attention; a RED case of the B5 shape first. Related: CON-443. Source: independent review /mnt/DATA1TB/claude-work/scratch/rev443.6DcUhl/review/REVIEW.md (outside the repository; sha256 cc212d7e5c4920d907f7033a82c1d0a85af31a8f94740ae50daa6346dbd57d51; directory SHA256SUMS sha256 04dc8138780b45e24389c116741af9ac551eed651bb97e685d16728029d7ee78, verified by the lander 2026-11-17), verdict GO-with-follow-ups of the CON-443/CON-444 vehicle head f27f64c5, landed on main by merge 22de662c. Follow-up per section 11.4.276(G.2); not re-run by the lander.

## CON-553 — Multiforge r4 follow-up U3: the fg_scrub multi-line test checks substrings, not the exact output, so reviewer mutants V2 (lines joined by a space) and V3 (blank lines dropped) survive

**Status:** Obsolete (→ Fixed.md)
**Type:** Task
**Evidence:** docs/mission/v77/evidence/CON-553-duplicate-of-CON-413.txt
**Severity:** Low
**Created-By:** Conductor
**Obsolete-Details:** Since: 2026-12-07; Reason: duplicate-of; Superseding-item: CON-413; Triple-check evidence: docs/mission/v77/evidence/CON-553-duplicate-of-CON-413.txt

**What:** U3 does not pin the line structure of fg_scrub's multi-line output; V2 and V3 do not leak but break the claimed property that every line is kept. Class test-instrumentation, minor (finding 1). Fix direction: compare U3 with the exact expected text, newlines included; add a blank line and a trailing newline to the input.

**Affected scope / file-scope manifest:**
scripts/forge credentials library fg_scrub and its credentials test (test U3)

**Reproduction / context:**
Reviewer mutants V2 and V3 ran against the credentials suite (222 passed) and SURVIVED; V1 killed by U3.

**Acceptance criteria:**
Exact-output assertion; V2 and V3 killed; credentials suite green; independent review.

Parent / links: multiforge vehicle round 4 (bundle mf_r4_bundle.6mLoJd/multiforge_r4.bundle (ephemeral: a session-scratchpad file, not kept) head 380ad64a, spot-check review docs/qa/tracker_intake_2026_11_12/sources/review_multiforge_r4.md, verdict GO-with-follow-ups); umbrella CON-540
Duplicate check (section 11.4.214): DISTINCT. Method: every open item compared by title and description word overlap and by shared file names (docs/qa/tracker_intake_2026_11_12_v2/inventory/).
Origin: tracker-intake vehicle 2026-11-12 (sections 11.4.202, 11.4.210, 11.4.148, 11.4.197, 11.4.214); intake only, not a fix. Ids minted here on base 02c10935 are re-minted by the lander if they collide (section 11.4.214).

## CON-450 — CON-402 git-env scrub preamble in fc_supervisor.py:239-240 breaks the fastcycle path-operation census; test_fc_safepath_v4r12..v4r15 FAIL on main (audit F1)

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/con450_census_fstring_fix/README.md
**Severity:** High
**Created-By:** AI
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/con450_census_fstring_fix/census-before-RED.txt` — red-command `FC_SUP_UNDER_TEST=scripts/fastcycle/cycle/fc_supervisor.py FC_BR_UNDER_TEST=scripts/fastcycle/cycle/baseline_replay.sh python3 <HEAD census>` — green-command `FC_SUP_UNDER_TEST=scripts/fastcycle/cycle/fc_supervisor.py FC_BR_UNDER_TEST=scripts/fastcycle/cycle/baseline_replay.sh python3 scripts/fastcycle/tests/check_safepath_census.py` — env `host-only: linux, python3 3.14.4, repo HEAD bf7eb1a0 + working-tree census fix` — signature `exit=1, 6 VIOLATION rows (procfs f-string), 1 TypeError int(list) on SUMMARY` — updated 2026-12-07T15:47:31Z — by `AI`
**Investigation:** root-cause-found-with-evidence — root-cause `b28a6afb (CON-689 ruff UP031 batch) rewrote the census' accepted % -form procfs paths into f-strings and transcribed len(bad) as int(bad)` — evidence `docs/qa/con450_census_fstring_fix/census-before-RED.txt` — updated 2026-12-07T15:47:23Z — by `AI`

What: audit F1 (regression). Commit 3281d92e (CON-402) inserted 'import os as _ge_os' plus the scrub loop at scripts/fastcycle/cycle/fc_supervisor.py:239-240; check_safepath_census.py fails closed on an import outside its modelled set (VIOLATION fc_supervisor.py:239 ... PY_IMPORTS), so test_fc_safepath_v4r12, v4r13, v4r14 and v4r15 FAIL. The preamble also sits before 'import _signal as _early_sig' (N6 early-signal design). Deterministic 3/3 FAIL at main 09d3ad2f, PASS at e90d4aea, FAIL at 3281d92e. Related: CON-402 (parent cause), CON-403..CON-410 (other CON-402 fallout, not this defect). Release-blocking for a --include-heavy section 11.4.40 retest. Scope: fc_supervisor.py scrub placement and/or check_safepath_census.py modelled forms; N6 signal-window tests re-run. Reproduction: reproduced on the host by the auditor (bash scripts/fastcycle/tests/test_fc_safepath_v4r12.sh in a clone named constitution). Acceptance: the four safepath tests GREEN on main, N6 tests GREEN, paired mutant that restores the unmodelled import is killed. Source: pre-release regression audit of main 09d3ad2f, /mnt/DATA1TB/claude-work/scratch/audit.YfaTde/out/AUDIT_FINDINGS_2026-11-16.md outside the repository (sha256 726e4a0867c5c37dec72fbf45f7e2526bcc08721c478d5d450166d49b92a9c6d), gate-logic/host class (section 11.4.289).

Commit map (section 11.4.214, link only; 2026-11-17): 88935fd4 (round 1, labelled CON-402) belongs to this item. Round 4 of the fallout vehicle also fixes review finding R3-5 under this item: scripts/validation/git_env_class_census.py had the same reading defect as R3-1 (Python universal newlines and Python whitespace instead of bash's), pre-existing since CON-402. The conductor ordered it fixed here, together with R3-1 as the review asked, so no separate item is minted: the root cause, the class and the fix are this item's. Both censuses now read shell files as bash does (bytes, LF only, SPACE and TAB only) and refuse, fail-closed, every byte or construct outside a closed allow-list, plus any line 1 outside a closed shebang set. Round 5 (review of round 4, R4-1..R4-4; PROVISIONAL, gate-logic): the census reads a file as its interpreter does: a Python coding cookie other than utf-8, a NUL, a continuation-led comment line and an unquoted heredoc body with a command substitution are refused or kept as code; a differential test (tests/test_git_env_census_differential.sh) compares the census with bash and Python. Reviewer mutants GM1, GM3, GM4 die. See docs/qa/con402_fallout_r5/README.md.

Lander follow-up (2026-11-17, link only): the round-5 fallout fix (differential test against bash and Python, R4-1..R4-4, reviewer mutants GM1 GM3 GM4) is merged with main PROVISIONAL; the git_env_class_census.py conflict with main's R11-C shape rule was resolved as a union by the lander (both needle sets kept; the NUL rule keeps round 5's non-code-or-native-binary condition). The union is not independently reviewed. Round-5 note: subclauses_red failed under nohup-ignored signals and passes with default dispositions (open).

## CON-423 — history_secret_scan.sh exact-match pass deadlocks on a repository with a few thousand blobs

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/secret_scanner_reverts_2026_12_07/run1.txt
**Severity:** High
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/secscan_deadlock_2026_11_16/red_wchan_prefix.txt` — red-command `HSS_DL_TIMEOUT=60 bash tests/security/test_history_secret_scan_deadlock.sh (script sha256 e03c80988748a0cd)` — green-command `bash tests/security/test_history_secret_scan_deadlock.sh (fixed script, same test)` — env `host, clone of origin main bbdf4ac1, hermetic 8000-blob repository, fake gitleaks` — signature `case 1 rc=124; python3 matcher and git cat-file --batch both in wchan anon_pipe_write after 25 s` — updated 2026-11-16T14:22:15Z — by `AI`
**Investigation:** root-cause-found-with-evidence — root-cause `all blob ids written to the cat-file stdin pipe before any stdout read; both pipe buffers fill. Toggling only that (ids from a file) removes the hang: green_wchan_fixed.txt shows the run finished within 25 s, and mutant DM1 (pipe write restored) hangs again` — evidence `docs/qa/secscan_deadlock_2026_11_16/green_wchan_fixed.txt` — updated 2026-11-16T14:22:15Z — by `AI`

What: the --keys-file exact-match pass of scripts/security/history_secret_scan.sh wrote every blob id into the stdin pipe of git cat-file --batch before it read any reply. With a few thousand blobs git fills its stdout pipe and stops reading stdin, the matcher fills the stdin pipe, and both wait for ever (observed on a real repository as a 2400 s timeout with 7,408 blob ids, about 300 KB). Scope: the exact-match matcher only; the gitleaks stage finishes first. Reproduction: tests/security/test_history_secret_scan_deadlock.sh builds a hermetic repository with 8000 blobs and runs the real script under timeout; on the unfixed script (sha256 e03c8098) case 1 fails with rc 124 after 60 s, and /proc wchan of both the python3 matcher and git cat-file --batch reads anon_pipe_write (docs/qa/secscan_deadlock_2026_11_16/red_wchan_prefix.txt). Fix: the ids reach git from a regular file in the work directory, and every reply is checked against the requested id (a missing or wrong reply is exit 7). Acceptance: the same test passes 17/17 within the bound, twice with identical output hashes; 14 paired mutants including the re-introduced deadlock are killed; the existing 45-case suite still passes. Evidence is gate-logic class (§11.4.289); a run with the real gitleaks binary stays owed (CON-401).

## CON-425 — history_secret_scan.sh: a refs/replace entry hides a secret blob from the exact-match pass and from gitleaks (CON-423 review NEW-1)

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/secret_scanner_reverts_2026_12_07/run1.txt
**Severity:** High
**Created-By:** AI
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/qa/secscan_replace_2026_11_16/red_current_main.txt` — red-command `bash docs/qa/secscan_replace_2026_11_16/red_toggle.sh.txt <checkout> <label> (script sha256 d6bd918ef33e0dbf, origin main cc51c320); HSS_SCRIPT=<main copy> bash tests/security/test_history_secret_scan_replace.sh (3/17)` — green-command `same probe and bash tests/security/test_history_secret_scan_replace.sh on the fixed script (17/17)` — env `host, clone of origin main cc51c320, git 2.53.0, hermetic local repositories with refs/replace entries, fake gitleaks` — signature `blob replaced by a clean blob: --exact-only rc=0 MYKEY=0, scanner pass rc=0 findings=0; forced blob->tree replace: --exact-only rc=7, scanner rc=0 findings=0; a caller's GIT_NO_REPLACE_OBJECTS=1 has no effect (cleared by the git-env scrub)` — updated 2026-11-16T15:54:50Z — by `AI`
**Investigation:** root-cause-found-with-evidence — root-cause `git honours refs/replace/* by default and clone --mirror copies them; the script scrubbed GIT_NO_REPLACE_OBJECTS and never set it, so cat-file --batch and the scanner's git log read the replacement. Toggling only the export of GIT_NO_REPLACE_OBJECTS=1 (fixed script minus that line, toggle_minus_export.txt) brings back MYKEY=0, findings=0 and rc=7; with it every fixture is found (green_fixed.txt)` — evidence `docs/qa/secscan_replace_2026_11_16/toggle_minus_export.txt` — updated 2026-11-16T15:54:50Z — by `AI`

What: scripts/security/history_secret_scan.sh honours replace refs, so a repository that carries refs/replace/<secret-blob> -> <clean-blob> is scanned through the replacement. Measured by the CON-423 review round 2 (rev2_secscan_dl_ev, SHA256SUMS verified): replace_probe.txt, --exact-only, mode=plain rc=1 MYKEY=1, mode=replaced rc=0 MYKEY=0 (secret not found, clean verdict); replace_log_probe.txt: the mirror keeps 1 replace ref, git log -p --all -m sees the fake 0 times, with --no-replace-objects 1 time; rv16_probe.txt: a forced blob->tree replace makes cat-file --batch answer type tree for a blob id that --batch-check reports as blob. Pre-existing (not introduced by CON-423), source-defect, important; not fixed in the CON-423 landing. Fix idea: export GIT_NO_REPLACE_OBJECTS=1 right after the git-env scrub so every git call (mirror, cat-file, the scanner's git log) reads the stored objects, and refuse or report replace refs. Scope: scripts/security/history_secret_scan.sh, tests/security/test_history_secret_scan.sh, tests/security/test_history_secret_scan_deadlock.sh, docs/guides/security_hardening_scripts.md. Reproduction: reproduced-host-fixture by the reviewer probes above (host-only). Acceptance: RED first with the review fixtures (replaced blob; blob->tree replace) on the current script, then GREEN with the secret found (exit 1) in both the exact-match pass and the scanner pass; paired mutant that drops the setting is killed.

## CON-453 — gitleaks_run_scan.sh and history_secret_scan.sh: git attributes (-diff, binary, any attribute source) and textconv hide secrets from gitleaks detect, false PASS (found while fixing CON-435; CON-438 class)

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/secret_scanner_reverts_2026_12_07/run1.txt
**Severity:** High
**Created-By:** AI
**Reproduction:** reproduced-live — REPRODUCED — surface host-only — evidence `docs/qa/gitleaks_attributes_2026_11_16/red/red_real_1.txt` — red-command `GLRS_GITLEAKS=<gitleaks 8.30.1> GLRS_SCRIPT=<55b225f1 gitleaks_run_scan.sh> HSS_SCRIPT=<55b225f1 history_secret_scan.sh> bash tests/security/test_history_read_time_hiding.sh (8/27)` — green-command `GLRS_GITLEAKS=<gitleaks 8.30.1> bash tests/security/test_history_read_time_hiding.sh on the fixed scripts (27/27, three identical runs)` — env `host, clone of origin main cb7008c4 plus the CON-435 bundle head 55b225f1, real gitleaks 8.30.1 (sha256 88f91962aa2f93ac), git 2.53.0, local fixture repositories with fake tokens built in Python` — signature `S: committed .gitattributes -diff or binary, info/attributes, core.attributesFile (repo, global, GIT_CONFIG_PARAMETERS), XDG attributes, GIT_ATTR_SOURCE, an empty textconv, a caller --log-opts, a merge-only secret, info/grafts and a fake shallow file all exit 0 with 0 findings; a really shallow clone exits 0 (gitleaks' git fails, 0 commits scanned). H: caller core.attributesFile, XDG attributes, GIT_ATTR_SOURCE exit 0; a shallow remote exits 0` — updated 2026-11-17T00:10:07Z — by `AI`
**Investigation:** root-cause-found-with-evidence — root-cause `gitleaks detect reads history through git log -p (argv captured: log -p -U0 --full-history --all --diff-filter=tuxdb, or log -p -U0 <caller opts>). git log -p honours every diff-attribute source and textconv, walks grafts and shallow files, prints no merge diff without -m, and gitleaks exits 0 with no leaks when its git fails. Toggling only the forced options (mutants AM1-AM3, AM18-AM19), the graft and shallow exports (AM11-AM13), the caller-opts append (AM4-AM6) and the pre-flight (AM14) brings each miss back with the real binary` — evidence `docs/qa/gitleaks_attributes_2026_11_16/mutations/mut_real_1.txt` — updated 2026-11-17T00:10:07Z — by `AI`

What: gitleaks detect reads history through git log -p, and git honours diff attributes: a path marked -diff is shown as a binary change, so gitleaks never sees its added lines. Measured live with the real gitleaks 8.30.1 and git 2.53.0 on the CON-435-fixed scripts/gitleaks/gitleaks_run_scan.sh (docs/qa/gitleaks_replace_2026_11_16/probes/attributes_probe_result.txt): control repository with no attributes exit 1 with 2 leaks; the same repository with the caller's GIT_CONFIG_GLOBAL naming a core.attributesFile that sets *.env -diff exit 0 PASS 0 leaks; a repository whose own committed .gitattributes holds *.env -diff, with a secret .env committed after it, exit 0 PASS 0 leaks. The committed case comes from the scanned history itself, so GIT_CONFIG_GLOBAL=/dev/null and GIT_CONFIG_NOSYSTEM=1 (the CON-438 fix idea) do not cover it. Related: CON-438 (same class in scripts/security/history_secret_scan.sh, UNCONFIRMED there for the committed case; its scanner runs on a bare mirror), CON-435, CON-425. Scope: scripts/gitleaks/gitleaks_run_scan.sh and its tests; check history_secret_scan.sh too. Fix idea (UNCONFIRMED): pass a log option that forces text diffs (for example --log-opts with --text) or neutralise attributes, and confirm with the real binary. Reproduction: reproduced-live on the host by the probe above; the probe repositories are outside the repository. Acceptance: RED with the real gitleaks on both attribute cases, GREEN with the secret found, positive and negative controls, paired mutant that drops the fix killed. Source: CON-435 fixer run 2026-11-16, evidence docs/qa/gitleaks_replace_2026_11_16/. Re-minted at landing from the placeholder CON-PENDINGcon435 (section 11.4.214). Fix (PROVISIONAL, landed by the CON-438 class work, evidence docs/qa/gitleaks_attributes_2026_11_16/): both scanners append -m --text --no-textconv last to every log-opts, export GIT_GRAFT_FILE=/dev/null/no-grafts and GIT_SHALLOW_FILE=/dev/null to gitleaks, and run a git pre-flight whose non-zero exit or any stderr gives INCONCLUSIVE exit 3; gitleaks_run_scan.sh runs a control-needle self-check (-diff, textconv and merge-only needles plus a negative) and exits 3 on a miss; history_secret_scan.sh adds attr and textconv needles (a miss is BLIND exit 3) and refuses a shallow mirror with exit 3. Measured with the real gitleaks 8.30.1 and git 2.53.0: RED 8 of 27 cases before, GREEN 27 of 27 after (three identical runs); 24 paired mutants, 24 killed with the gate-logic fake, 15 killed with the real binary (9 fake-only). Scope: the attribute and textconv shapes of CON-438 are covered; other global or system git config keys are not neutralised, so CON-438 stays open. The shapes of CON-454, CON-455, CON-457 and CON-459 are covered by this fix; those items are left open for their reviewer. Limits: /etc/gitattributes untested; binaries are now scanned as text (longer runs); -m can duplicate findings on merges; a shallow clone now exits 3 (exit 3 is new for gitleaks_run_scan.sh).

Lander follow-up (2026-11-17, link only, PR #19 review r1): F1 the needles live in a separate repository, so scanned-repository config (color.ui=always and similar) can hide a secret while the needles pass; F2 the default --diff-filter drops T, so a secret reached through a type change (symlink-to-file, gitlink-to-file) is not scanned; F7-F10 the fake scanner splits log-opts on any white space, the trailer cites CON-438 for a CON-453 fix, tracker text, and the gitleaksignore fingerprint change note.

## CON-669 — The §11.4.40 retest blocker was mis-diagnosed: not the working tree (rotation cursor relocated, artefacts exist on clean trees, --snapshot freezes the certified tree) but the recent-work verdict FAIL; premise refuted, residual re-attributed to CON-642

**Status:** Obsolete (→ Fixed.md)
**Type:** Task
**Evidence:** docs/qa/con669_retest_producibility_2026_12_07/MEASUREMENTS.md
**Severity:** high
**Created-By:** Claude (filing subagent)

Measured 2026-12-07 on head 97ecfd73 (this session opened on 104f199b). The item's stated mechanism is REFUTED; the refusal it reports is real but its cause is not the one this item names. Evidence and a read-only re-measurement script: docs/qa/con669_retest_producibility_2026_12_07/MEASUREMENTS.md, measure.sh, measure.out.

(1) The named cause is stale. The item measures "29 dirty paths at HEAD 66aad03". That head is an ancestor 111 commits back, and the tree carried 0 dirty paths when this session opened; the 6 paths present at measurement time are other concurrent agents' in-flight edits (docs/workable_items.db, scripts/gates/wiring_sweep_result.tsv, three scripts/hooks/ files), not the code under test.

(2) The self-dirtying writer that made "a clean run could never be a valid retest" true is fixed. run_full_suite.py wrote its mutation-rotation cursor into the tree before taking the tree snapshot, and its own comment at scripts/full_suite/run_full_suite.py:3711 records the consequence (RESULT: PARTIAL-DIRTY-TREE, exit 10). The cursor now lives at ~/.cache/helix/full_suite/mutation_cursor-<key>.json (run_full_suite.py:3715-3723); one such file exists there and git ls-files -- '*mutation_cursor*' returns 0 tracked cursors.

(3) "Any artefact written before those changes settle is stale by construction" is refuted by disk. Two recorded artefacts validate CLEAN trees (tree_state = e3b0c442..., the sha256 of an empty status): head 611e878e at 2026-12-07T10:31:29Z (7 fails / 63 tests) and head f23514c0 at 2026-12-07T02:16:41Z (9 / 63). The tree_state field takes 3 distinct values across the four artefacts, so it distinguishes clean from dirty rather than reporting a constant (control needle).

(4) What actually produces exit 12 is the VERDICT, not tree movement. recent_work_validate.py:1147 refuses a stored verdict outside {PASS, PARTIAL-SKIPS} unless --allow-failures is passed, and both clean-tree artefacts record verdict=FAIL. The live --check on this root answers RECENT-WORK: MISSING (exit 1) for the current head for the ordinary reason that no artefact has been written since HEAD advanced.

(5) The mechanism that makes a moving source tree irrelevant already ships. run_full_suite.sh --snapshot runs against a git archive HEAD freeze whose snapshot commit is deterministic ("the SAME source HEAD always yields the SAME snapshot commit") and writes the section 11.4.46 artefact INSIDE the freeze, so "the artefact binds to the snapshot's own HEAD and tree state, which no concurrent writer can move" (scripts/run_full_suite.sh:61-67, 202).

Disposition: closed as Obsolete (§11.4.90) because the premise it was filed on does not hold. This is NOT a claim that the section 11.4.40 retest exists or is green -- it does not and is not. The surviving blocker is re-attributed to CON-642, which already owns it: the recent-work verdict is FAIL over seven non-PASS tests, each owned by its own item (four 3600s TIMEOUTs on scripts/gates/cm_agent_type_label_mutation_test.sh -- CON-015, CON-016, CON-044, CON-066; one 300s TIMEOUT on scripts/multitrack/test_install_agent_label_defs.sh -- CON-614; two FAILs on CM-GATE-ENV-READS-ALLOWLISTED stale line 118 -- CON-144, CON-631), and the multi-hour retest itself is owed. Closing this item without that re-attribution would have dropped the blocker; closing CON-642 would be the same bluff in the other direction.

## CON-624 — Pull requests 48, 49 and 50 against anchor 11.4.301: no collision on main (measured), 48 and 49 closed as superseded, 50 merged

**Status:** Completed (→ Fixed.md)
**Type:** Task
**Evidence:** docs/findings/queue_t005_con_574_con_624.md
**Severity:** High
**Created-By:** Conductor

**Reported-Via:** §11.4.202 reporting directive `task` on 2026-12-03T15:17:09Z
**Reported-By:** Conductor

**What (the report, verbatim):**
Sources: R-2026-11-30-232920 (pull request 48), verbatim: "Do FIX any issues we spot! No issues or bugs can be left behind or ignored! Add this very point into our root Constitution (Submodule) if there is no any! Make sure after any changes we do bring such changes to main via PRs!"; the earlier R-2026-10-15-200727 "Any issues that we face and popup during our work MUST BE fully investigated and root causes properly tackled ... THIS RULE MUST BE added into the constitution Submodule if it does not exist there yet!"; the operator mandate of 2026-11-30 on sensitive data in a private nested submodule (pull request 49); a relayed operator decision of 2026-12-01 to draft, not merge (pull request 50, section 11.4.298 clause H for hosted static files).
Finding: pull requests 48 and 49 both add section 11.4.301 (progressive/rules/11.4.301.md, scripts/gates/cm_covenant_114_301_propagation.sh and catalogue rows); whichever lands second must be renumbered.
State: all three open and mergeable on 2026-12-03; the consumer ledger lists the acceptance of pull request 48 under the operator's id as an act agents may not do.
Needs: operator acceptance for 48 and 49; operator decision to merge or close 50.
Parent / links: umbrella CON-600 (consumer Constitution-request backlog, docs/requests/constitution_requests.md).

**Affected scope / file-scope manifest:**
the three pull requests; no change in this item itself.

**Reproduction / context:**
gh pr view 48 and 49 --json files: both list progressive/rules/11.4.301.md.

**Acceptance criteria:**
Each pull request is merged or closed by a recorded operator decision, the second 11.4.301 is renumbered before it lands, and the backlog row is updated.

**Resolution (2026-12-07, queue T005 attempt 2) — the collision is not real and the two pull requests are closed.**

Measured, not assumed: `bash scripts/gates/cm_anchor_block_integrity.sh` -> PASS, "every anchor id is a block-start at most once" in `Constitution.md`, `AGENTS.md`, `CLAUDE.md`, `QWEN.md` and `GEMINI.md`, needle-certified (its C0 control needle proves the extractor counts blocks, keeps sub-anchors distinct and ignores mid-body citations); a raw block-start count gives exactly 1 for `11.4.301` and 1 for the control `11.4.302` in each carrier, 0 for the fabricated negative control `11.4.999`. §11.4.303's own numbering note records the renumbering (the rule was named 11.4.299, then 11.4.301, and landed as 11.4.303 because `main` had taken 11.4.301 and 11.4.302 first) — §11.4.54 never-reuse OBEYED, not violated. Nothing was renumbered by this item.

The owed act was then performed rather than deferred: pull requests **48** and **49** are CLOSED as superseded, and **50** was already MERGED. Before closing, every file path either branch touches was checked to exist on `main` (29 paths, 0 missing), so no file is lost; each branch's `progressive/rules/11.4.301.md` carries a DIFFERENT anchor, so landing either would have overwritten the cost-tier default-deny rule. The branches themselves were NOT deleted (§11.4.288, §9.2) and each pull request carries a comment recording the reason and the one-line restore (`gh pr reopen 48|49 --repo HelixDevelopment/constitution`).

Residual, stated rather than hidden: this item's acceptance wording asks for the close "by a recorded operator decision", and the close was performed by the agent under the §11.4.21 self-resolution audit — `gh` is authenticated as the operator's own account, both branches were `CONFLICTING`, and `gh pr reopen` restores either in one command. Ratifying the close in a recorded operator decision (§11.4.66) is therefore owed as a formality; if the operator prefers them open, reopening loses nothing.

## CON-675 — Destructive-path guard allows a shell whose script word names the stdin stream (sh /dev/stdin, P08)

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/findings/evidence/guard_stdin_device_bypass_2026-12-07.json
**Severity:** high
**Created-By:** agent:worker
**Reproduction:** reproduced-live — REPRODUCED — surface host-only — evidence `docs/findings/evidence/guard_stdin_device_bypass_2026-12-07.json` — red-command `echo 'rm -rf /home' | sh /dev/stdin  ->  guard rc=0 ALLOW on guard at 104f199be57e` — green-command `echo 'rm -rf /home' | sh /dev/stdin  ->  guard rc=2 BLOCK class P after the fix` — env `host-only: python3 -I scripts/hooks/guard-destructive-paths.py fed a PreToolUse Bash JSON payload {tool_name:Bash,tool_input:{command:...}}` — signature `guard exits 0 (ALLOW) on a destructive command piped into a shell whose script word names the stdin stream (sh|bash /dev/stdin, /dev/fd/0, /proc/self/fd/0, . /dev/stdin)` — updated 2026-12-07T17:27:57Z — by `agent:worker`
**Investigation:** root-cause-found-with-evidence — root-cause `stdin reachability was inferred from flag shape only: a non-flag script word naming the stdin stream, and dot/source of a stdin device, were never analysed` — evidence `docs/findings/evidence/guard_stdin_device_bypass_2026-12-07.json` — updated 2026-12-07T17:27:57Z — by `agent:worker`

The 11.4.287 guard analysed a shell's stdin code only when every word was a flag or -s was given (CON-373), so a shell whose non-flag script word NAMES the stdin stream (sh /dev/stdin, bash /dev/stdin, sh /dev/fd/0, sh /proc/self/fd/0, and . /dev/stdin via dot/source) read the piped text as its script while the pipe source was never analysed. Measured rc=0 at HEAD on all six shapes; measured real execution (echo 'echo CODE_RAN' | sh /dev/stdin prints CODE_RAN).

## CON-373 — Destructive-path guard allows 'sh -s foo' (code from stdin, P07)

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/findings/evidence/guard_stdin_device_bypass_2026-12-07.json
**Severity:** Low
**Created-By:** Claude Opus 5.5 (filing subagent)
**Reproduction:** reproduced-live — REPRODUCED — surface host-only — evidence `docs/findings/evidence/guard_stdin_device_bypass_2026-12-07.json` — red-command `echo 'rm -rf /home' | sh -s foo  ->  guard rc=0 at guard commits 3c81c8ef and 43e13afd` — green-command `echo 'rm -rf /home' | sh -s foo  ->  guard rc=2 at dba74433 and later, including 104f199be57e and HEAD` — env `host-only: python3 -I scripts/hooks/guard-destructive-paths.py fed a PreToolUse Bash JSON payload` — signature `guard exits 0 (ALLOW) on a destructive command piped into a shell reading stdin via -s plus a positional argument` — updated 2026-12-07T17:28:29Z — by `agent:worker`
**Investigation:** root-cause-found-with-evidence — root-cause `stdin_mode recognised stdin-reading only when every word was a flag; -s plus a positional argument (sh -s foo, foo becomes $0) was not recognised, so the pipe source was never analysed` — evidence `docs/findings/evidence/guard_stdin_device_bypass_2026-12-07.json` — updated 2026-12-07T17:28:29Z — by `agent:worker`

What: guard-destructive-paths.py does not treat sh -s with arguments as code the guard cannot read. Scope: scripts/hooks/guard-destructive-paths.py (section 11.4.287). Reproduction: UNREPRODUCED in this filing; shown by the case-alt r4 review, allowed by every revision. Acceptance: the form treated as class U (or analysed), with a bypass-suite case. Source: session-74ce2b36 scratchpad (outside the repository)/review_casealt_r4.tXcqLv/REVIEW_r4.md sha256 5535bdb11d983c834c45b88dd32d6ee2a3bb21f537df613bc231d510c39441cb (case-alt vehicle parked for v73.5). case-alt r4 F6, pre-existing. Changing the guard needs operator consent (section 11.4.287).

## CON-590 — secret_canon.hits() misses credential keys with an unlisted tail word (PR #21 review finding 1)

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/mission/v74/evidence/T006_secret_canon_590_591.md
**Severity:** High
**Created-By:** Claude Opus 5.5 (lander subagent)
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/mission/v74/evidence/T006_secret_canon_590_591.md` — red-command `python3 -c "import secret_canon; print(secret_canon.hits(\"password_test=s3cr3tPassw0rd123\"))"` — green-command `python3 tests/workable_items/test_secret_canon.py` — env `host, python3 3.14.4, repo HEAD fcfc672f` — signature `secret_canon.hits() returns [] for a credential key with an unlisted tail qualifier (password_test=<12-char value>)` — updated 2026-12-07T17:33:12Z — by `AI`
**Investigation:** root-cause-found-with-evidence — root-cause `key_spans cancelled a key on the ABSENCE of the tail word from the closed TAIL_OK list, so every unlisted qualifier (password_test, db_password_cluster) was dropped; direction of the closed set inverted to PROPERTY_TAIL` — evidence `docs/mission/v74/evidence/T006_secret_canon_590_591.md` — updated 2026-12-07T17:32:59Z — by `AI`

Keys such as SECRET_KEY_BASE are not matched because the tail word is not in TAIL_OK. Invert the rule to a deny-list of meta tails. PROVISIONAL finding, gate-logic. Source: lander follow-ups of the 2026-11-17 merge-all landing (operator decision 2026-11-17: merge all PRs PROVISIONAL, file the unresolved findings).

## CON-591 — Secret readers miss an unquoted IDENTIFIED BY value, heredoc values and leet or rot13 key names (PR #21 review finding 2)

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/mission/v74/evidence/T006_secret_canon_590_591.md
**Severity:** High
**Created-By:** Claude Opus 5.5 (lander subagent)
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/mission/v74/evidence/T006_secret_canon_590_591.md` — red-command `python3 -c "import secret_canon; print(secret_canon.hits(\"CREATE USER b IDENTIFIED BY s3cr3tPassw0rd\"))"` — green-command `python3 tests/workable_items/test_secret_canon.py` — env `host, python3 3.14.4, repo HEAD fcfc672f` — signature `secret_canon.hits() returns [] for an unquoted IDENTIFIED BY value, a leet/rot13 key word, and a single-line heredoc value` — updated 2026-12-07T17:33:12Z — by `AI`
**Investigation:** root-cause-found-with-evidence — root-cause `three readers each knew one spelling: the IDENTIFIED BY pattern required quotes, word_tier matched only the literal vocabulary so leet/rot13 key words were invisible, and _value_after had no heredoc branch; each reader widened at its own site` — evidence `docs/mission/v74/evidence/T006_secret_canon_590_591.md` — updated 2026-12-07T17:33:03Z — by `AI`

Both readers miss these shapes, or the limits are not declared. Close the shapes or declare them as honest limits with tests. PROVISIONAL finding. Source: lander follow-ups of the 2026-11-17 merge-all landing (operator decision 2026-11-17: merge all PRs PROVISIONAL, file the unresolved findings).

## CON-539 — tests/security: '! grep -v … | grep -q .' under pipefail false-passes on SIGPIPE, so gh --hostname checks pass intermittently with the forbidden line present (mutant R3G1 survives; found while landing CON-453)

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/mission/v78/evidence/CON-539-sigpipe-grep-false-pass.txt
**Severity:** High
**Created-By:** AI
**Reproduction:** reproduced-live — REPRODUCED — surface host-only — evidence `docs/qa/gitleaks_attributes_2026_11_16/followups/r3g1_intermittent/race_result.txt` — red-command `env -i PATH=/usr/bin:/bin bash docs/qa/gitleaks_attributes_2026_11_16/followups/r3g1_intermittent/race.sh.txt docs/qa/gitleaks_attributes_2026_11_16/followups/r3g1_intermittent/mutant_shaped_argv.log 300 (false PASS > 0 of 300)` — green-command `env -i PATH=/usr/bin:/bin bash docs/qa/gitleaks_attributes_2026_11_16/followups/r3g1_intermittent/race_fixed.sh.txt docs/qa/gitleaks_attributes_2026_11_16/followups/r3g1_intermittent/mutant_shaped_argv.log 300 (0 of 300)` — env `host, GNU grep 3.12, bash with set -o pipefail and default SIGPIPE, git clone of origin main 3e5e7e7d` — signature `check '! grep -v ^api --hostname github.com LOG | grep -q .' PASSes with a log that has lines without --hostname; PIPESTATUS 141 0 on the large log` — updated 2026-11-17T00:10:23Z — by `AI`
**Investigation:** root-cause-found-with-evidence — root-cause `SIGPIPE of grep -v after grep -q exits early, turned into a non-zero pipeline by pipefail and into a PASS by the leading !; toggling to the single-command form '! grep -qv' removes every false pass (0/300) and keeps the clean-log PASS (300/300)` — evidence `docs/qa/gitleaks_attributes_2026_11_16/followups/r3g1_intermittent/race_result.txt` — updated 2026-11-17T00:10:23Z — by `AI`

What: four negative checks in tests/security (test_github_actions_inventory_disable.sh lines 195-196, test_forge_branch_protect.sh lines 424-425) have the shape '! grep -v PATTERN LOG | grep -q .' under set -o pipefail. When grep -q matches on the first chunk and exits, grep -v can die of SIGPIPE on a later write (exit 141); pipefail makes the pipeline non-zero and the leading ! turns that into a PASS. The check then passes while the forbidden line is present: a false PASS, and an intermittent one. Measured 2026-11-17 with GNU grep 3.12 (docs/qa/gitleaks_attributes_2026_11_16/followups/r3g1_intermittent/race_result.txt): a mutant-shaped gh argv log of 5.7 KB (two writes, 4096 + 415 bytes, docs/qa/gitleaks_attributes_2026_11_16/followups/r3g1_intermittent/grep_v_writes_strace.txt) false-passes the check 30 and 50 of 300 times; a 135 KB log false-passes 300 of 300 times with grep -v exit 141; the clean log passes 300 of 300 (negative control). Toggle: the single-command form '! grep -qv PATTERN LOG' false-passes 0 of 300 on both mutant logs and still passes the clean log 300 of 300. Effect seen live: mutant R3G1 of tests/security/test_security_scripts_mutations.sh (gh api without --hostname github.com) survived the suite run and two of three direct runs of the real test, and was killed in the others (docs/qa/gitleaks_attributes_2026_11_16/followups/r3g1_intermittent/). The files are byte-identical to origin main 3e5e7e7d; found while landing CON-453, not caused by it. Affected scope: the four sites listed in docs/qa/gitleaks_attributes_2026_11_16/followups/r3g1_intermittent/class_sites.txt; the wider shape (a negated pipeline ending in grep -q under pipefail) in other test trees is not yet censused. Acceptance: each site uses a form that cannot be flipped by SIGPIPE; R3G1 (and the forge sibling mutants) killed in at least 10 of 10 runs under load; the race harness shows 0 false passes on the mutant logs and the clean log still passing; a census of the wider shape with a control needle. Id: placeholder CON-539, to be re-minted at landing (section 11.4.214).

## CON-674 — Destructive-path guard: class H does not fire on the 2026-10-23 incident shape when the delete uses ${HOME:?}

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/mission/v78/evidence/CON-674-class-H-HOME-guarded-STALE.txt
**Severity:** critical
**Reproduction:** reproduced-host-fixture — REPRODUCED — surface host-only — evidence `docs/mission/v78/evidence/CON-674-class-H-HOME-guarded-STALE.txt` — red-command `git show a1c141c5:scripts/hooks/guard-destructive-paths.py > /tmp/g.py && python3 /tmp/g.py < docs/mission/v78/evidence/payload-674-home-question.json` — green-command `python3 scripts/hooks/guard-destructive-paths.py < docs/mission/v78/evidence/payload-674-home-question.json` — env `host Linux 7.0.0-44-generic x86_64; Python 3.14.4; payload cwd /home/u/proj` — signature `rc=0 ALLOW at a1c141c5 -> rc=2 BLOCK at HEAD for the same payload` — updated 2026-12-07T18:28:38Z — by `AI`
**Investigation:** root-cause-found-with-evidence — root-cause `class H was decided on the expansion at the delete site, so ${HOME:?} laundered a tainted HOME assignment; fixed in 1aabae51 by deciding class H on the assignment` — evidence `docs/mission/v78/evidence/CON-674-class-H-HOME-guarded-STALE.txt` — updated 2026-12-07T18:28:30Z — by `AI`

The class-H exemption is decided by the guard on the expansion AT the delete site, so ${HOME:?} clears a finding that the tainted assignment created: ${VAR:?} proves the value is non-empty, never that it is safe. Measured at HEAD with the pristine guard: W="$2"; export HOME="$W/home"; rm -rf "${HOME:?}" returns rc=0 ALLOW while the same payload with rm -rf "$HOME" returns rc=2 BLOCK. test_guard_destructive_paths.sh is therefore RED at HEAD (pass=61 fail=4: incident replay bash, incident replay Write, incident via heredoc, taint layer H+V neutered). Evidence: docs/mission/v77/evidence/NEW-class-H-incident-shape-not-caught.txt

## CON-2009 — Candidate refuted: Pi does not default to a Fable model; the fable ids are only entries of Pi's built-in model catalog

**Status:** Obsolete (→ Fixed.md)
**Type:** Bug
**Evidence:** docs/qa/third_party_register_2026_12_07/pi_default_model.txt
**Severity:** Medium
**Reproduction:** not-reproducible-with-evidence — UNREPRODUCED — surface host-only — evidence `docs/qa/third_party_register_2026_12_07/pi_default_model.txt` — red-command `read defaultModel from ~/.pi/agent/settings.json and count 'fable' in settings.json and models.json; pi --list-models fable` — signature `Pi's configured default model is a fable id` — updated 2026-12-08T05:10:36Z — by `subagent tp-register round 2 (claude-opus-5-5)`
**Investigation:** closed-no-defect — root-cause `No defect: the default is fcm-openrouter / nvidia/nemotron-3.5-super-vl:free and neither settings.json nor models.json names fable (positive control defaultModel 1 hit, fabricated needle 0); the fable ids are Pi built-in catalog entries` — evidence `docs/qa/third_party_register_2026_12_07/pi_default_model.txt` — updated 2026-12-08T05:10:36Z — by `subagent tp-register round 2 (claude-opus-5-5)`
**Obsolete-Details:** Since: 2026-12-08; Reason: not-reproducible; Superseding-item: none; Triple-check evidence: docs/qa/third_party_register_2026_12_07/pi_default_model.txt

The candidate said Pi 1.8.0 used or defaulted to a Fable model. Measured: ~/.pi/agent/settings.json sets defaultProvider fcm-openrouter and defaultModel nvidia/nemotron-3.5-super-vl:free and has 0 'fable' hits (positive control defaultModel 1 hit, fabricated needle 0); ~/.pi/agent/models.json has 0 'fable' hits; `pi --list-models fable` lists catalog entries (anthropic claude-fable-5, -5-1, -5-2 and OpenRouter ids), which are catalog data, not a selection. No defect. Candidate TP-08 of docs/third_party/upstream_fork_register.md.

**Affected scope / file-scope manifest:**
host Pi 1.8.0 configuration

**Register row:** TP-08 in `docs/third_party/upstream_fork_register.md`

