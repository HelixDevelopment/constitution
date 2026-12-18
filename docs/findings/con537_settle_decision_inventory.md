# CON-537 settle-decision inventory: every member of the "is this path provably not the write's" decision space

**Revision:** 1
**Last modified:** 2026-12-18T14:00:00Z

Part of the CON-537 forward fix ([findings](con537_sync_engine_forward_fix_2026-12-18.md)). This table is the class
inventory of review round 3: after a failed `git merge --ff-only` (HEAD and index unchanged) the engine decides, per
path, whether the work-tree content is provably NOT the write's ("settled"). The function is
`work_tree_left_target_content` in `scripts/sync/sync_all_upstreams.py`. Rule: every member below has an expected
decision, a test that proves it by behaviour and a mutant that breaks it; everything undecidable fails closed
(NOT settled, the marker is kept, nothing is lost).

Reading the columns: "blamed" = not settled (write marker kept, `write-left-changes`); "settled" = the content is
provably not the write's. Tests are in `tests/sync/test_unit.py` (`Con537ForwardFix` = scripted git answers,
`Con537RealGit` = a real repository). Mutants are in `tests/sync/test_mutations.py`; `RV*` are the round-2 reviewer
mutants, `S15..S36` and `CF*` are ours. A mutant "dies" when the named suite fails with it applied.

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
| I37 | hidden path (any tag) removed by a failed ff: present before, absent after | blamed (N1) | `test_inv_i37_*`, `test_rv3_*` | S17, S58, S59 |
| I38 | hidden path the write never touched: present, content equal to the index entry, or not in the target | settled, never blamed (N4) | `test_inv_i38_*` | S37, S38 |
| I39 | next-run marker clear with hidden paths (assume-unchanged / skip-worktree) the earlier write left | marker kept, `write-marker-kept:hidden-paths-of-<op>`; a hidden read that does not answer keeps it; a stage-pin earlier write is never kept for this | `test_inv_i39_*` | S51-S56, S62 |
| I40 | render inputs by value, see I21 | exact | `test_inv_i40_*` | S45-S50 |
| I41 | decoded names: index compared as raw bytes; two names that decode alike collide; stage-pin `path_in_parent` with U+FFFD | undecided = not settled | `test_inv_i41_*` | S39-S44 |
| I42 | `ignored_clobbers`: names that decode alike only ever add a hit | safe direction (a hit blames) | `test_inv_i42_*` | none (safe direction) |

## Class enumeration by property (section 276(C))

Hidden-path class, every cell: index tag {h, s, f, z, S (git shows `h` for both assume-unchanged and skip-worktree on this git, so a scripted run covers every tag)} x target action {leaves alone, changes, removes} x work tree before {present equal, present modified, absent} x after {same, removed, rewritten} x next-run marker decision. Decision rule: equal-to-index and not changed by the target: settled (I38); present-before and absent-after: blamed (I37); absent-before: the user's (sparse cone), settled; target changes it and it is absent or equals the target blob: blamed; modified by the user to something else: settled. The next run reads the hidden paths again (`earlier_write_left_hidden`, I39) with the same rule against the marker's recorded target; an unanswered read keeps the marker. Stated cost: a sparse checkout whose target removes an absent skip-worktree path keeps the marker until the operator removes it.

Decoded-names class, every equality, membership or dictionary key on decoded git output: `parse_ls_tree` (collision = None), `index_gitlinks` (collision = None), `write_settled` index compare (raw bytes, lossy on either side = not settled), stage-pin `path_in_parent` (U+FFFD = not settled), hidden-path listing (lossy = not settled), `ignored_clobbers` (collision only adds a hit). Each has a row above (I35, I41, I42).

The round-2 mutants `CF01`..`CF22` and `RM1`..`RM7` are re-anchored and re-run in this round.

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
