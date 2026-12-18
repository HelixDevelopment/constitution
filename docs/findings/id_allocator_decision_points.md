# id_allocator, decision-point inventory: every place that can hand out an id something else holds (CON-2001)

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-18 |
| Last modified | 2026-12-18 |
| Status | active |
| Roadmap item | CON-2001 |
| Tool | `scripts/workable-items/id_allocator.py` |
| Tests | `V2R3Test`, `V2R4Test`, `V2S1Test`, `V2S1Reftable`, `V2S1Files` in `scripts/workable-items/tests/test_id_allocator.py` |
| Mutants | `V2R3-*`, `V2R4-*`, `V2R5-*`, `RS1-*`, `V2S1-*` in `scripts/workable-items/tests/id_allocator_mutants.py` |

## Why this document exists

Review rounds 3 and 4 found the same class twice: the shipped code was right, but a decision point that
decides whether an id may be handed out had no test, so a reviewer mutant of that point survived and
gave out an id another allocator or a member worktree held (§11.4.194(6)(d), §11.4.235(D),
§11.4.276(C)). Round 5 does not add one test per mutant. It lists every such decision point (the class),
names the deterministic test that proves each, and registers a mutant of each. A decision point is a
branch of the tool whose wrong outcome is "an id that something else holds is printed or reserved".

How to read the table: **Path** is `auto` (`reserve`), `id` (`reserve --id`), `next` (read only) or `all`;
**Test** names a test of `V2R4Test` unless another class is given; **Mutant** is the registered mutant that
makes the point wrong; a mutant marked `RM4-n` is the round-4 reviewer's, adopted.

## The inventory

### A. Is a number used? (`Scan.used`, `next_free`, `ref_held`, the reservation ref names)

| # | Decision point | Path | Test | Mutant |
| --- | --- | --- | --- | --- |
| A1 | a number in `reserved` is used | all | `test_r4_scan_used_precedence_and_sources` | `V2R4-used-ignores-reserved` |
| A2 | a number in `db_ids` is used | all | same | `V2R4-used-ignores-database` |
| A3 | a number in `mentioned` is used | all | same | `V2R4-used-ignores-mentions` |
| A4 | the probe of a ref in no listing counts for `next`/`check` | next | same | `V2R4-used-probe-never` |
| A5 | the probe does NOT count while reserving (a late ref is met by update-ref) | auto, id | same | `V2R4-used-probe-always` |
| A6 | `ref_held` asks for both spellings (`CON-8`, `CON-008`) | next | `test_r4_ref_held_looks_up_both_spellings` | `V2R4-ref-held-one-spelling` |
| A7 | a reservation ref name is a used number: `next` (by the probe too) and `reserve` (which does not probe, and starts after every reservation instead of losing a race to each, 55 > the race budget) | next, auto | `test_r4_reservation_ref_counts_as_used_by_next`, `test_r4_auto_reserve_starts_after_every_reservation_ref` | `V2R4-reservation-ref-not-counted` |
| A8 | after a lost race the next candidate is checked again and a mentioned number is skipped | auto | `test_r4_auto_reserve_skips_a_mention_after_a_lost_race` | `V2R4-auto-reserve-no-skip` |
| A9 | `--id` of a used number (reserved, database, mention) is refused | id | `test_r4_reserve_id_used_is_refused_for_each_source` | `V2R4-reserve-id-ignores-used` |

### B. Creating the reference (`reserve`, `create_ref`)

| # | Decision point | Path | Test | Mutant |
| --- | --- | --- | --- | --- |
| B1 | a failed create with the ref present is a lost race, a ref with ANOTHER allocator's note | auto | `IdAllocatorTest.test_create_only_refuses_existing_ref_from_race`, `test_race_loser_after_scan_never_overwrites`, `V2R3Test.test_r3_identical_note_stale_scan_api` | `V2R3-identical-note-claimed` (the branch of this point it can reach: the note) |
| B2 | a failed create with a ref holding a note byte-identical to ours is still a lost race (R3 F3, automatic path; the note is the one the tool writes) | auto | `V2R3Test.test_r3_identical_note_at_create_is_a_lost_race` | `V2R3-identical-note-claimed` |
| B3 | the same, `--id` branch (R4-1) | id | `test_r4_reserve_id_identical_note_is_a_lost_race` | `V2R4-id-identical-note-claimed` (RM4-10) |
| B4 | `--id` lost race with another note is refused, "already exists" | id | `test_r4_reserve_id_other_note_is_a_lost_race`, `..._does_not_give_another_id` | `V2R5-rm5-3-id-lost-race-claimed` (RM5-3; round 5 R5-2: the earlier registration was a duplicate of `RX4-lost-race-number-not-marked` and did not break this point) |
| B5 | a lost race is remembered (`scan.reserved.add`) so the next candidate moves on | auto | `test_r4_race_loss_is_remembered_and_budgeted`, `IdAllocatorTest.test_reserve_skips_do_not_consume_race_budget` | `RX4-lost-race-number-not-marked` |
| B6 | the race budget is bounded (BLIND "contention") | auto | same | `V2R4-race-budget-unbounded` |
| B7 | after exit 0 the ref read back must hold OUR blob: another allocator's note (R4-2) | auto, id | `test_r4_read_back_finds_another_note_is_blind` | `V2R4-readback-by-presence` (RM4-1) |
| B8 | after exit 0 the ref must exist (no ref) | auto, id | `test_r4_read_back_finds_no_ref_is_blind`, `Round`-class `test_vis_reservation_read_back` | `V2R5-rm5-2-readback-accepts-absent` (RM5-2; round 5 R5-2) |
| B9 | a symbolic ref at the reservation name is "taken" (`--no-deref`) | auto, id | `test_r4_create_ref_symbolic_ref_at_the_name_is_taken` | `V2R4-create-ref-symbolic-dropped` |
| B10 | a failure with no ref and a lock file is BLIND, whatever the length of git's error line | auto, id | `V2R3Test.test_r3_lock_refusal_with_a_long_path` (path longer than 200 characters) and `..._short_path` | `V2-lock-read-as-reservation`, `V2R4-lock-file-not-checked` |

### C. Re-checking after the ref exists (`confirm`, `scan_repo(own_ref=)`, `absorb`)

| # | Decision point | Path | Test | Mutant |
| --- | --- | --- | --- | --- |
| C1 | our own ref is left out of the re-check, by NAME | auto, id | `test_r4_confirm_sees_each_source_and_leaves_only_our_ref_out` | `V2R4-own-ref-not-filtered` |
| C2 | another ref that names the same object as ours (another spelling) is NOT left out (R4-6) | auto, id | `test_r4_other_spelling_with_our_note_still_counts` | `V2R4-own-ref-filtered-by-object` (RM4-3) |
| C3 | the re-check does not probe (our own ref would count) | auto, id | C1 test | `V2R4-confirm-probes` |
| C4 | a re-check that is incomplete is BLIND, for `unknown` and for `unreadable` | auto, id | `test_r4_confirm_incomplete_recheck_is_blind` | `V2R2-confirm-incomplete-not-blind` |
| C5 | `absorb` keeps the first read's reservations | auto, id | `V2R3Test.test_r3_reservation_seen_by_first_read_stays_used`, `..._absorb_keeps_reservations_of_the_earlier_read` | `V2R3-absorb-drops-reserved` |
| C6 | `absorb` keeps the first read's mentions (R4-5) | auto, id | `test_r4_mention_seen_by_first_read_stays_used`, `test_r4_absorb_keeps_everything_the_earlier_read_saw` | `V2R4-absorb-drops-mentions` (RM4-6) |
| C7 | `absorb` keeps the first read's database rows (equivalent for duplicate safety on the command line, see below; tested at the unit level) | auto, id | `test_r4_absorb_keeps_everything_the_earlier_read_saw` | `V2R4-absorb-drops-db-rows` (RM4-5), `V2R4-absorb-earlier-db-rows-win` |
| C8 | `absorb` keeps `unknown` and `unreadable` (unreachable from the command line, which stops before `absorb` when the first read is incomplete; tested at the unit level) | auto, id | same | `V2R4-absorb-drops-unknown`, `V2R4-absorb-drops-unreadable` |

### D. Membership of a listed worktree (`member_worktrees`, `classify`, `unlisted_registrations`)

| # | Decision point | Path | Test | Mutant |
| --- | --- | --- | --- | --- |
| D1 | "this worktree" is told by its real path, not by the last component (R4-4) | all | `test_r4_member_with_the_same_leaf_name_is_read` | `V2R4-self-by-leaf-name` (RM4-9) |
| D2 | the registered path of a member is a link: it is read at its target | all | `V2R3Test.test_r3_member_worktree_through_symlink_*` | `V2R3-worktree-top-not-resolved` |
| D3 | a member whose path is a link to a volume that is not mounted is "cannot tell" (R4-3, `lstat`, not `stat`) | all | `test_r4_member_link_to_unmounted_volume_is_blind`, `test_r4_classify_prunable_dangling_link_is_unknown` | `V2R4-prunable-stat-follows-link` (RM4-7) is RETIRED in round 5: since R5-1 a prunable absent path is "cannot tell" whether `stat` or `lstat` is used, so the mutant is equivalent; the dangling-link case stays covered by the two tests, which still pass |
| D4 | a bare entry is not a member | all | `test_r4_classify_bare_is_not_a_member` | `V2R4-classify-bare-is-member` |
| D5 | prunable with an absent path (also: a path below a file) is NOT proof of non-membership: "cannot tell", BLIND until `git worktree prune` or `git worktree repair` (round 5 R5-1, operator decision 2026-12-18, option a; a worktree moved by hand or on an unmounted volume leaves exactly this) | all | `test_r4_classify_prunable_gone_is_not_a_member`, `..._under_a_file_...`, `test_r4_prunable_gone_member_is_not_read_and_not_blind` (with the prune control), `test_r5_moved_member_is_blind_not_a_duplicate` (P5d, with the repair control), `test_r5_member_parent_moved_to_unmounted_volume_is_blind` (P5a), `test_r5_locked_absent_member_is_blind` | `V2R5-prunable-absent-is-not`, `V2R5-prunable-absent-no-advice`, `V2R5-absent-member-skipped-before-classify`, `V2R5-unknown-prunable-not-recorded`, `V2R5-unknown-absent-not-recorded`, `V2R5-absent-prunable-reason-lost`; the old mutant `V2R4-prunable-gone-member-blind` is retired (it is the shipped behaviour now) and `V2R4-classify-not-a-directory-unknown` is retired (equivalent now: a path below a file is also "cannot tell") |
| D6 | prunable, path present, no `.git` link: "cannot tell" | all | `test_r4_classify_prunable_present_without_git_link_is_unknown` | `V2R4-classify-no-git-link-is-proof` |
| D7 | not prunable (or locked) with an absent path: "cannot tell" | all | `test_r4_classify_not_prunable_absent_path_is_unknown`, `test_rv_worktree_unexaminable_at_third_read` | `R4-absent-registered-is-not`, `V2R5-locked-absent-is-not`, `V2R5-unlocked-absent-is-not` |
| D8 | git cannot run in the path: "cannot tell" | all | `test_r4_classify_not_a_repository_is_unknown` | `V2R4-classify-not-a-repository-is-not-member` |
| D9 | git at the registered path reports another repository: "cannot tell" (never "not a member": the registered working copy may have been moved and something new made there; review s1 S1-1b, operator decision 2026-12-18 fail closed) | all | `test_r4_classify_other_repository_is_not_a_member` (renamed in meaning: it expects `unknown`), `test_s1n_moved_member_new_repository_at_old_path`, `test_s1_classify_never_answers_not_except_bare` | `R3-member-no-common-dir`, `V2S1-classify-other-repo-is-not` |
| D10 | its top level is elsewhere (`core.worktree`, also in `config.worktree`): "cannot tell" (the registration's working copy is another directory; review s1 S1-1c) | all | `test_r4_classify_core_worktree_elsewhere_is_not_a_member` (expects `unknown`), `test_s1p_core_worktree_member_copy_elsewhere` | `R3-member-no-toplevel`, `V2S1-core-worktree-elsewhere-is-not` |
| D11 | an ordinary linked worktree is a member and is read | all | `test_r4_classify_ordinary_linked_worktree_is_a_member`, `V2R3Test` | (every D mutant) |
| D12 | a "cannot tell" worktree is recorded in `unknown` (BLIND), not read as a member | all | `test_r4_member_link_to_unmounted_volume_is_blind` | `V2R4-unknown-worktree-read-as-member` |
| D13 | the HEAD of every listed worktree is a tip (a detached HEAD is on no ref; since R5-1 the test uses a path that holds another repository, a proven non-member, because an absent prunable path is now BLIND) | all | `test_r4_member_detached_head_row_is_read` | `V2R4-worktree-heads-not-tips` |
| D14 | a registration that git does not list is "cannot tell" | all | `test_r4_unlisted_registration_is_blind` | `R4-unlisted-registrations-ignored`, `V2R5-rm5-22-unknown-counted-as-not`, `V2R5-incomplete-ignores-unknown` |

### F. Other unreadable or absent inputs read as "not a member" (round 5 R5-1 class: every place an absent or unreadable path is mapped to "not")

| # | Decision point | Path | Test | Mutant |
| --- | --- | --- | --- | --- |
| F1 | prunable, the path cannot be examined (permissions, an unsearchable parent): "cannot tell" | all | `test_r4_prunable_unreadable_path_is_blind`, `test_r4_unsearchable_parent_is_blind` | `V2R5-rm5-21-prunable-unexaminable-path-is-not` |
| F2 | prunable, the `.git` link cannot be examined: "cannot tell" | all | `test_r4_prunable_unreadable_path_is_blind` | `V2R5-prunable-gitlink-unexaminable-is-not` |
| F3 | git reports no top level in the path: "cannot tell" | all | `test_r5_no_top_level_is_blind` | `V2R5-no-toplevel-is-not` |
| F4 | a worktree whose path is absent is recorded in `unknown`, not skipped, whatever the registration says | all | `test_r5_moved_member_is_blind_not_a_duplicate` | `V2R5-absent-member-skipped-before-classify`, `V2R5-unknown-absent-not-recorded` |
| F5 | `incomplete()` counts `unknown` | all | `test_r5_moved_member_is_blind_not_a_duplicate`, `test_r4_unlisted_registration_is_blind` | `V2R5-incomplete-ignores-unknown` |
| F6 | a `cannot tell` worktree is counted as not a member in `member_worktrees` | all | `test_r4_unlisted_registration_is_blind`, `test_r4_unsearchable_parent_is_blind` | `V2R5-rm5-22-unknown-counted-as-not` |
| F7 | prunable and absent is neither a member nor a present directory (`member` is never an answer without git running there); a present prunable path without a `.git` link is not a member either | all | `test_r4_classify_prunable_gone_is_not_a_member`, `test_r5_moved_member_is_blind_not_a_duplicate`, `test_r4_classify_prunable_present_without_git_link_is_unknown` | `V2R5-prunable-absent-is-member`, `V2R5-prunable-present-no-link-is-member` |
| F8 | not prunable, the path cannot be examined: "cannot tell" | all | `test_r4_unsearchable_parent_is_blind` | `V2R5-nonprunable-path-oserror-is-not` |

### G. The checks of `main` and the other points a review found without a row (round 5 R5-2)

| # | Decision point | Path | Test | Mutant |
| --- | --- | --- | --- | --- |
| G1 | `reserve` refuses `--no-tree-scan` (line ~3093) | auto, id | `test_reserve_refuses_partial_scan` | `V2R5-rm5-8-reserve-allows-no-tree-scan` |
| G2 | the first read incomplete is BLIND for `next` and `reserve` (lines ~3043, 3096) | next, auto, id | `test_r4_cannot_tell_semantics_per_command` | `V2R5-incomplete-ignores-unknown` (the mechanism) |
| G3 | the second read exists and its incompleteness is BLIND, nothing reserved (line ~3102, R5-3) | auto, id | `test_r5_second_read_incomplete_reserves_nothing` | `V2R5-rm5-16-second-read-incomplete-ignored` |
| G4 | `main` acts on `confirm`'s answer: a use found by the third read refuses (line ~3116) | auto, id | `test_f2_at_create_uncommitted_row`, `test_f2_at_create_ref_name` | `V2R5-rm5-7-main-ignores-late-use`, `V2R5-rm5-13-confirm-checks-only-reserved` |
| G5 | `create_ref`: a writer that fails with no ref and no lock file is BLIND, not "created" (line ~2745) | auto, id | `test_f5_writer_that_does_not_work_is_blind` | `V2R5-rm5-9-update-ref-failure-read-as-created` |
| G6 | `create_ref`: a lost race is seen through `rev-parse` and through `symbolic-ref` | auto, id | `test_r4_create_ref_symbolic_ref_at_the_name_is_taken`, `test_create_only_refuses_existing_ref_from_race` | `V2R5-rm5-5-taken-only-by-symref` |
| G7 | the stand-in rule for record 0 (a repository whose first listed record is this worktree named by its git directory), lines ~1807, 1826 | all | `test_rv3_main_worktree_db_counts_from_linked` | `V2R5-rm5-1-stands-in-or` |
| G8 | source selection: every member's database is read (`members[1:]`) | all | `test_sibling_worktree_uncommitted_db_counts`, `test_r4_member_with_the_same_leaf_name_is_read` | `V2R5-rm5-18-first-member-db-skipped` |
| G9 | source selection: other worktrees' private refs are database tips | all | `test_vis_other_worktree_private_ref_is_read` | `V2R5-rm5-19-other-refs-not-db-tips` |
| G10 | source selection: a mention after `/` (a ref name, a path) is a mention; a zero-padded reservation name is a reservation | all | `test_r4_mention_seen_by_first_read_stays_used`, `test_ref_name_is_read`, `test_r4_auto_reserve_starts_after_every_reservation_ref` | `V2R5-rm5-10-mention-lookbehind-excludes-slash`, `V2R5-rm5-20-reserved-name-zero-padded-is-text` |
| G11 | the own ref is left out by NAME and not by number (every spelling counts) | auto, id | `test_r4_other_spelling_with_our_note_still_counts`, `test_r4_confirm_sees_each_source_and_leaves_only_our_ref_out` | `V2R5-rm5-12-own-ref-filtered-by-number` |
| G12 | `--id` and automatic lost races are never returned as success | id, auto | `test_r4_reserve_id_*`, `test_r4_race_loss_is_remembered_and_budgeted` | `V2R5-rm5-3-id-lost-race-claimed`, `V2R5-rm5-4-auto-lost-race-claimed` |

### E. Ref spellings and formats

| # | Decision point | Path | Test | Mutant |
| --- | --- | --- | --- | --- |
| E1 | two spellings of a reservation name (`CON-8`, `CON-008`) | all | A6, C2 | A6, C2 |
| E2 | the reftable format is cross-checked, other formats are BLIND | all | existing `Round`/`Visibility` tests (`test_vis_*ref*`); reftable needs a git built with it, not run where unavailable | existing R-mutants |

### H. Review s1 (fail closed on any doubt; operator decision 2026-12-18)

The class found by review s1: **a source that cannot be told is read as a source that is empty**. Each
row is a decision point by property (not by the reviewer's instance); every row has a test and at least one
registered mutant. Tests are in `V2S1Test` (reftable rows also in `V2S1Reftable`/`V2S1Files`, which run
the same checks on both ref formats).

| # | Property | Path | Test | Mutant |
| --- | --- | --- | --- | --- |
| H1 | a listed, non-bare worktree is "not a member" NEVER: `classify` answers `member` or `unknown` (`not` only for a bare entry) | all | `test_s1_classify_never_answers_not_except_bare` | `V2S1-classify-no-dotgit-entry-is-not`, `V2S1-classify-other-repo-is-not`, `V2S1-core-worktree-elsewhere-is-not`, `R4-absent-registered-is-not` |
| H2 | no `.git` entry at the registered path (git would walk up to an enclosing repository): `unknown` | all | `test_s1a_locked_mountpoint_root_inside_this_repository`, `test_s1d_unlocked_mountpoint_root_inside_this_repository`, `test_s1i_locked_member_dot_git_removed_inside_this_repository` | `V2S1-classify-no-dotgit-entry-is-not` |
| H3 | another repository at the path: `unknown` | all | `test_s1b_locked_mountpoint_root_inside_another_repository`, `test_s1n_moved_member_new_repository_at_old_path` | `V2S1-classify-other-repo-is-not`, `R5-other-repository-is-member` |
| H4 | the registration identity: the git directory git reports at the path must be this repository\'s registration whose `gitdir` file names the path and whose `.git` entry names it back | all | `test_s1_gitfile_names_another_registration` | `V2S1-registration-identity-dropped`, `V2S1-registration-is-main-always-true`, `V2S1-registration-gitdir-file-ignored`, `V2S1-registration-parent-dir-ignored` |
| H5 | `core.worktree` (config or `config.worktree`) puts the working copy elsewhere: `unknown` | all | `test_s1p_core_worktree_member_copy_elsewhere` | `V2S1-core-worktree-elsewhere-is-not`, `RS1-classify-top-not-resolved` |
| H6 | a dangling symbolic link, leaf or PARENT, on the path of a database file is BLIND (never "absent"); a component that cannot be examined is BLIND | all | `test_s1e_member_docs_dir_on_unmounted_volume`, `test_s1f_this_worktree_docs_dir_on_unmounted_volume`, `test_s1_extra_db_behind_a_dangling_parent_is_blind`, `test_s1_stat_present_by_property`, `test_s1_unexaminable_parent_is_blind` | `RS1-stat-dangling-link-absent`, `V2S1-absent-proof-dangling-parent-is-absent`, `V2S1-absent-proof-unexaminable-is-absent`, `RS1-stat-oserror-absent` |
| H7 | a registration entry that is a symbolic link is `unknown` | all | `test_s1j_registration_dir_is_dangling_link`, `test_s1_registration_dir_is_a_live_link` | `V2S1-registration-link-skipped` |
| H8 | `<common>/worktrees` that is a dangling link is BLIND, not "no registrations" | all | `test_s1s_registrations_directory_is_dangling_link`, `test_s1_registration_dirs_by_property` | `V2S1-registration-dirs-dangling-is-none` |
| H9 | reftable: the per-worktree refs of EVERY registration and of the common directory are read (not only of the worktrees the tool classed as members) | all | `test_s1m_private_ref_of_a_registration_is_read`, `test_s1m_private_ref_of_a_registration_whose_path_is_another_repository`, `test_s1m_private_ref_read_for_every_registration_by_property` | `RS1-reftable-per-worktree-refs-dropped`, `V2S1-reftable-name-filter-inverted`, `RS1-other-wt-dirs-common-only` |
| H10 | the pseudo-refs `FETCH_HEAD MERGE_HEAD ORIG_HEAD CHERRY_PICK_HEAD REVERT_HEAD REBASE_HEAD AUTO_MERGE BISECT_HEAD` of this worktree, of every registration and of the common directory are tips; a damaged one, one naming a missing object, a non-regular file is BLIND | all | `test_s1_pseudo_refs_each_name_a_tip`, `test_s1_pseudo_ref_of_a_member_names_a_tip`, `test_s1_fetch_head_not_for_merge_line_is_read`, `test_s1_pseudo_ref_malformed_is_blind`, `test_s1_pseudo_ref_naming_a_missing_object_is_blind`, `test_s1_empty_fetch_head_is_nothing`, `test_s1u_conflicted_pull_from_url_incoming_row` | `V2S1-pseudo-ref-<name>-dropped` (8), `V2S1-pseudo-ref-member-dirs-not-read`, `V2S1-pseudo-ref-read-not-collected`, `V2S1-pseudo-ref-malformed-accepted`, `V2S1-pseudo-ref-missing-object-ignored`, `V2S1-pseudo-ref-empty-accepted`, `V2S1-pseudo-ref-not-regular-accepted`, `V2S1-state-tips-not-merged-into-other-refs` |
| H11 | the git index of this worktree AND of every member is a source: staged-only rows and the three sides (stages 1 to 3) of a conflicted database | all | `test_s1t_staged_only_row_in_this_worktree`, `test_s1_staged_only_row_in_a_member`, `test_s1_conflicted_index_alone_stage_three` | `V2S1-index-members-dropped`, `V2S1-index-this-worktree-dropped`, `V2S1-index-conflict-stages-dropped`, `V2S1-index-mode-unchecked`, `V2S1-index-parts-file-only` |
| H12 | a rebase, `git am` or cherry-pick/revert sequence in progress (`rebase-merge`, `rebase-apply`, `sequencer`) in any registration is BLIND | all | `test_s1_rebase_in_progress_is_blind`, `test_s1_sequencer_and_rebase_apply_dirs_are_blind`, `test_s1_rebase_in_a_member_is_blind` | `V2S1-in-progress-<name>-ignored` (3) |
| H13 | a locked member\'s HEAD commit is a tip (T1) | all | `test_s1q_locked_member_detached_head_commit_is_read`, `test_s1_unlocked_member_detached_head_commit_is_read` | `V2S1-locked-head-not-a-tip-ported` |
| H14 | `check` and `audit` never say "free"/clean while a worktree cannot be told | check, audit | `test_s1_check_and_audit_never_say_free_when_blind` | `RS1-check-unknown-reads-free` |
| H15 | a listed prunable registration whose path is absent is BLIND, not "free" | all | `test_s1_listed_prunable_registration_is_blind_not_free` | `V2R5-absent-prunable-reason-lost` |

## Equivalent mutants, stated

- `V2R4-absorb-drops-db-rows` (the round-4 reviewer's RM4-5) cannot change the answer on the command
  line: `read_tables` reports every id of a database row as a mention too, `absorb` keeps mentions, and a
  mention counts as used. It changes only `max_authoritative` (the first candidate), never whether a
  number is used. It is kept as a registered mutant because the unit test of `absorb` kills it.
- `max_authoritative` ignoring `reserved` is equivalent FOR DUPLICATE SAFETY (`used` skips a reserved
  number); it is not equivalent in behaviour (it moves the first candidate; `test_reservation_raises_max` kills it, RM5-20). No mutant is registered for it.
- Round 5: the reviewer's `RM5-6` (prunable with a `.git` entry present taken as proof) is unreachable but for a
  timing window (git 2.53.0 does not list a member whose `.git` entry is a dangling link as prunable), so it is not registered.
- The `unknown` and `unreadable` members of `absorb` are unreachable from the command line (the first
  incomplete read ends the call before `absorb`); their tests are unit tests.

## What the enumeration did not close

- Branches of `member_worktrees` that end in BLIND without a duplicate behind them (no HEAD for a record, a
  missing registration for a non-prunable linked record, an unreadable common directory) are covered by
  the earlier `Round4Test` and `VisibilityTest` tests; no new mutant of them was registered in round 5.
- The reftable format is exercised by `V2S1Reftable` (reftable) and `V2S1Files` (files), which skip when git
  cannot make the format. Review s1 minors: T1 is row H13, T3 and T4 are fixed in the tests where cheap
  (`test_r5_half_written_registration` now requires exit 2); P3 (F6 listed after F8) is fixed above.
- P2 stays carried and UNFILED: N1 to N10 (the earlier non-blocking notes) were not filed as tracker items
  by this round; stated, not claimed.
- The classes that other findings own (database read, content views, caches) are NOT outside the class: a source
  that is not read is an id handed out while something holds it. They are covered by the tests of earlier
  rounds (`Round9DbReadTest`, `Round10Test` to `Round13Test`, `VisibilityTest`, `V2Test`, `V2R2Test`), each with
  its registered mutants, and the source-selection points that a review mutated are rows G7 to G11 above. The
  complete mapping of every database-read and content-view branch to a row is NOT done here (R5-2 residual,
  stated, not claimed).
