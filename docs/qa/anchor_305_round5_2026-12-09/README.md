# §11.4.305 fifth structural round — round-4 findings R4-1 to R4-6: an ordered sentence record of the whole block, the checked commit is the tagged commit, and root-checking stub seams

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T18:00:00Z |
| Status | active |

Vehicle `anchor2` (`/mnt/DATA7TB/claude-tmp/wt-anchor2`), base `79d89c0b`. Producer: the round-5 fixer subagent
(Claude Opus 5.5). This folder is producer evidence; it is not a review and carries no verdict. Round 5 is the last
round of the review budget (§11.4.276, `R_max` 5); the convergence assessment is in
[convergence_assessment.md](convergence_assessment.md).

## Findings and what was done

| Finding | Change | Proof |
| --- | --- | --- |
| R4-1 | Structural replacement: SENTENCES now compares the `sentence` rows, in table order, with the ORDERED list of every sentence of the WHOLE canonical block (heading through Non-compliance), with multiplicity; each row's `from` is the key of the paragraph it belongs to. The table has 215 rows (154 sentence rows: S001 to S113 kept with their id, class and text, SH01 to SH15 and SP01 to SP26 added, all `unmodelled`) | reviewer mutants RV1 to RV5 (Constitution.md edits verbatim) and the reorder demonstration adopted; O34 to O38 added; O32 rebuilt as the set-comparison checker mutant |
| R4-2 | `scripts/release_tag.sh` refuses a working tree that differs from HEAD (tracked or untracked), records the commit it checks, re-checks HEAD and the tree after the seam, runs the seam with `--root` of the project, and tags exactly the checked commit | `test_release_tag_digest_seam.sh` T6 to T9, mutants M3 to M5; the reviewer's `dirty_tag.sh` and `revert_tag2.sh` re-run (see below) |
| R4-3 | O30 rebuilt: it quotes words that occur once in the block and cross a sentence boundary, with a needle that they are in the block; RV11 (the reviewer's checker mutant verbatim) is run on it | `upstream_fork_transitions_mutation_test.sh` RV11 |
| R4-4 | Every stub seam in the three release tests refuses unless its arguments are exactly `--root <the real project root>`; FS1 and FS2 match the step-4 line exactly; consumer-root cases T8 (release_tag), C65 (tag_and_release) and FS3 (release_all, a linked consumer with a digest pack) added; the reviewer's RV6 is a case of `test_release_all.sh` | RV6 to RV9 run with the reviewer's specs on this tree (see below); RV9 survived the first round-5 commit `3f7bc1e2` (the self-contained fixtures make it equivalent) and is killed by FS3 |
| R4-5 | The canonical gate paragraph names all three tagging scripts, says `release_tag.sh` tags exactly the checked commit, and describes the ordered sentence record; the canonical digest is re-recorded `producer:` (`7a35fff0…`); the compact carriers are byte-identical to `print_compact_excerpts.sh` output (the gate paragraph is not in the excerpt selection), so the compact digest is unchanged | `cm_covenant_114_305_propagation.sh` PASS |
| R4-6 | the reviewer's RV10 fixture (a fragment sentence row) is case RV10-FRAGMENT-SENTENCE-ROW; RV10's target line no longer exists in the round-5 checker, so its analogue O38 disables the whole comparison and is killed by the same fixture | `upstream_fork_transitions_mutation_test.sh` |
| R3-4 | not re-minted (see below) | — |

## RED evidence

| File | What it shows |
| --- | --- |
| `red_transitions_round4_checker.txt` | the round-5 paired test against the round-4 checker and table: 51 passed, 12 failed; RV1 to RV4, the reorder, O35, O36 and O37 gave rc 0 (the set comparison let them through) |
| `red_release_tag_round4_script.txt` | `test_release_tag_digest_seam.sh` against the round-4 `release_tag.sh`: 9 passed, 5 failed (T6, T7, T9 and the M3, M5 discriminators); RV8 (M4) was already killed by T8 on the old script |

## Reviewer mutants on this tree

`mutants.txt` lists RV6 to RV9 applied with the reviewer's own spec files to a local clone of this vehicle and run
with the suite named there: RV6 killed by FS1/FS2, RV7 by C65, RV8 by T8, RV9 by FS3 (and its survival on `3f7bc1e2`,
the RED for FS3). RV1 to RV5, the reorder, RV10 and RV11 are cases of the paired transitions test (see the runs).

## Reviewer reproductions on this tree

`repro.txt` holds the output of the reviewer's `dirty_tag.sh` (dirty and clean) and `revert_tag2.sh` run against a
copy of this tree, without network.

## Two runs

`runs/` holds every suite run twice on the final tree; `runs/summary.txt` lists rc, counts and the sha256 of each
output after replacing temp paths.

## R3-4: item-id collisions (not re-minted; operator decision owed, §11.4.66)

Measured in this worktree with `git log --all --grep 'Roadmap-Item: CON-<n>'` (no fetch; local refs only):

- CON-679: four commits of 2026-12-05 (`35984b30`, `0fbb32af`, `fc476a67`, `52248269`, setup and full-suite fixes).
- CON-680: `be66a31a` (2026-12-05, the §11.4.301 cost policy).
- CON-681: `1674ec54` (this vehicle's third round) and this commit.
- CON-682: `f65534d0` (2026-12-05, args-file `reject()`); this vehicle also cites CON-682 for the compact-size budget.

The fourth-round README lists the collisions seen on other refs. This round keeps `Roadmap-Item: CON-681` as the brief
asks; which id this landing should carry is an operator decision, not taken here.

## Not claimed (§11.4.6)

- `upstream_fork_transitions_check.py` is run only by its paired test; measured, no release seam or other script
  calls it. Wiring it into a seam is not done in this round.
- `unmodelled` is a recorded judgement, not a proof; a co-edit of text and table, and a wrong `from`/`to` on a rule
  row, stay review territory.
- `test_release_all.sh` keeps the pre-existing failure "no prompt was shown even with a terminal".
- Every digest is `producer:` only; the strict seam refuses them until an independent review binds them.
- CHANGELOG `.html`/`.pdf` twins were not regenerated in this round.
