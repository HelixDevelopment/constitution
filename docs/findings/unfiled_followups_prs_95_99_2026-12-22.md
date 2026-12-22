# Unfiled follow-up register — placeholders named in PRs #95 to #99 (2026-12-22)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-22 |
| Last modified | 2026-12-22T14:37:43Z |
| Status | active |

## Table of contents

- [What this is](#what-this-is)
- [PR #94 — CON-537 slice 1 (what is recorded elsewhere, what is not)](#pr-94--con-537-slice-1-what-is-recorded-elsewhere-what-is-not)
- [PR #95 — git-env census (CON-653)](#pr-95--git-env-census-con-653)
- [PR #96 — tracker refresh](#pr-96--tracker-refresh)
- [PR #97 — section 11.4.305 fix and independent digests](#pr-97--section-114305-fix-and-independent-digests)
- [PR #98 — applier evidence root (CON-313)](#pr-98--applier-evidence-root-con-313)
- [PR #99 — recent-work aggregator coverage (CON-262)](#pr-99--recent-work-aggregator-coverage-con-262)

## What this is

Every `CON-PENDING-*` placeholder the bodies of PRs #95 to #99 name, copied with a one-line description and its source PR.
**Unfiled — id not minted by hand (§11.4.202 / §11.4.302).** Each row becomes a tracked item only through the engine's id
allocator or an operator-run filing step; until then it is an open follow-up, not a closed one. The descriptions are the PR
bodies' own words (read with `gh pr view N`), shortened; nothing was verified again here. Merged tips: #95 `23fa04b6`,
#96 `f593d307`, #97 `6f0bf4bd`, #98 `7e171e85`, #99 `2c9c09f5`. PR #94 (CON-537 slice 1) lists unminted follow-ups with
different names; see the PR #94 section below for what is and is not recorded in this repository.

## PR #94 — CON-537 slice 1 (what is recorded elsewhere, what is not)

Read of `docs/findings/con537*` on 2026-12-22: only **F-4, F-5 and the matrix-runner wiring** are recorded in
[`con537_settle_decision_inventory.md`](con537_settle_decision_inventory.md) (line 139). **R2-2, R2-3, R2-4, R2-5, R2-6 and R3-1 are NOT recorded in any
`con537*` document**; their text exists only in the body of PR #94, which was not re-read for this register, so no description is given here and none is
invented. The only `R3-1` in the `con537*` documents (`con537_sync_engine_forward_fix_2026-12-18.md:408`) is a design amendment and is not shown to be
this PR's follow-up. Until their text is copied from the PR into a tracked item (id allocator or operator filing step), these six are **unfiled and
unrecorded in the repository**, not covered by any CON-537 document.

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
| `CON-PENDING-2` | Stale mutation anchors `re.I` vs `re.IGNORECASE` in `test_anchor_citations_red` | #99 |
| `CON-PENDING-3` | R9-M2 anchor drift in `test_canon_root_rename_con097_red` / `_mutations` | #99 |
| `CON-PENDING-4` | `test_batch_bisect_r3` case B1 | #99 |
| `CON-PENDING-5` | `test_check_deps` leaks scratch files | #99 |
| `CON-PENDING-6` | 19 REFUSED placeholder commands | #99 |
| `CON-PENDING-RUNALL-BUDGET` | The run_all.sh budget change is not CON-262's acceptance; needs its own item | #99 |
| `CON-PENDING-R2-1` (minor) | `--strict` ignores `covered`; add it with a case and mutant, or reword the help | #99 |
| `CON-PENDING-R2-3` (minor) | `measure.sh` in `docs/qa/con669_retest_producibility_2026_12_07/` greps the removed `("PASS","PARTIAL-SKIPS")` literal | #99 |
| `CON-PENDING-R2-4` (nit) | `--write` stderr label says PARTIAL-COVERED when the verdict is FAIL | #99 |
| `CON-PENDING-R2-5` (nit) | In `run_full_suite` the NOTE line precedes the FRESH line, so the prefix lands on the NOTE | #99 |

Note: the same short names (`R2-1`, `R2-3`, `R2-4`) occur in several PRs for different findings; the source column is part of
the identity until real ids exist.
