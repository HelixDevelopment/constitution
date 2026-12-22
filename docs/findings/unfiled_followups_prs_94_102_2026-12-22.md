# Unfiled follow-up register — placeholders named in PRs #94 to #102 (2026-12-22)

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-22 |
| Last modified | 2026-12-22T21:00:00Z |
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
| `CON-PENDING-R22-LUMEN-N1` to `-N3` | Follow-ups N1 to N3 listed in the PR #106 body; their texts are **not copied here** (not read for this revision) | #106 |

## Retest-risk findings (read-only probe at 9cd9dc10)

Source: `/mnt/DATA7TB/claude-tmp/reviews/risk_probe/report.md` (throwaway clone, nothing applied to this repository).

| Placeholder | Description | Source |
| --- | --- | --- |
| `CON-PENDING-R9R10-STALE-ANCHORS` | `test_custody_sweep_r9_regression.sh`, `test_fc_entry_r10_regression.sh` and `test_canon_root_rename_con097_red.sh` FAIL on `9cd9dc10` through stale mutation anchors (ruff `noqa` and f-string rewrites) and a missing ALLOW row for `test_gate_token_boundary.sh:121`; `_mutations` fails with it. PR #103 may carry the fix (UNCONFIRMED, may land later) | risk probe |
| `CON-PENDING-R9M2-LOCALE` | R9-M2 needs a strict-stdout UTF-8 locale; under bare `env -i` the mutant is BLIND (surrogateescape). Retest env needs `LANG=en_US.UTF-8` or the test sets `PYTHONIOENCODING=utf-8:strict` | risk probe |
| `CON-PENDING-REFUSED-PLACEHOLDER-ITEMS` | 17 items show `all-mapped-tests-refused` (`recent_work_validate.py` REFUSES declared commands with `<placeholder>` args); REFUSED is neutral in the verdict, so they cannot fail it and inflate `tests_run`; fix is concrete commands in `docs/Issues.md` or excluding REFUSED from `tests_run`. The "19" count is UNCONFIRMED | risk probe |

Note: the same short names (`R2-1`, `R2-3`, `R2-4`) occur in several PRs for different findings; the source column is part of
the identity until real ids exist.
