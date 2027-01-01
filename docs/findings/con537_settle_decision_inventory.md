# CON-537 settle-decision inventory: every member of the "is this path provably not the write's" decision space

**Revision:** 6
**Last modified:** 2026-12-21T22:00:00Z

Part of the CON-537 forward fix ([findings](con537_sync_engine_forward_fix_2026-12-18.md)). This table is the class
inventory of review round 3: after a failed `git merge --ff-only` (HEAD and index unchanged) the engine decides, per
path, whether the work-tree content is provably NOT the write's ("settled"). The function is
`work_tree_left_target_content` in `scripts/sync/sync_all_upstreams.py`. Rule: every member below has an expected
decision, a test that proves it by behaviour and a mutant that breaks it; everything undecidable fails closed
(NOT settled, the marker is kept; nothing the engine could tell is lost, and what it cannot tell is kept, not cleared).

Reading the columns: "blamed" = not settled (write marker kept, `write-left-changes`); "settled" = the content is
provably not the write's. Tests are in `tests/sync/test_unit.py` (`Con537ForwardFix` = scripted git answers,
`Con537RealGit` = a real repository). Mutants are in `tests/sync/test_mutations.py`; `RV*` are the round-2 reviewer
mutants, `RV4*` the round-4 reviewer's (re-expressed on the one-predicate code), `AG*` the round-5 fixer's, `S15..S63` and `CF*` earlier fixers'. A mutant "dies" when the named suite fails with it applied.

| Id | Member of the decision space | Expected | Proving test(s) | Breaking mutant(s) |
| --- | --- | --- | --- | --- |
| I01 | tracked path whose content equals the target blob | blamed | `test_real_modified_path_holding_the_target_is_not_settled` | CF05, CF10 |
| I02 | tracked path with the user's own content (neither index nor target nor prefix) | settled | `test_real_git_compare_golden_false_user_edit` | CF10 (inverted compare) |
| I03 | target adds a path in a NEW directory | blamed | `test_rt_a_*`, `test_real_target_adds_a_path_in_a_new_directory_*` | RV01 |
| I04 | non-target changed path sorting FIRST (user recreated a file) | the scan goes on, later target path blamed | `test_rt_b_*`, `test_real_a_users_recreated_file_*` | RV02 |
| I05 | absent target-added path sorting first | the scan goes on | `test_rt_c_*`, `test_real_an_added_path_the_user_removed_*` | RV03 |
| I06 | binary partial write (a byte prefix, not valid text) | blamed; a user edit of it settled | `test_rt_d_*`, `test_real_partial_binary_write_*` | RV04, S20 |
| I07 | `core.ignorecase` spellings | unset/false/no/off/0 = not folding; everything else (true, yes, on, 1, 2, empty, unknown) = folding = blamed | `test_rt_e_*`, `test_rt_e2_*`, `test_inv_i07_*`, two real-git tests | RV05, RV12, S28 |
| I08 | `.gitattributes` removed by the target | not decided (blamed) | `test_rt_f_*` | RV06 |
| I09 | symlink with a non-ASCII link text added by the target | blamed (hash over bytes) | `test_rt_h_*`, `test_real_symlink_with_non_ascii_*`, `test_inv_i26_symlink_text_*` | RV08 |
| I10 | `.gitattributes` in a sub-directory changes | not decided | `test_rt_i_*` | RV09 |
| I11 | path that cannot be hashed (unreadable, too large, not regular) while the later read works | blamed | `test_rt_j_*` | CF07 (not equivalent), RV10, RV11 |
| I12 | non-UTF-8 name added by the target; a user file at that name | blamed; user file at it settled; two such names stay two | `test_rt_k_*`, `test_inv_i12_*`, `test_inv_i14_*`, two real-git tests | S32, S18, S19, S20 |
| I13 | budget of materialisations spent | undecidable (blamed), never "other" | `test_rt_l_*` | RV13 |
| I14 | status record with a replacement character | clean=False (blamed) | `test_inv_i14_*` | RV14 |
| I15 | two names that differ only in undecodable bytes | two paths | `test_inv_i14_*` | S32 |
| I16 | plain-text (lossy) listings from git | not decided | `test_inv_i16_*` | S18, S19 |
| I17 | exact bytes that really contain U+FFFD | decided | `test_inv_i17_*` | S18 |
| I18 | hidden-paths listing that does not answer or is lossy | not settled | `test_inv_i18_*` | S15 |
| I19 | `.gitattributes` itself changed or added in the work tree | not decided | `test_inv_i19_*`, `test_real_gitattributes_edited_*` | S26 |
| I20 | untracked `.gitattributes` in an ancestor directory | not decided | `test_inv_i20_*`, `test_real_untracked_gitattributes_*` | S24, S25 |
| I21 | render inputs BY VALUE (round 4): a `filter.<d>.smudge`/`.process` (any scope), any `core.attributesfile`, `core.autocrlf` whose last value is not false/no/off/0/input (valueless = on), `core.eol` other than `lf` blame; `filter.<d>.clean`/`required`, autocrlf false/input, eol lf do not; or the read did not answer; read once and lazily; non-deterministic smudge; the compare never runs a filter program | content compare undecidable (blamed) | `test_inv_i21_*`, `test_real_non_deterministic_smudge_*`, `test_real_a_filter_program_is_never_run_*`, `test_real_a_users_edit_under_a_configured_filter_*` | S21, S22, S23, S45-S50 |
| I22 | eol=crlf / ident / smudge path written by the target | blamed (conservative) | `test_real_eol_filter_*`, `test_real_ident_*`, `test_real_smudge_*` | CF14 |
| I23 | user edit under an eol filter | settled in the round-2 setup; blamed under a configured filter (stated cost, I21) | `test_real_user_edit_under_an_eol_filter_is_settled` | R06 (the review's mutant kills it); golden-FALSE row |
| I24 | assume-unchanged / skip-worktree paths (tag irrelevant: every lower-case tag and `S`) | candidates when in the target; a path PRESENT before the write and ABSENT after is blamed; a path absent before is the user's (sparse cone); user content settled | `test_inv_i24_*`, `test_inv_i37_*`, three real-git tests | S16, S34, S58-S61 |
| I25 | hidden path the target removes and that is absent on disk | blamed when present before (or when presence-before is unknown) | `test_inv_i25_*` | S17, S58, S59 |
| I26 | symlinks: non-ASCII name, readlink failure, ELOOP swap, size change between stat and read, str or bytes path | blamed / unreadable = blamed | `test_inv_i26_*` (five tests), FIFO and symlink swap tests | CF04, RV08, CF22 |
| I27 | FIFO swapped in | not settled and returns | `test_real_fifo_swapped_in_*` | CF20..22, RM1, RM2 |
| I28 | user content containing a real replacement character; lossy `cat-file` text | user edit; lossy undecidable | `test_inv_i28_*` | RV04, S29 |
| I29 | empty file | a prefix of everything (blamed) | `test_inv_i29_*` | CF13 |
| I30 | partial write (prefix) text | blamed | `test_real_partial_write_*` | CF13 |
| I31 | directory replaced by a file / file by a directory | blamed | `test_real_directory_*`, `test_real_file_replaced_*` | CF20, CF21 |
| I32 | directory where the target has a file | blamed | `test_inv_i32_*` | CF20 |
| I33 | a file where the target has a directory | a user's, settled | `test_inv_i33_*` | R20 (the review's mutant kills it); golden-FALSE |
| I34 | gitlink (submodule) paths | OUTSIDE the compare (stated limit) | `test_real_new_submodule_path_*` | S36 |
| I35 | tree and hidden-tag parsers read bytes | exact | `test_inv_i35_*` | S18, S19, S20 |
| I36 | render-inputs regexp covers the documented keys only | exact | `test_inv_i36_*` | S23 |
| I37 | hidden path (any tag) removed by a failed ff: present before, absent after | blamed (N1) | `test_inv_i37_*`, `test_rv3_*`, matrix cells `removed_*` | S17, S54, S58, S59, RV4A, RV4F, RV4R, RV4S, AG04, AG12 |
| I38 | hidden path the write never touched: present, content equal to the index entry, or not in the target | settled, never blamed (N4) | `test_inv_i38_*`, matrix cells `untouched_*` | S37, S38 |
| I39 | next-run marker clear with hidden paths (assume-unchanged / skip-worktree) the earlier write left | marker kept, `write-marker-kept:hidden-paths-of-<op>`; a hidden read that does not answer keeps it; a stage-pin earlier write is never kept for this | `test_inv_i39_*`, `Con537Round5Matrix` (every cell, next run) | S51, S52, S54-S56, S62, AG01, AG02, AG03, RV4Z |
| I40 | render inputs by value, see I21 | exact | `test_inv_i40_*` | S45-S50 |
| I41 | decoded names: index compared as raw bytes; two names that decode alike collide; stage-pin `path_in_parent` with U+FFFD | undecided = not settled | `test_inv_i41_*`, `test_matrix_s40_*` | S39, S40, S41-S44 |
| I42 | `ignored_clobbers`: names that decode alike only ever add a hit | safe direction (a hit blames) | `test_inv_i42_*` | none (safe direction) |
| I43 | hidden path whose MODE or TYPE the write changed (same blob, other mode; file to symlink; a directory, special file or unreadable path in its place, also when the target has no blob there) | blamed (R4-C, R5-A, R5-E); a path already in the target's class before the write, or never reached, settled | matrix cells `mode_only_*`, `typechange_*`, `mode_preset_to_target_class_sw`, `mode_only_replaced_by_dir_sw`, `v2_file_to_empty_dir_*`, `v2_symlink_to_empty_dir_sw`, `v2_nonascii_subdir_*`, `v2_nonutf8_name_*`, `v2_unreadable_hidden_removed_sw`, golden-FALSE `v2_removed_hidden_*_untouched_*` | S37, AG05, AG06, AG07, AG08, AG17, AH05, AH06, AH08 |
| I44 | ignored file the target adds (not in the index, not shown by `git status`) | compared like a visible path: the target's content or a prefix is blamed (R4-B); a user's content settled | matrix cells `ignored_add*`, `test_matrix_engine_two_runs_ignored_*` | AG09 |
| I45 | marker whose target cannot be read, with a hidden path | present: kept; gone but present before (or unknown): kept; gone and absent before: left; no hidden path: decides nothing, False (stated limit) (R4-E) | `test_matrix_unreadable_marker_target_*` | S62, S17, AG13, AG14 |
| I51 | marker whose target field is a well-formed id but whose OBJECT is not in the repository (R5-G; I45 covers an unreadable FIELD only) | read as `target` None: no hidden path decides nothing (False, the marker clears in `--apply`, `--check` reports it present, never blind); a hidden path present, or gone but present before / unknown, keeps the marker with the extra note `write-marker-kept:target-object-absent:<id>`; an object probe (`rev-parse --verify -q <id>^{commit}`) that does not answer is not settled. Way to clear: fetch the object, or check the hidden paths by hand and remove the marker file | `test_r5g_*` (Con537RealGitRound4), robustness group `marker_absent_target` | AH11, AH12 |
| I52 | path class of a regular file reads the OWNER execute bit (git 100755), not the group bit; an unreadable present hidden path is recorded as present (`u`) in `pre_hidden` (R5-K, R5-J) | owner bit decides `x` (a `umask 077` checkout writes 100755 as 0700); `u` recorded | `Con537V2PathClass` | AH09, AH10 |
| I46 | the state before the write is recorded in the marker (`pre_hidden`: name, class) and read back; over 200000 bytes or unreadable: unknown, for BOTH decisions | one predicate, one set of facts | `test_matrix_pre_hidden_marker_round_trip`, `test_matrix_marker_carries_*`, `test_matrix_a_pre_hidden_list_over_the_marker_cap_*` | AG03, AG04, AG10, AG11, AG12, AG15 |
| I47 | the two decisions (right after the write, and the next run on its marker) over state x operation (`fast-forward`, `follow-pin`, `advance-pin`) | the next run keeps the marker exactly when the immediate decision said not settled (clean status) | `test_matrix_every_cell_immediate_and_next_run_agree` (29+ cells x 3 operations, a real failed merge or checkout each) | RV4A-RV4F, RV4R, RV4S, RV4X, RV4Z, AG01-AG17 |
| I48 | the total state table of a hidden path (`hidden_path_verdict`, every combination of path class x index entry x target entry x class before the write) | leave / blame / compare as required by the stated invariants of `Con537V2Verdict.allowed` (an oracle that does not read the table: a model of what a failed write can leave, P-EQ, P-ABS, P-FC, P-COMP, P-NC, P-SAME, P-LIVE, P-SAFE), checked over the whole space (7 x 6 x 6 x 8 = 2016 states, each decided by exactly one verdict), and 78 mutants derived mechanically from the table's syntax tree, each killed or proven equivalent over the whole space | `Con537V2Verdict` (4 tests); `AH04`-`AH08`, S37, S38, S54, AG05, AG06, AG07, AG16 |
| I50 | exit status 0 of the write (`git checkout --detach` can exit 0 after `unable to create file`; R5-B) | not trusted: the tracked tree is read back (`status -z`, tracked paths); any record, or a read that does not answer, is NOT settled; a stage-pin is not read | `Con537V2Settle` | AH01, AH02, AH03 |
| I49 | `git config -z`: a config value holding a newline is one value, not another setting (R4-I) | exact | `test_matrix_render_inputs_value_with_a_newline_*` | AG18 |

## Class enumeration by property (section 276(C))

Hidden-path class (round 5: ONE predicate for both decisions). A hidden path is one `git status` cannot show: assume-unchanged (lowercase tag) or skip-worktree (`S`), and an ignored file the target adds. The decision after a failed write and the next run's decision about the marker of an earlier write are the same function, `work_tree_left_target_content`, called with the same target and the same record of the paths present before the write (`pre_hidden`, in the marker); the per-path rule is `hidden_path_verdict(w, i, t, was)`, total over: `w` the path class now (absent, regular file, executable file, symlink, directory, other, unreadable), `i` its index entry, `t` the target's entry (None: the target removes it, or it is a gitlink), `was` its class right before the write (None: unknown).

| Row | State | Verdict |
| --- | --- | --- |
| 1 | `t` equals `i` (same mode and blob) | leave (the target leaves it alone) |
| 2 | `w` absent | blame if it was present before the write or `was` is unknown; leave if it was absent before (a sparse checkout) |
| 3 | `w` a directory, a special file, or a path that cannot be looked at (`d`, `o`, `u`), any `t` | blame (fail closed; CON-537 v2: this includes a hidden file or link the write replaced by a directory after a failed fast-forward, R5-A, and an unreadable path whatever the target does, R5-E) |
| 4 | `t` None (the target removes the path, or puts a directory or gitlink there), `w` a file, link or executable file | leave (the user's: a write does not leave a file where the target has no blob) |
| 5 | same blob, other mode, `w` is the target's class, not the index's, and was not so before the write; or a mode that cannot be compared | blame (mode or type changed by the write; unclassifiable: fail closed) |
| 6 | same blob, other mode, any other file class | leave |
| 7 | the blob differs | compare content: the target's content as git writes it, or a prefix of it: blame; neither: the user's, leave; unreadable, too large, filtered: blame |

Marker target unreadable: a present hidden path keeps the marker; a gone one does when it was present before or the record is unknown; no hidden path: nothing is decided (False, stated). Verified by the matrix of `Con537Round5Matrix` (state x operation x immediate / next run, each cell a real failed write in a throwaway repository) and the verdict-oracle tests of `Con537V2Verdict`. Stated cost: a marker without a record (older marker, or over 200000 bytes) treats a gone hidden path as the write's, so a sparse checkout keeps such a marker until the operator removes it.

Decoded-names class, every equality, membership or dictionary key on decoded git output: `parse_ls_tree` (collision = None), `index_gitlinks` (collision = None), `write_settled` index compare (raw bytes, lossy on either side = not settled), stage-pin `path_in_parent` (U+FFFD = not settled), hidden-path listing (lossy = not settled), `ignored_clobbers` (collision only adds a hit). Each has a row above (I35, I41, I42).

The round-2 mutants `CF01`..`CF22` and `RM1`..`RM7` are re-anchored and re-run in this round.

Exit-0 read-back (fix rounds 2 and 4), `exit_zero_write_unfinished(r, repo, target, recs, pre_index)`. Rows; each names its test (class `Con537V2FixRound2` or `Con537V2FixRound4`) and mutant (`tests/sync/test_mutations.py`).
E1 record of a path not in the target: not the write's (AI06). E2 ` D` of a path of the target: the write's (AI04).
E3 file equals the target's raw blob (CRLF phantom): complete (AI05). E4 file is a byte prefix of the rendered content
(cut short, empty): the write's (AI03). E5 other content, staged edit, staged new file: the user's (AI02). E6 gone again,
directory or special file at the path: not a partial file write, leave; a compare that is `undecidable` (rendered content
cannot be read) is not settled (test `test_e6_*`, mutant AJ05). E7 unreadable, too large, configured filter, unaccounted
attribute file (a `.gitattributes` the user created: untracked, in neither the index nor the target; test `test_e7_*`,
mutant AJ06), compare budget spent, tree or pre-write index not readable: not settled (fail closed; E7 tree/index: AJ07).
E8 (round 4, RG3-1) OLD state left in place: a path of the target whose work-tree blob AND mode class equal its PRE-write
index entry while the target's entry (blob or mode class) differs: the write's (`git checkout --detach` exits 0 after
`unable to unlink old`; content, mode, type; tests `test_golden_true_old_*`, mutants AJ01-AJ03). The CRLF file (pre-write
entry equals the target's) and a user's other content stay unblamed. E9 (round 4, PRE-2) a path of the pre-write index
that is not in the target tree and is still there with its pre-write blob and class (git could not unlink what the target
removes; untracked after exit 0, so `recs` may be empty): the write's (tests `test_golden_true_removed_*`, mutant AJ04);
absent, a directory or other content there: leave. Stated cost of E8/E9: a user who puts a path back to exactly its
pre-write state in the window is blamed (marker kept, nothing lost).

## Stated limits (not proven, not claimed)

- Attribute files outside the work tree (`$GIT_DIR/info/attributes`, the XDG and system files) are not read.
- Gitlink paths are outside the compare (I34).
- An empty value of `core.ignorecase` cannot be told from a valueless one; both are treated as folding.
- A repository with a configured filter, autocrlf, eol or attributesfile gets conservative (blamed) content
  compares, so a user edit there is blamed (marker kept, nothing lost). The compare never runs a filter program.
- A swap of a path to another regular file between the check and the read stays a content race.
- Linux, one host, local fixtures. A case-folding file system was not exercised, only the setting.

## Disposition of the "UNFILED - owed" items (F8 / round-1 M6, §11.4.302(B))

The engine cannot file items itself (the reporting engine is the conductor's). Recorded exactly: F6 (process-doc),
F7 (wording) and F8 (check that a commit touching a gate's mutation-test anchor files runs that test) are NOT
closed by this change; F7's wording is fixed here (manual and script doc). F6 and F8 stay owed: F6 is a note in the
delivery record, F8 needs a commit-time check that is a separate item. They are listed in the findings document
under their own heading so the conductor can file them; nothing was dropped.

## Owed items of the exit-0 class matrix (CON-537 structural replacement; PLACEHOLDERS, no item id yet)

Recorded so nothing is implicit; none of these is claimed done anywhere in the docs:

- **Batch aging** (design rev 3 T5a): NOT implemented. Every matrix cell runs with its own aging wait; the T-fast tier is
  fast enough per cell (about 1.7-2.5 s) but is not batched. Owed: a batch-aging mode for the T-full tier. (placeholder, no id)
- **Committed reach file** `exit0_reach_expected.txt` and the metamorphic partner check (design T5c): NOT implemented. The
  reach list is computed from the hand-declared required set in `tests/sync/exit0_reach.py` (30 tuples) and checked with
  `--reach-check` over run output; a committed expected-reach file is owed. (placeholder, no id)
- **T7** (legacy `SCEN` / `CONTROLS` mapping), **T6** (T-full tier, determinism of the full run, resource stats), **T9b**
  (cell-level mutants) and the rest of **T10** (manual line replacement) are owed. (placeholder, no id)
- Review r1 follow-ups still OWED (placeholders, no id): F-4 (the n-a predicate `old-left-needs-present-chain` is too broad for leaf-only-deleted; some of those cells are producible exit-0 missing-file cells), F-5 (ER list lacks ER-3, ER-6, ER-8; `rm-l`/`rm-x` aged old-back, foreign-oldbytes for link ops), and wiring the matrix runner into a suite. The S5 gitlink cells now RUN (builder put() removes an empty gitlink directory; ER-4 no longer matches gl-*; ER-6b, ER-6c, ER-12 added; `gl-update old-left` is n-a `no-old-leaf`, measured: git writes nothing inside a submodule directory).
- Needle (c) (design 2.9.6) now produces FALSE-DONE: with MISSING_DEVIATIONS disabled, `rm-f|userdel-d1|none|none|checkout|aged|foreign-edit` (T-full tier) reads R2p `other` = done. MD-RM and MD-GL are LOAD-BEARING: they are the only rows that refuse that cell and `gl-update x userdel-d1/d2 x foreign-edit` (MD-GL). The earlier text of this section (and a runner comment) said they were "only refinements of results R2p/R3a already refuse"; that was wrong (independent review r1, finding F-3) and is withdrawn. Do not delete the deviations. The needle runs on `--tier all` because its cell is outside T-fast.
- ER-10 / ER-11 (racy symlink / f-to-dir / racy sparse foreign-edit read unsettled) are conservative limits of the unchanged R6 racy rule. RESOLVED as pre-existing (independent review r1, section 2): the same cells read unsettled on the pre-structural engine 8f0b19c1; `mod present racy ok` is done on both. No regression.
