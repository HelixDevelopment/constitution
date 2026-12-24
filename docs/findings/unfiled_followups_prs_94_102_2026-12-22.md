# Unfiled follow-up register — placeholders named in PRs #94 to #129 (2026-12-22; file name kept)

| Field | Value |
| --- | --- |
| Revision | 7 |
| Created | 2026-12-22 |
| Last modified | 2026-12-24T11:05:00Z |
| Status | active |

## Table of contents

- [What this is](#what-this-is)
- [PR #94 — CON-537 slice 1 (what is recorded elsewhere, what is not)](#pr-94--con-537-slice-1-what-is-recorded-elsewhere-what-is-not)
- [PR #95 — git-env census (CON-653)](#pr-95--git-env-census-con-653)
- [PR #96 — tracker refresh](#pr-96--tracker-refresh)
- [PR #97 — section 11.4.305 fix and independent digests](#pr-97--section-114305-fix-and-independent-digests)
- [PR #98 — applier evidence root (CON-313)](#pr-98--applier-evidence-root-con-313)
- [PR #99 — recent-work aggregator coverage (CON-262)](#pr-99--recent-work-aggregator-coverage-con-262)
- [PR #101 — stale anchor fixtures](#pr-101--stale-anchor-fixtures)
- [PR #102 — created_at runner shards](#pr-102--created_at-runner-shards)
- [PR #103 — stale anchors 2](#pr-103--stale-anchors-2)
- [PR #104 — created_at runner stale equivalence](#pr-104--created_at-runner-stale-equivalence)
- [PR #105 — r6 host skip](#pr-105--r6-host-skip)
- [PR #106 — r22 lumen M10](#pr-106--r22-lumen-m10)
- [PRs #107 to #121 (2026-12-23) — placeholders](#prs-107-to-121-2026-12-23--placeholders)
- [PRs #121 to #129 (2026-12-24) — placeholders](#prs-121-to-129-2026-12-24--placeholders)
- [Open drafts after #128 (read 2026-12-24)](#open-drafts-after-128-read-2026-12-24)
- [Retest-risk findings (read-only probe at 9cd9dc10)](#retest-risk-findings-read-only-probe-at-9cd9dc10)

## What this is

Every `CON-PENDING-*` placeholder the bodies of PRs #94 to #102 name, copied with a one-line description and its source PR.
**Unfiled — id not minted by hand (§11.4.202 / §11.4.302).** Each row becomes a tracked item only through the engine's id
allocator or an operator-run filing step; until then it is an open follow-up, not a closed one. The descriptions are the PR
bodies' own words (read with `gh pr view N`), shortened; nothing was verified again here. Merged tips: #95 `23fa04b6`,
#96 `f593d307`, #97 `6f0bf4bd`, #98 `7e171e85`, #99 `2c9c09f5`, #101 `958757a0`, #102 `9cd9dc10`, #103 `4278b62f`, #104 `3e66e599`, #105 `8ace00d8`, #106 `2fca6975` (revision 4 adds #103 to #106; see their sections). #101 and #102 entries come from their landing reports, not from re-reading the PR bodies. PR #94 (CON-537 slice 1) lists unminted follow-ups with
different names; see the PR #94 section below for what is and is not recorded in this repository.

## PR #94 — CON-537 slice 1 (what is recorded elsewhere, what is not)

Read of `docs/findings/con537*` on 2026-12-22: only **F-4, F-5 and the matrix-runner wiring** are recorded in
[`con537_settle_decision_inventory.md`](con537_settle_decision_inventory.md) (line 139). The six below were NOT recorded in any `con537*` document; their texts are copied here from the review reports on this host (volatile scratch, so copied now): R2-2 to R2-6 from `/mnt/DATA7TB/claude-tmp/reviews/con537_r2_code_review/report.md` section 5, R3-1 from `/mnt/DATA7TB/claude-tmp/reviews/con537_r3_review/report_95204e45.md:30` (the GO that PR #94 cites). Other con537 reports reuse the same short ids for different findings. Still unfiled: no id was minted.

| Placeholder | Class | Description |
| --- | --- | --- |
| R2-2 | test-instrumentation, minor | With the gitlink n-a rule gone, the T-full gl-* expectations are inconsistent with the design: 96 FALSE-DONE that are all design-accepted done (R4a for every W, R2p on a foreign file), plus 740 BLIND from instrument failures. ER-7b, ER-2 and W2/ER-5 need gl-op exceptions (or the foreign-oldbytes cells for gl-* go n-a), and the gl-add update-index / gl-update old-back instrument errors need fixing before T6. No engine defect. T-full is owed. |
| R2-3 | test-instrumentation, minor | Runner argument handling (section 4): unknown `--tier` value, missing value giving exit 1, empty selection giving exit 0. Matrix wiring is still owed (round-1 F-6). |
| R2-4 | test-instrumentation, minor | V4b survives: the `too-large` branch of `removal_outcome` is not pinned. It needs a leaf above 1 GiB, so a mock of `fs_blob_sha` returning `too-large` is enough. |
| R2-5 | process-doc, minor | The manifest/excluded reason texts for the 5 helpers are partly false. `exit0_class_matrix.py` is labelled "library … has no entry point", but it is a CLI check with exit 0/1 and a needle. `exit0_class_matrix_run.py` is said to be "run … by test_exit0_* through subprocess", but no file under tests/ invokes it. `exit0_class_matrix.py` and `exit0_reach.py` are said to be "imported by tests/sync/test_exit0_*.py", but nothing imports exit0_class_matrix.py and only the runner imports exit0_reach.py (grep). So two executable checks (the class matrix and the T-fast runner) are run by nothing, under a description that says they need no running. Correct the reasons; the wiring is the R2-3 follow-up. |
| R2-6 | process-doc, minor | The owed follow-ups (F-4, F-5, matrix wiring, T-full gl expectations) are placeholders "no id"; §11.4.302(B) wants a tracked item id per finding. |
| R3-1 | test-instrumentation, minor | V3c survives because the fixture sets skip-worktree before `pre_facts`, so `pre_tags` already carries S for `_X`. |

## PR #95 — git-env census (CON-653)

| Placeholder | Description | Source |
| --- | --- | --- |
| `CON-PENDING-GITENV-F1`, `-F2`, `-F4` | Review findings of the git-env review; the text is in the review report named by the PR (`gitenv2_r1/report.md`) | #95 |
| `CON-PENDING-GITENV-F3` | Commit trailer finding; fixed inside the PR | #95 |
| `CON-PENDING-CENSUS-PINNED-FIXTURE-ROWS` | Pinned-fixture rows are not checked by the census (reviewer mutant M6 survives); pre-existing | #95 |
| `CON-PENDING-EVIDENCE-CENSUS-TEST` | `tests/release/test_evidence_census.sh` is 53 pass / 5 fail on base; pre-existing | #95 |

## PR #96 — tracker refresh

| Placeholder | Description | Source |
| --- | --- | --- |
| `CON-PENDING-F3` | Verification text sits in an item description | #96 |
| `CON-PENDING-F4` / `CON-PENDING-R2-3` | Engine defect: `reconcileRevisionHeader` (`export_revision.go`) matches only `**Revision:** N`, so the table-form header of Issues.md / Fixed.md is never bumped; needs a pattern fix and a failing-first test | #96 |
| `CON-PENDING-F6` to `CON-PENDING-F10` | Review findings F6 to F10; F10: `validate` reports a false OK with a relative `--db` and `PWD` unset | #96 |
| `CON-PENDING-CON435-BODY-HTML` | CON-435 body contains HTML that blocks the provisional checker | #96 |
| `CON-PENDING-R2-1` | CON-435 is not exactly restored (reproduction_updated_at/by, duplicated description paragraph) | #96 |
| `CON-PENDING-R2-2` | CON-402 reproduction command was rewritten | #96 |
| `CON-PENDING-R2-4` | The census line has no captured log | #96 |
| `CON-PENDING-M3` / `CON-PENDING-M5` | Reviewer mutants: a history-row delete goes undetected (M3); M5 | #96 |

## PR #97 — section 11.4.305 fix and independent digests

| Placeholder | Description | Source |
| --- | --- | --- |
| `CON-PENDING-R1-02` to `CON-PENDING-R1-10` | Round-1 review findings other than R1-01 (R1-01 was fixed in the PR) | #97 |
| `CON-PENDING-R2-02` | HTML exports of the regenerated docs | #97 |
| `CON-PENDING-R3-01` | Case F8R SKIPs instead of failing when the review file named by an `independent-review` row is missing | #97 |
| `CON-PENDING-R3-02` | Unused import `re` | #97 |
| `CON-PENDING-S305-MUTTEST-SANDBOX` | Follow-up for the mutation-test sandbox change | #97 |

## PR #98 — applier evidence root (CON-313)

| Placeholder | Description | Source |
| --- | --- | --- |
| `CON-PENDING-CREATEDAT-APPLIER-EVIDENCE-ROOT` | The regression itself has no tracker item; file one and link it to CON-313 | #98 |
| `CON-PENDING-APPLIER-DB-ROOT-MISMATCH` (F2) | With a DB root different from `--root`, applier-written history rows hold a path that resolves nowhere | #98 |
| `CON-PENDING-LANDING-DEMO-EVIDENCE-ROOT` (F3) | `landing_demo.sh:80` calls the engine without the evidence-root variable (needs nine external inputs to re-run; not verified) | #98 |
| `CON-PENDING-SHA256SUMS-STALE` (F4) | Pre-existing stale SHA256SUMS lines (README and round2; the round2 test line is CON-406) | #98 |

## PR #99 — recent-work aggregator coverage (CON-262)

| Placeholder | Description | Source |
| --- | --- | --- |
| `CON-PENDING-1` | `test_recent_work_validate` case 14 M4 survives (fails identically on base 7e171e85) | #99 |
| `CON-PENDING-2` | Stale mutation anchors `re.I` vs `re.IGNORECASE` in `test_anchor_citations_red` | #99 — **addressed by #101** (per the #101 landing review; not re-verified here) |
| `CON-PENDING-3` | R9-M2 anchor drift in `test_canon_root_rename_con097_red` / `_mutations` | #99 — **still OPEN**; see the retest-risk section (the anchors drifted again, PR #103 may address them) |
| `CON-PENDING-4` | `test_batch_bisect_r3` case B1 | #99 — **addressed by #101** |
| `CON-PENDING-5` | `test_check_deps` leaks scratch files | #99 — **addressed by #101** |
| `CON-PENDING-6` | 19 REFUSED placeholder commands | #99 |
| `CON-PENDING-RUNALL-BUDGET` | The run_all.sh budget change is not CON-262's acceptance; needs its own item | #99 |
| `CON-PENDING-R2-1` (minor) | `--strict` ignores `covered`; add it with a case and mutant, or reword the help | #99 |
| `CON-PENDING-R2-3` (minor) | `measure.sh` in `docs/qa/con669_retest_producibility_2026_12_07/` greps the removed `("PASS","PARTIAL-SKIPS")` literal | #99 |
| `CON-PENDING-R2-4` (nit) | `--write` stderr label says PARTIAL-COVERED when the verdict is FAIL | #99 |
| `CON-PENDING-R2-5` (nit) | In `run_full_suite` the NOTE line precedes the FRESH line, so the prefix lands on the NOTE | #99 |

## PR #101 — stale anchor fixtures

| Placeholder | Description | Source |
| --- | --- | --- |
| `CON-PENDING-STALE-ANCHOR-FIXTURE-GAPS` | Test-instrumentation gaps left in the stale-anchor fixtures fixed by #101 | #101 landing report |
| `N2` (nit) | Nit N2 of the #101 review | #101 landing report |

## PR #102 — created_at runner shards

| Placeholder | Description | Source |
| --- | --- | --- |
| `CON-PENDING-R2RUNNER-TEST-GAPS` | Findings R2-3 and R3-1 of the #102 review: test gaps of the sharded created_at runner (names collide with the PR #94 R2-3 / R3-1 above; the source column is the identity) | #102 landing report |
| `CON-PENDING-R2RUNNER-ITEM` | Owner decision: whether the sharded runner needs its own tracked item | #102 landing report |

## PR #103 — stale anchors 2

Landed as `4278b62f` (head `c5265c8d`), source: landing report `/mnt/DATA7TB/claude-tmp/reviews/pr103/landed.md` and round-2 review report `report2.md`. Placeholders only; no id minted.

| Placeholder | Description | Source |
| --- | --- | --- |
| D1 (test-instrumentation, minor) | The r6 runner reports SURVIVED and exits 1 for V4R8-1a and V4R12-M4 on this host although their oracle cell was SKIPped, so a whole run here cannot be green; report a skipped oracle as its own state | #103 review |
| D2 (process-doc, nit) | `CON-PENDING-STALE-ANCHORS-2` was a placeholder trailer; the item is to be filed and mapped | #103 review |
| D3 (process-doc, nit) | Four merge commits of the branch carry no Roadmap-Item trailer; pushed commits are not rewritten, the trailer sits on the landing merge | #103 review |
| D4 (test-instrumentation, nit) | The con097 ALLOW text is a fragment, so a real read on a line that also holds that literal is not flagged | #103 review |

## PR #104 — created_at runner stale equivalence

Landed as `3e66e599` (head `b88608da`); it fixes the only failure of validation run 4 (the created_at runner stale-equivalence). Source: `pr103/landed.md`.

| Placeholder | Description | Source |
| --- | --- | --- |
| E1 | One follow-up of the #104 review; its text is in the #104 review report and PR body, **not copied here** (not read for this revision) | #104 |

## PR #105 — r6 host skip

Landed as `8ace00d8`. Source: `/mnt/DATA7TB/claude-tmp/reviews/pr105/report2.md`.

| Placeholder | Description | Source |
| --- | --- | --- |
| N1 (test-instrumentation, minor) | Mutants N5, N6 and RV7 survive; add three cases (`mutant_outcome` non-skipping baseline, `control_outcome` on a failed control, a wanted string mid-line with rc 1) | #105 review |
| N2 (test-instrumentation, minor) | HS-glue is a string search in the runner, so all 7 runner mutants survive; execute the loop with a stub `run_test` or move the loop bodies into the module | #105 review |
| N3 (process-doc, minor) | `docs/scripts/r6_host_skip.md` claims a glue test that loads the real code path; the check is static | #105 review |
| N4 (test-instrumentation, minor) | Prefix wants stay SURVIVED where gnuenv is absent, so a whole run is red on such a host | #105 review |
| N5d (process-doc, nit) | `docs/scripts/README.md` has no row for `r6_host_skip.md` | #105 review |
| N6d (process-doc, nit) | Trailer is the placeholder `CON-PENDING-R6-HOST-SKIP`; a real item id is needed | #105 review |
| N7 (process-doc, minor) | No guide `docs/scripts/test_r6_host_skip_red.md`; `cm_script_docs_ratchet` missing_guide 123 on base, 124 on head | #105 review |

## PR #106 — r22 lumen M10

Landed as `2fca6975` (head `9363bd1d`). Source: `/mnt/DATA7TB/claude-tmp/reviews/pr106/landed.md`.

| Placeholder | Description | Source |
| --- | --- | --- |
| `CON-PENDING-R22-LUMEN-N1` to `-N3` | N1 `cm_lumen_scoped_fresh` F4 accepts `/submodules/|/upstreams/`, require a line per existing dir; N2 comment that only top-level allow roots are supported by the skeleton; N3 comment should also mention masked missing lines for dirs absent on disk (texts from the #106 body, read 2026-12-24) | #106 |
| `CON-PENDING-R22-LUMEN-M10` | Roadmap-Item placeholder trailer of #106 (M10 scratch-copy rework) | #106 |

## PRs #107 to #121 (2026-12-23) — placeholders

Read with `gh pr view N` on 2026-12-23 (PR bodies and their review follow-up lists, shortened). Merge tips (the merge-commit ids GitHub reports):
#107 `f8fd0c53`, #108 `d7e6c88d`, #109 `69f6dd10`, #110 `1b8fc343`, #111 `e878c7b3`, #112 `0135b01d`, #113 `fbaea7b9`, #114 `e3bd7499`,
#116 `bbbb0da7`, #117 `b434ee68`, #120 `1a2548cc`, #118 `f6666d9b`, #119 `f12d3056` (= `main` when this was written). #115 was CLOSED unmerged
(structural replacement: part A is #116, part B is #118). #121 (triage B1) is OPEN, a draft, PROVISIONAL; its review is owed. **No id was minted.**
A trailer or body that names a `CON-PENDING-*` value is a placeholder, never a tracker id. The #118 body was empty when read; its
title is the only source for it. Short names (`F1`, `F2` ...) repeat across PRs for different findings: the source column is part of the identity.

| Placeholder | Class | Description | Source |
| --- | --- | --- | --- |
| `CON-PENDING-MD-TO-DB-DESCRIPTION-OVERWRITE` | defect | `md-to-db` overwrites authored descriptions with derived one-line ones; `scripts/reporting/report_item.sh` still calls it; the intake-lint real-DB section SKIPs on it (owner named in the SKIP) | #107, #113 |
| `CON-PENDING-MANIFEST-PER-ROW-TIMEOUT` | feature | Manifest had no per-row timeout; #112 added the declared per-unit table (and carries this as its trailer); `checker_mutations.py` measured 559 s | #107, #112 |
| `CON-PENDING-F1` to `-F6` (#107) | minor/nit | F1 SM12d re-anchor reversed meaning (`if True:` should be `if False:`); F2 P12 caught for the wrong reason (18 vs 19 cells); F3 tracker_intake v11 SHA256SUMS stale for the edited tool; F4 `outside_dir()` leaves an empty dir on SIGTERM/`--keep`; F5 docs do not mention `body_md`; F6 placeholder Roadmap-Item / unused parameter | #107 review |
| `CON-PENDING-INTAKE-LINT-ANCHORS` | test-instrumentation | Stale anchors of `test_intake_lint_mutations.sh`; worked in #113 (71 of 296 re-anchored); the placeholder trailer still stands | #107, #113 |
| `CON-PENDING` F1 to F4 (#108) | minor | F1 `docs/scripts/msub_mutation_test.md:40-47` still shows the old demo lines as quoted verbatim; F2 placeholder Roadmap-Item (`CON-PENDING-RETEST-FIXES-2`); F3 `test_owed_report.py` does not catch dropping the `t_<stem>` form or the trailing `$`; F4 `test_parse_mutation.sh` does not pin the window start | #108 review |
| `CON-PENDING-F1` to `-F8` (#109) | minor/nit | F1 stale host-limit baseline row for `timeout: 300000`; F2 no check that the 8 shards cover every mutant; F3 a timeout-only differential failure counts as a kill in shards 2-8; F4 placeholder Roadmap-Item (`CON-PENDING-RETEST-FIXES-3`); F5 shard 2-8 logs predate commit 2; F6 manifest row says 129 mutants, measured 143; F7 600 s reason is a slow-TMPDIR effect; F8 `--shard 1/1` runs no mutants, `--shard=2/8` is ignored | #109 review |
| `CON-PENDING-RTFIX4-F2` | minor | The `--help` defect (output stops at the git-env scrub line) in six sibling gates: `cm_antimess_control_data_plane_split`, `cm_doc_reachability`, `cm_git_hooks_install_script`, `cm_no_force_push_absolute`, `cm_owned_submodule_layout`, `cm_workable_items_md_db_in_sync` | #110 review |
| `CON-PENDING-RTFIX4-N1`, `-N2` | nit | git-env census lacks the `-c` row; script-docs ratchet needs a negative case for a leading `for ` line | #110 review |
| `CON-PENDING-RETEST-FIXES-5` follow-ups (a), (b), (b2), (c) | mixed | (a) with `.claude` -> `cfg/c` inside the project, 12 skill links get a wrong relative target (pre-existing); (b) R3-4 `--only` documents a `skills` axis but `has_axis skills` is never consulted (pre-existing); (b2) `--dry-run` skips the containment check (R2-5, writes nothing); (c) unit 767 needs a per-unit timeout above 900 s or sharding (addressed in direction by #112); also the delegated installer drops the authority's CONFLICT detail from its message | #111 |
| `CON-PENDING-FULL-SUITE-MUTATIONS-STALE-ANCHORS` | test-instrumentation | 62 of 201 mutant anchors in `tests/test_run_full_suite_mutations.sh` do not occur exactly once in the engine already at base `69f6dd10` | #112 |
| `CON-PENDING-PR112-R3-1`, `-R2-4`, `-R2-5` | minor | Round 2 and 3 follow-ups of the per-unit timeout table review; texts are in the PR #112 body and review report, **not copied here** | #112 review |
| `CON-PENDING-INTAKE-LINT-SURVIVOR-RVWA`, `-F5`, `-F6`, `-F7`, `-F9` | minor/nit | Intake-lint review follow-ups F4 to F9 (the survivor RVWA is F4); texts are in `/mnt/DATA7TB/claude-tmp/reviews/pr113/report.md`, **not copied here** | #113 review |
| `CON-PENDING-FIXTURE-IDENTITY-LEAK` | minor | Commit `b166d689` has a fixture author e-mail; history not rewritten; how it leaked is UNKNOWN | #114 review (F4) |
| `CON-PENDING-RETEST-FIXES-8` | process-doc | Placeholder trailer (N1); a real item is needed | #114 review |
| `CON-PENDING-DEFAULT-SCAN-ROOT-STATIC-CHECK` (R2-1) | test-instrumentation | `test_default_scan_root` static check is spelling-bound (comment lines, `:-..` in any quoting); compensated by `covenant_propagation_default_root_test.sh` and `wrappers_generate --check` | #114 review |
| `CON-PENDING-REDPIN-FIXTURE-LINES` (R2-2), `CON-PENDING-REDPIN-NOTE-ASSERT` (R2-3) | test-instrumentation | Trailing-space and bare `redpin:` lines for the `no_head_red_builder` fixture (mutants RP5, RP6); assert one MARKED line per reasoned marker (RP7, RP8) | #114 review |
| `CON-PENDING-B3-F2`, `-F4`, `-F5b`, `-F5-APPLIER-TEST` | minor | F2 adapter ambiguity when several tables score above zero; F4 escaped-pipe class inventory (`splitTableRow` and other raw splitters); F5b tracked `docs/custody.db` is still schema_version 1; the applier ALTER has no automated test | #117 review |
| `CON-PENDING-TRIAGE-B3` unit (a) | **operator** | 36 done-claims have no custody chain; `scripts/custody/custody_sweep_mutation_test.sh` stays 107 pass / 2 fail on the two REAL-TREE cases. Not widened or hidden. Action is the operator's: demote/reopen, or register real guards | #117 |
| `CON-PENDING-B2-F1` to `-F6` | minor/nit | F1 stale `REAL_SCAN` comment; F2 mutants must assert named case ids; F3 placeholder ids, including the two red-by-design suites; F4 wording; F5 doc "Last modified" older than the ledger commit; F6 PR body stale (fixed in the PR) | #119 review |
| `CON-PENDING-B4-F1` to `-F8` | minor/nit | F1 `test_triple_harness_red.sh` INT SKIP hides a real INT defect in batch runs; F2 add a `fastcycle-timeout-s` header; F3 Roadmap-Item trailer must sit directly above Co-Authored-By; F4 `sigwin_rig.sh` comments describe only the blocking wait4 form; F5 `test_sigwin_calib.sh` fixtures do not separate three awk rules; F6 `fc_timer_selftest.sh` re-exec (LC_CTYPE added, SigBlk not reset, absent python3 silent); F7 README 3/3 RED claim has no captured transcript; F8 trailing whitespace in `ft_mutations_full.txt` lines 23, 24, 30 | #120 review |
| `CON-PENDING-TRIAGE-B1` | in progress | #121 (open draft): runner unit environment gaps (umask 077, signal defaults, 0700 unit HOME/TMPDIR chain, export-freshness M0 on a scratch copy). Not landed; nothing is claimed | #121 |
| Roadmap-Item placeholders | process-doc | Trailers `CON-PENDING-RETEST-FIXES-2/3/5/8`, `-INTAKE-LINT-ANCHORS`, `-MANIFEST-PER-ROW-TIMEOUT`, `-OPERATOR-DECISIONS-1223/-A`, `-TRIAGE-B1..B4`, `-DOCSYNC` name no real item; map each to a real id once the allocator or an operator filing step exists | #108 to #121 |

## PRs #121 to #129 (2026-12-24) — placeholders

Read with `gh pr view N` on 2026-12-24 (PR bodies, shortened). Merge tips as GitHub reports them: #121 `15961a4c`, #124 `8168308d`, #123 `23278a4f`, #122 `53cdc62f`, #125 `9ad9b3ab`, #126 `ffe50a8e`, #129 `f683efab`, #128 `65585fce` (= `main` when this was written). #127 is OPEN (draft, fix round). **No id was minted.** A `CON-PENDING-*` value is a placeholder, never a tracker id; the source column is part of the identity.

| Placeholder | Class | Description | Source |
| --- | --- | --- | --- |
| `CON-PENDING-B1-N1`, `-N2` | nit | agent_stack T8 scratch copy omits `scripts/action_prefix_lib.sh`; wording leftovers (also the `test_link_authority` hermetic_lint flags, outside that PR) | #121 review |
| `CON-PENDING-TRIAGE-B1` | process-doc | #121 is now merged; the placeholder trailer still names no real item | #121 |
| `CON-PENDING-T119-F1` to `-F9` | mixed | F1 `art_state` reads a broken parent as absent (rc 77); F2 T119 evidence present but `thresholds.yaml` absent gives rc 77, should FAIL; F3 hardcoded `timeout -k 5 120` literal for CM-HOST-LIMITS-DERIVED; F4 doc exit rows read as judging evidence; F5 three reviewer mutants survive; F6 runner guide census line changed without revision bump; F7 README row order; F8 skip reason stays `topology_unsupported`; F9 a real id is owed for `CON-PENDING-T119-T116-IMPL` | #123 review |
| `CON-PENDING-CENSUS-F1`, `-F2`, `-F3` | minor/nit | allowlist notes of the 8 `ldc_judge.sh` git-read rows; notes of the 3 tagger rows (kind `tag-remote-probe` fits better); wording (16 is the net change, the diff adds 22 rows) | #124 review |
| `CON-PENDING-EVIDENCE-CENSUS` | process-doc | Roadmap-Item placeholder of #124 | #124 |
| `CON-PENDING-TRIAGE-B5` | process-doc | placeholder trailer of #122, #125 and #127; #122 durations UNMEASURED for `prove_mutations.sh`, `prove_adapter_mutations.sh`, `states_mutation_runner.py` (need re-measurement under the real runner); no row for `fastcycle/tests/run_all.sh` aggregate (addressed in direction by #129) | #122, #125, #127 |
| `CON-PENDING-TRIAGE-B6-F6`, `-F7` | minor | F6 both multitrack tests default to RED_MODE=1, which passes with and without the fix (only RED_MODE=0 guards it); F7 `prove_mutations` control fails with TMPDIR on a separate ext4 volume (304 s vs ~32 s on tmpfs), cause not isolated, disk latency suspected, unproven | #126 |
| `CON-PENDING-TRIAGE-B6` | process-doc | placeholder trailer of #126 | #126 |
| `CON-PENDING-TRIAGE-B9`, `-R2-5` | process-doc | placeholder trailer of #129; R2-5 placeholder kept | #129 |
| (no placeholder named in the PR) | owed | #129: r6 unit row 14400 and shard row 7200 are planning caps NOT measured (`UNCONFIRMED:`); a sanctioned detached measurement of r6 and of the shards is owed | #129 |
| (no placeholder named in the PR) | **operator** | #129 R2-4: a heavy run from a standalone clone ends PARTIAL-SKIPS because shards with exit-77 members are SKIP units; treat via topology map, supply consumer files, or accept. Plus `test_review_record_skip_status_red` K3 rc 1 (want 77), cause not established | #129 |
| `CON-PENDING-TRIAGE-B5` (#127 open items) | open | #127: shard target of at most 3600 s per shard MISSED (about 56 s per name, about 12 shards would be needed); shards 2-6 NOT measured; `cm_script_docs_ratchet` fails in a throwaway clone with debt in untouched directories (not compared against base) | #127 |
| `CON-PENDING-TRIAGE-B8` | process-doc | placeholder trailer of #128; round-2 follow-ups R2-1..R2-4 were answered in that PR (not open); one full-run figure there predates the review follow-up and was not re-run in full | #128 |

## Open drafts after #128 (read 2026-12-24)

#127 (head `f0625d25`), #130 (triage of 36 unguarded done-claims, proposal), #131 (triage B10), #132 (CON-423/CON-436 history scan tests) are open drafts; their placeholders are not read into this register until they land.

## Retest-risk findings (read-only probe at 9cd9dc10)

Source: `/mnt/DATA7TB/claude-tmp/reviews/risk_probe/report.md` (throwaway clone, nothing applied to this repository).

| Placeholder | Description | Source |
| --- | --- | --- |
| `CON-PENDING-R9R10-STALE-ANCHORS` | `test_custody_sweep_r9_regression.sh`, `test_fc_entry_r10_regression.sh` and `test_canon_root_rename_con097_red.sh` FAIL on `9cd9dc10` through stale mutation anchors (ruff `noqa` and f-string rewrites) and a missing ALLOW row for `test_gate_token_boundary.sh:121`; `_mutations` fails with it. PR #103 may carry the fix (UNCONFIRMED, may land later) | risk probe |
| `CON-PENDING-R9M2-LOCALE` | R9-M2 needs a strict-stdout UTF-8 locale; under bare `env -i` the mutant is BLIND (surrogateescape). Retest env needs `LANG=en_US.UTF-8` or the test sets `PYTHONIOENCODING=utf-8:strict` | risk probe |
| `CON-PENDING-REFUSED-PLACEHOLDER-ITEMS` | 17 items show `all-mapped-tests-refused` (`recent_work_validate.py` REFUSES declared commands with `<placeholder>` args); REFUSED is neutral in the verdict, so they cannot fail it and inflate `tests_run`; fix is concrete commands in `docs/Issues.md` or excluding REFUSED from `tests_run`. The "19" count is UNCONFIRMED | risk probe |

Note: the same short names (`R2-1`, `R2-3`, `R2-4`) occur in several PRs for different findings; the source column is part of
the identity until real ids exist.
