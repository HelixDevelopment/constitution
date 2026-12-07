# Verification evidence — `scripts/update.sh` (CON-612 data-safety, CON-613 signal/interrupt)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-03 |
| Last modified | 2026-12-03T20:05:00Z |
| Status | active |
| Item(s) | CON-612, CON-613 |
| Tree verified | worktree `wt-update`, branch `feat/update-sh`, HEAD `c9cc5d5f`, merged to `main` as `f0fcc609` |
| Reviewer | independent agent (did not write the code) |
| Method | own fixtures, own mutations, live before/after contrast |

## Table of contents

- [R2-1 — uncommitted edit to an `assume-unchanged` file (data loss)](#r2-1-uncommitted-edit-to-an-assume-unchanged-file-data-loss)
- [R2-2 — fail-open walk reads (a missing subtree reported as OK)](#r2-2-fail-open-walk-reads-a-missing-subtree-reported-as-ok)
- [Reviewer mutants (all three now KILLED)](#reviewer-mutants-all-three-now-killed)
- [Suite results](#suite-results)
- [Residuals (carried as follow-ups, not waived)](#residuals-carried-as-follow-ups-not-waived)
- [Verdict](#verdict)


## R2-1 — uncommitted edit to an `assume-unchanged` file (data loss)

Mechanism: the publish step ran `git read-tree --reset -u <old>` trusting the stash had captured local
changes, but `git stash create`, `git status --porcelain` and `git diff` all honour the assume-unchanged bit,
so such an edit was in no stash and the reset destroyed it — while the tool printed "local changes kept".

| | pre-fix `8fc21515` | post-fix `c9cc5d5f` |
| --- | --- | --- |
| message | `[1] UPDATED . (1 commit from origin/main, 1120421..20317c9; local changes kept)` | `[1] SKIPPED . (…would be overwritten: hidden.txt (edited); …state unchanged)` |
| exit / RESULT | `0` / `RESULT: OK updated=1` | `0` / `RESULT: OK skipped=1` |
| `hidden.txt` after | **`v2` — the edit was DESTROYED** | `LOCAL-EDIT-MUST-SURVIVE` — intact |
| HEAD | moved to `20317c9` | untouched (`4a6080b`) |

Guard: `hidden_edits()` at `scripts/update.sh:959`, called before any write at `:1016`, at the publish step
`:1230`, and at the third-party checkout `:1348`.

## R2-2 — fail-open walk reads (a missing subtree reported as OK)

Precondition verified in-process: `chmod 000` on `.gitmodules` makes `git config -f .gitmodules --get-regexp`
exit **1** (not 128), which the old code read as "no submodules".

| probe | pre-fix | post-fix |
| --- | --- | --- |
| (a) unreadable `.gitmodules` | `RESULT: OK`, exit **0**, subtree never visited, 0 FAILED | `RESULT: FAILED`, exit **1**, `cannot read .gitmodules (it exists but is not a readable file), so its submodules were not followed` (failed=2) |
| (b) unenterable submodule dir | `SKIPPED sub` + `RESULT: OK` exit **0** | `RESULT: FAILED` exit **1**, `cannot tell whether the submodule is checked out (…cannot be searched), so it and everything below it were not updated` (failed=2) |

Guards: `path_state()` `:498`, `gitmodules_state()` `:1471`, `gitcfg_v()` `:1481`.

## Reviewer mutants (all three now KILLED)

| mutant | scenario | unmutated failures | mutated failures | verdict |
| --- | --- | --- | --- | --- |
| `RM1_ap_drop_any_entry` | `theirs_stash` | 0 | 4 | KILLED |
| `RM5_index_part_of_change_check_dropped` | `stage_during_check` | 0 | 3 | KILLED |
| `RM6_tmpdir_equal_root_allowed` | `tmpdir_root` | 0 | 3 | KILLED |

The new fixes also carry their own paired mutants: `R3_hidden_edit_not_refused`, `R3_hidden_edit_not_detected`,
`R3_hidden_not_rechecked_at_publish`, `R3_gitmodules_unreadable_is_none`, `R3_path_eacces_is_absent`,
`R3_manifest_unreadable_is_none`.

## Suite results

- 10 R2/RM-relevant scenarios, run twice: **`pass=145 fail=0`** both runs, output byte-identical after
  stripping timings (RUN1 481 s, RUN2 610 s).
- Full `tests/update/run_all.sh` did **not** finish inside a 1500 s bound on this loaded host
  (partial: 547 checks ok / 0 failed). **Full-suite determinism is UNCONFIRMED** and is carried as a
  tracked follow-up, not claimed.

## Residuals (carried as follow-ups, not waived)

1. The fail-closed branch of `hidden_edits` for a failed `git ls-files -v` is unexercised; a mutant returning
   "none" survives the scenarios run (`test-instrumentation`, minor).
2. A repository holding a hidden edit ends `SKIPPED` **exit 0** (`process-doc`): defensible under the tool's
   contract (nothing changed, nothing claimed kept), but a reviewer may prefer non-zero.

## Verdict

**GO.** No critical or important `source-defect` remained. Landed as merge commit `f0fcc609`.
