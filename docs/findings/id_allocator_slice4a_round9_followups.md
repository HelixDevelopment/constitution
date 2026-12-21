# id_allocator slice 4a, round 9 (operator-granted fix round past the third cap): R8 findings and what this round did

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-21 |
| Last modified | 2026-12-21 |
| Status | active |
| Roadmap item | CON-PENDING-ID-ALLOCATOR |

Findings of the round-8 review (`R8-1` to `R8-3`, `R8-N1`, `R8-N2`) and what this round did with them. Placeholders below are working names; no tracker
id is minted by hand (§11.4.202), and none is claimed filed. Evidence class: gate logic (the scan in `git_state_tips_table` has no production caller;
`git_state_tips` is the production scan and is changed too).

| Finding | State |
| --- | --- |
| R8-3 (a content moved between two DIFFERENT readers inside one pass is not seen: the pass-level check compared plan names and vanishes only) | FIXED in source, shadow scan AND production scan. Shadow: `plan_of` returns the settled walk's listing (path, kind, size, mtime_ns, inode, ctime_ns, device of every entry the table walk read) and the end-of-pass check also compares it with the listing taken at the pass start (`_listing_diff`): a file replaced or changed during the pass is another pass. Production (`git_state_tips`): same idea with `_pass_listing` (the whole git directory but `objects/`, `modules/`, `worktrees/`, `lfs/`, pack-class files and the tool's cache), taken before and after one pass; unequal or unlistable (an entry vanished while it was listed) means another pass, the names of every pass are kept, four such passes are BLIND. The production probe is NEW (the reviewer's was UNCONFIRMED): RED on the unfixed source (X missed), GREEN after. |
| R8-1 (`break` after a lost file in `_read_text_files` called EQUIVALENT; the reviewer's probe disproved it) | The reviewer's scenario depended on the R8-3 gap. With the pass-level check the RESULT of the two variants is equal (a move after a read forces another pass, whose full read finds the name); the claim "equivalent by the pass re-plan" in the runner comment is removed. The mutant is killed by pinning the READ itself (`test_the_reader_goes_on_after_a_planned_file_vanished`: the file after a lost one is opened in the same call), and the reviewer's scenario is kept as a result test (`test_a_move_after_a_vanish_in_an_earlier_pass_is_found`). Runner mutant `text-reader-stops-at-first-vanish`. This pins an implementation detail on purpose (defence in depth: the union of earlier passes). |
| R8-2 (`rec.add` of `_read_text_files` unpinned; mutant TEXT-REC-ADD-DROPPED survived) | FIXED (tests only): `test_the_text_reader_lists_its_files_so_its_own_walk_sees_a_ping_pong` (preconditions asserted: the three swap steps happened, X in mytool/a at the end; the reader walks a third time). Runner mutant `text-reader-rows-not-listed`. |
| R8-N1 (`Churn.test_next_while_real_git_writers_run` BLIND under parallel host load) | Made load-tolerant: each of the 12 `next` runs is asked again, up to 3 times, only while the answer is the BLIND "keeps changing"; three BLIND answers in a row or any other failure still fail the test. The pass-level listing makes the real-writer case somewhat more likely to need a repeat (refs and logs are in it); the direction stays safe (BLIND, never a free id). |
| R8-N2 (`export IDALLOC_MUTATION_RUNNER=$$` silences the census warning) | Accepted, documented: deliberate evasion only; the test still reports `skipped`. |

New runner mutants (round 9): `text-reader-stops-at-first-vanish`, `text-reader-rows-not-listed`, `pass-listing-not-compared`, `pass-listing-compares-names-only`,
`pass-listing-never-saved-by-the-walk`, `production-pass-listing-not-compared`, `production-unlistable-counts-as-equal`,
`production-after-listing-is-the-before`, `production-names-of-earlier-pass-dropped`, `production-single-pass`. Two older mutants were adapted to the
refactor (`walk-not-repeated`, `lost-counts-only-if-in-replan-names`).

## Limits recorded by this round (honest boundary)

| Id | Limit |
| --- | --- |
| `CON-PENDING-ALLOC-R9-L1` - UNFILED, owed (CORRECTED in round 10: the text of round 9 said the move was not seen only between a table-walk file and a reflog or ref file; the review r9 measured a wider scope) | In round 9 the pass-level listing of the SHADOW scan was the table walk's own: a move between two readers whose files are BOTH outside that listing (a reftable `ORIG_HEAD` probe, 4 of 4 missed) was not seen. Round 10 gives the shadow a second listing of the production kind (`_pass_listing`, taken before the first reader and compared at the end of the pass). What stays: the shadow and production listings leave out `objects/`, `refs/`, `index` and `packed-refs` on purpose (see R9-L2 and the round-10 document). |
| `CON-PENDING-ALLOC-R9-L2` - UNFILED, owed | Equal listings do not prove nothing changed (mtime granularity; a rename and rename back keeps the inode, though it updates the ctime): the same honest limit as `_stable_walk`. The production pass listing excludes `objects/` by design (names there are not read as text). |
| `CON-PENDING-ALLOC-R9-L3` - UNFILED, owed | Every pass is two extra directory listings of the git directory (production) and one extra plan walk (already existing in the shadow scan). Cost not measured; a very large `logs/` or `refs/` tree makes the production pass slower. |
