# CON-537 sync-engine forward fix: review findings, what changed, what is owed

**Revision:** 11
**Last modified:** 2026-12-21T16:00:00Z

Source: independent review `sync_up` of 2026-12-18 (NO-GO on the first CON-537 engine change). Operator decision
2026-12-18: review the engine first, then the oracle rows ("Way A").

## CON-537 status

The tracker item CON-537 is still `Queued` (`docs/Issues.md`). This change does not edit the tracker database and
does not move the status; closing it needs the verification job and the review GO.

## Fixed here (F1-F5, F8, test gaps)

- F1 a FIFO at a tracked path hung the engine: the hash now runs through `fs_blob_sha` inside the path-access
  layer (`O_NONBLOCK`, `fstat`, `S_ISREG`); a FIFO, socket, device or directory is never opened.
- F2 `git status --porcelain=v1 -z --untracked-files=no` (new `CHANGED_ARGS`); anything that cannot be compared
  counts as NOT settled.
- F3 a symlink with a non-UTF-8 target no longer raises (`surrogateescape`).
- F4 the surviving mutants are now killed (`CF01`-`CF11` in `tests/sync/test_mutations.py`).
- F5 the gate `CM-SYNC-UPSTREAMS-FF-ONLY` is green again on the new engine, with oracle rows for the two new call
  sites and an inline rule R5 (every filesystem access inside the path-access layer).
- F8 the reformat `d98a1794` had broken 26 exact-text anchors of the gate's mutation test; 27 anchors were re-cut
  here (one more became ambiguous with this change). Per §11.4.302 this is recorded as its own owed item below.

## UNFILED-owed (to be filed through the reporting engine, not by hand in the database)

1. F6 (process-doc): a live mutant sat on `main` for about 8 minutes, and the revert plus the engine edit sit under
   an unrelated commit subject. Owed: a note in the delivery record; no code change.
2. F7 (nit): `hashlib.new` was on the gate's allow-list wider than needed, and a rename branch was dead. The
   allow-list now names `hashlib.sha1` and `hashlib.sha256` only; the rename-source handling is now live and tested.
3. F8 as its own item (§11.4.302): reformatting a file that a gate's mutation test anchors on without re-running
   that test. Owed: a check that a commit touching a gate's mutation-test anchor files runs that test.

## Round 2 (review `sync537_r1`, findings N1-N4 and minors)

Rule now: after a failed `merge --ff-only` (HEAD and index unchanged) a path is "settled" ONLY when its content
provably equals neither the target as git materialises it nor a prefix of it; everything undecidable is NOT settled.

- N1 an untracked or ignored path that holds exactly the target blob, and a path the write deleted, are now blamed
  (candidates = status records plus every target blob path absent from the index; a `D` status is blamed).
- N2 a partial write (a prefix of the blob, a multi-byte cut included) is blamed; filter paths are compared through
  git itself: `git cat-file --filters --path=<p> <blob>` (a new closed allow-list shape, oracle row `blob_relation`)
  gives the bytes git writes under eol, smudge and ident. Per run at most 64 materialisations; beyond that, not settled.
- N3 `fs_blob_sha`: FIFO-swap and symlink-swap tests (child process, timeout); mutants RM1, RM2, RM7, CF22 die by behaviour.
- N4 gate rule R5: the builtin `open` is flagged anywhere in the engine; `fs_*` names count only as module-level defs.
  Gate mutation cases cover nested defs, method names and builtin open (RM4, RM5).
- Minors: `usedforsecurity=False` docstring claim made true; the manual lists `fs_blob_sha`; the Y=R rename source
  field is skipped (RM3); `fs_blob_sha` has a size cap (`FS_BLOB_CAP`, over it: not comparable, not settled).
- Corrected counts: of the round-1 reviewer probes, 16 (not 19) were RED on the old engine. The gate's 12 FAIL on
  main's engine and the 6 are main's own gate on main.
- CF07 was recorded EQUIVALENT in round 2; that was wrong (round 3, F6): the status test and `blob_relation` are not interchangeable (a hash status that fails while a later read works). It is restored and killed by `test_rt_j_*`.

Class inventory (every way git can leave a path neither old nor target), each with a real-git test in
`tests/sync/test_unit.py` class `Con537RealGit`: modified, added-untracked, added-over-user-file, deleted,
file-to-dir, dir-to-file, partial write (RLIMIT_FSIZE), eol=crlf, user edit under eol, ident, smudge filter,
mode-only, symlink-to-file, file-to-symlink, ignored-added, `core.ignorecase`, held `index.lock`, read-only dir
(skipped as root), sparse checkout, new submodule path, FIFO swapped in, golden-FALSE user edit. Long names and
case-folding file systems are covered by unit tests only.

## UNFILED - owed (the conductor files the ids through the reporting engine)

- F6, F7, F8 as listed above.
- P1: `scripts/setup.sh` fails the pipe-lint (`HITS 8`), pre-existing on main, outside this change.

## Stated limits

- Evidence is host-only and fixture-driven (local repositories under a temp directory).
- A user who edits a path to exactly the target content, or to a prefix of it, inside the failure window is blamed
  (marker kept, nothing lost); an edit to anything else stays settled.
- Gitlink (submodule) paths are outside the compare. The ENOSPC failure was not produced; EFBIG was used.
- `fs_blob_sha` opens with `O_NOFOLLOW|O_NONBLOCK` and re-checks with `fstat`, so a swap of the KIND (to a FIFO, a
  link) is closed; a swap to another regular file between the check and the read is a content race and stays open.

## Round 3 (structural; review `sync537_r2`, F1-F8)

Full table: [settle-decision inventory](con537_settle_decision_inventory.md). What changed: names and content are
bytes end to end (`RawText` keeps git's exact bytes; a plain-text listing with U+FFFD is undecidable); target-added
paths are found at any depth; a changed or absent non-target path no longer ends the scan; `core.ignorecase` is
read from git and only unset/false/no/off/0 mean not folding; a changed or untracked `.gitattributes` in the window,
and any configured filter, autocrlf, eol or attributesfile, make the content compare undecidable (the compare never
runs a filter program); assume-unchanged and skip-worktree paths are candidates (`ls-files -v -z`). F7 wording fixed
in the manual and script doc (`ls-tree` runs on every failed write whose status read is clean; the 64 budget counts
`cat-file` calls). F8 / round-1 M6 disposition: the three owed items stay owed and unfiled by this change (the
reporting engine is the conductor's); see the inventory.

## Round 4 (review `sync537_r3`, N1-N7)

N1: a hidden (assume-unchanged / skip-worktree) path present before a failed ff and absent after is blamed, and the next run keeps the marker while such a path is left (new `hidden_present_before`, `earlier_write_left_hidden`). N2: the index is compared as raw bytes (lossy on either side is not settled). N3: render inputs are judged by value (smudge/process, attributesfile, autocrlf not false/no/off/0/input, eol not lf); the real-git tests are isolated from global config (`GIT_CONFIG_GLOBAL`, `GIT_CONFIG_NOSYSTEM`). N4: an untouched hidden path is never blamed. N5: mutants S37-S63 cover R02/R03 and the new decisions (naming, corrected in round 5: S57 was described in this text but never added to the table; S40 was listed EQUIVALENT with a proof that was wrong at function level, it is now a mutant killed by `test_matrix_s40_*`; S63, the hidden-presence-read refusal, was in the table but not in this text). N6: doc claims fixed (the config-read count, the mutant-id claims, the I23/I33 mutant columns). The hidden-path and decoded-names classes are enumerated by property in the inventory. The only call-site change is `ls-tree` moving to `read_target_tree` (gate row renamed).

## Round 5 (review `sync537_r4`, R4-A .. R4-K; structural round, last of the budget)

Root cause of the recurrence (class N1 again): the decision right after a failed write (`write_settled`) and the next run's
decision about the marker of that write (`earlier_write_left_hidden`) were two functions with two predicates, so the
next run was weaker (prefix, rendered content, ignored files, mode and type, an unreadable marker target). Fix, by
construction: ONE predicate, `work_tree_left_target_content`, used by both; the per-path rule is the total table
`hidden_path_verdict(w, i, t, was)`; the marker records `pre_hidden` ({name: class before the write}, hex names, over
200000 bytes = unknown), and `write_git` decides on the decoded form of what the marker records, so both decisions read the same facts.
R4-A (prefix, rendered content the next run cleared): closed by construction, matrix cells `partial_*`, `rendered_crlf_au`, `full_target_*`.
R4-B (ignored file the target adds): a path of the target the index lacks is a candidate in the one predicate; cells `ignored_add*`, the engine run `test_matrix_engine_two_runs_ignored_*`.
R4-C (mode / type change reported settled): rows 4 and 5 of the table; it is "failed" (`write-left-changes`) with the marker kept, and run 2 reports `write-marker-kept:hidden-paths-of-<op>` and is not stuck in a loop (it keeps the same marker, reason `write-interrupted-earlier:<op>`); cells `mode_only_*`, `typechange_*`, `mode_preset_to_target_class_sw`, `mode_only_replaced_by_dir_sw`.
R4-E (unreadable marker target ignored a present hidden path): a present hidden path keeps the marker; stated limit: with no hidden path nothing is decided (False).
R4-F (documentation): the S57/S40/S63 naming, row I41 (S40 now killed, no longer wrongly listed), the "same rule" claim (now true by construction and stated as that), the "nothing is lost" claim (now: what the engine can tell is never lost; what it cannot tell is kept), the next-run read cost (every earlier-write marker whose status is clean, also cleared ones: one `ls-files -s`, then status, ls-tree, ls-files -v, config and cat-file as needed) and the sparse-checkout cost (only for a marker without a record).
R4-G (test count): the 39 tests that ran twice (a subclass of a test class) no longer do; `RealGitMixin` holds the helpers.
R4-I: `git config -z --get-regexp`, parsed as NUL-separated `key NL value` records (a value with a newline is one value); gate oracle row and gate mutation anchors updated.
R4-K (reviewer mutants): RV4A, RV4B, RV4D, RV4E, RV4F, RV4R, RV4S, RV4X, RV4Z, RV4H, RV4I, RV4K, RV4AA-RV4AD are adopted (re-expressed on the one-predicate code; RV4C, the next-run copies of the loops, no longer exists as separate code: one predicate) and killed by the matrix, the table test and the two-run engine tests.
R4-H (trailer placement): commits `dcd7e640` and `24dc400a` carry `Roadmap-Item:` in the body, not in the trailer block. History is not rewritten (§11.4.113); the round-5 commits carry it in the trailer block.
R4-J (not changed here): the pre-existing `graftFileDeprecated` hint in git's stderr on this host (the engine sets `GIT_GRAFT_FILE=/dev/null`): fix is `-c advice.graftFileDeprecated=false`; to be filed.

Mutation harness (found in round 5, pre-existing at `0a9b8952`): 153 of the 495 mutants of `tests/sync/test_mutations.py` had an anchor that no longer occurs exactly once in the engine (CORRECTED in round 6: 151 were already stale on `main` `289c137b` before CON-537 and are the owed list; `RV13G` was made stale by CON-537 round 1 and `RV6B` by round 4; the sentence "the engine was reformatted" holds for the 151 only); the harness reports those as errors. They are NOT re-anchored here (listed in the report as an item to file); the 17 that this round broke itself are re-anchored or replaced.

## UNFILED - owed (round 5; texts for the conductor, no ids minted)

- F6: process-doc note in the delivery record (unchanged).
- F8: commit-time check that a commit touching a gate's mutation-test anchor files runs that mutation test (unchanged).
- M6 and P1: `scripts/setup.sh` pipe-lint, pre-existing (unchanged).
- R4-J: `graftFileDeprecated` advice line in the engine's git stderr: pass `-c advice.graftFileDeprecated=false`.
- 153 stale mutant anchors in `tests/sync/test_mutations.py` (pre-existing): re-anchor, or make the harness refuse to run with an anchor that does not occur once as a gate.
- git-lfs filter narrowing: a globally installed smudge filter blames a user's edit (stated conservative cost); narrowing needs the attribute files, which are not all read.

## UNFILED - owed (round 4)

F6 (process-doc note), F8 (commit-time check that a commit touching a gate's mutation-test anchors runs that test),
M6 and P1 (`scripts/setup.sh` pipe-lint, pre-existing). The reporting engine and the project's item database are the
conductor's, so they are recorded here, not filed (N7 disposition: not filed, named, nothing dropped).

## UNFILED - owed (round 3, unchanged)

F6 (process-doc note), F8 (commit-time check that a commit touching a gate's mutation-test anchors runs that test),
P1 (`scripts/setup.sh` pipe-lint, pre-existing).

### Round 5 mutation result

55 mutants (all `RV4*`, `AG01`-`AG18`, and the re-anchored `S15`, `S17`, `S37`-`S44`, `S51`, `S52`, `S54`-`S56`,
`S58`-`S63`) were run against the unit classes `Con537Round5Matrix`, `Con537RealGit`, `Con537RealGitRound4`,
`Con537ForwardFix`. 53 killed on the first pass; `RV4H` survived (no cell had a valid non-Latin-1 name), a cell
`plain_unicode_name_target_content` was added and the mutant is then killed; `RV4E` survived and is equivalent
(recorded in `EQUIVALENT`: every status other than ok or absent is answered undecidable by the next call). `S40`
is killed at function level. The 153 mutants with stale anchors that existed before this round are not part of
this count (see the owed list above).

## Round 6 (structural replacement `task/con537-sync-engine-v2`, review `con537_s5` R5-A .. R5-F; fresh 5-round budget)

Class diagnosis (before any fix). Two members of one class: (1) the engine's NEXT-RUN decision was weaker than its IMMEDIATE
decision (round 4), and, after round 5 made them one predicate, the ONE predicate's state table still had a row that did not
read a fact it was given (R5-A: row 3 ignored `was`); (2) the verdict rows were pinned by a hand-copied table (R5-C: the test
copied the if/elif chain line by line, so producer = oracle and the hole was confirmed instead of found). The same producer =
oracle shape recurred one level up in the mutation harness (R5-D: anchors written against text that moved) and in the settle
seam (R5-B: the exit status of git taken as the state of the repository). Closure per item:

- R5-A, R5-E (closed): `hidden_path_verdict` is re-stated as invariants I1-I4 and re-derived. A present directory, special file
  or unreadable path (`d`, `o`, `u`) is blamed whatever the target does (fail closed; the path type changed, or cannot be read);
  a file, link or executable file at a path the target has no blob for is left (a write does not leave a file there). Real-git
  cells `v2_*` (hidden file, hidden symlink, non-ASCII sub-directory name, non-UTF-8 name, both flags, three operations) were
  RED on `b4746fcc` and GREEN now; golden-FALSE cells (the write never reached the hidden path) stay settled. The failed write is
  reproduced as its END STATE (held `index.lock` plus the state git leaves: an empty directory), not with `strace`; the reviewer's
  `strace` measurement (`ev/probe5_file_to_dir.txt`) is the evidence that the state is real.
- R5-B (closed in CON-537, not filed as its own item): `write_settled` no longer takes exit 0 as the state. After exit 0 the tracked
  tree is read back (`status -z --untracked-files=no`); any record, or a read that does not answer, is NOT settled
  (`write-left-changes`, marker kept). `Con537V2Settle` reproduces the premise on real git (exit 0 and `unable to create file`),
  runs the engine's own `write_git` follow-pin on it (RED on `b4746fcc`: `done`), and keeps the golden-FALSE (a completed write is
  `done`, marker removed). LIMIT (stated): hidden paths (assume-unchanged, skip-worktree) are not shown by that read, so a hidden
  path that a checkout failed to create after exit 0 is not caught; owed below.
- R5-C (closed): the table copy test is removed. `Con537V2Verdict` holds an oracle that does not read the table: a model of what a
  failed write can leave at a path (`outcomes`) and eight stated properties (`allowed`), checked over the full space (was x i x t x w,
  2016 states, exactly one allowed verdict each, a test of its own), then the table's syntax tree is mutated mechanically (every
  returned verdict, comparison, boolean operator, `if` test, tuple element and class letter: 78 mutants); a mutant that changes the
  table and that the oracle accepts fails the test, equivalence is "identical output over the whole space" and is not claimed by
  hand (0 equivalent). The round-5 table, written out in the test, is refused by the oracle (the test is not vacuous).
- R5-D (closed for the two CON-537-made anchors, the rest frozen): `RV6B`, `RV13G` re-anchored (and `AG06`, which this change moved);
  `tests/sync/test_unit.py` `Con537V2Anchors` fails when any mutant anchor stops matching exactly once unless it is on the frozen
  owed list `tests/sync/owed_stale_mutant_anchors.txt` (151 names: exactly the 151 stale on `main` before CON-537); the list can
  only shrink (a test fails when a listed name is no longer stale). Eight new mutants `AH01`-`AH08` pin R5-A, R5-B and the table.

Further findings of the full round-5 report (R5-G .. R5-K), same round:

- R5-G (closed; a regression of round 5): a marker whose target is a well-formed id whose object is absent (40 zeros, or any id
  this repository does not hold) put a clean repository with no hidden path into `blind` (exit 6) on every run, with the note
  naming hidden paths that did not exist. The probe (`rev-parse --verify -q <id>^{commit}`) runs before the ls-tree read, because a failed read is itself recorded as an unanswered one (a first draft that probed only after the failure still reported `blind`; caught by `marker_foreign`). Cause: `marker_target` returns the id, so the "target unreadable" branch was not taken
  and `ls-tree` failed (rc 128). Rule (inventory I51): an absent target object is the same case as an unreadable field: nothing
  of the target is known, so no hidden path decides nothing, a hidden path keeps the marker, and the note now names the absent
  target (`write-marker-kept:target-object-absent:<id>`). An object probe that does not answer is not settled. RED: the unit
  test failed on the engine without the rule; real CLI runs in robustness group `marker_absent_target` (both modes, with and
  without a hidden path). Documented way to clear: fetch the object, or check the hidden paths by hand and remove the marker.
- R5-H (closed): `scripts/sync/inproc_driver.py` wrapped `begin_write` without `pre_hidden` (16 `marker_pre` plant cases raised
  `TypeError`); it now forwards any keyword. The other 18 failures were R5-G plus a stale fixture: the `marker_read.too_large`
  marker was 5000 bytes, which round 5 made readable (cap 4096 -> 1 MiB); the fixture is now over the cap. The WHOLE robustness suite passes
  (PASS 1432 / FAIL 0 on the final engine).
- R5-I (closed): the `faults` limit was 2400 s against a measured 2398 s; it is 3600 s, and a timeout is no longer a kill: the
  verdict is INCONCLUSIVE, counted as a harness error (`verdict_of`, tested in `Con537V2Harness`).
- R5-J (closed for MR18): `Con537V2PathClass` pins that an unreadable present hidden path is recorded as `u` in `pre_hidden`
  (mutant AH10). MR17 (legacy mode left) was claimed equivalent-by-reasoning; the round-2 review replayed it and the unit V2 subset KILLS it, so that claim is withdrawn (it is a kill, not an equivalent).
- R5-K (closed): `fs_path_class` reading the group execute bit (`0o010`) is killed by a `umask 077` real-git test (mode 0700 on
  disk, class `x`) and by files with only group/other execute (class `f`); mutant AH09.

Scope manifest and class inventory (frozen at the end of round 6; review protocol v2, round 0). Files in scope:
`scripts/sync/sync_all_upstreams.py` (`hidden_path_verdict`, `hidden_only_decision`, `work_tree_left_target_content`, `write_settled`,
`earlier_marker_verdict` note), `scripts/sync/inproc_driver.py`, `scripts/sync/robustness_checks.py` (fixtures and the group
`marker_absent_target`), `scripts/gates/cm_sync_upstreams_ff_only*.sh` (one oracle row), `tests/sync/test_unit.py`,
`tests/sync/test_mutations.py`, `tests/sync/owed_stale_mutant_anchors.txt`, and the four docs. Classes closed: (1) next-run decision weaker
than the immediate one (I43-I48, I51); (2) verdict rows pinned by a copy of the code (I48, oracle plus 78 mechanical mutants);
(3) an exit status read as state (I50); (4) a marker field read as "readable" while its object is absent (I51); (5) a mutation
anchor that no longer matches (frozen list, test); (6) a timeout counted as a kill (`verdict_of`). Threat boundary: a failed git
write on a checkout the run holds locked; no network, no secrets. No new construct beyond `hidden_only_decision` (the old
target-None body, moved unchanged) and one probe call.

## UNFILED - owed (round 6; follow-up briefs for the conductor, no ids minted; every item here is also on the lists above)

- F6 (process-doc): note in the delivery record that a live mutant sat on `main` for about 8 minutes and that the revert plus the engine
  edit sit under an unrelated commit subject. No code change.
- F8 (process): commit-time check that a commit touching a gate's mutation-test anchor files runs that mutation test.
- M6 and P1 (pre-existing): `scripts/setup.sh` pipe-lint.
- R4-J: `graftFileDeprecated` advice line in git's stderr on this host; the engine sets `GIT_GRAFT_FILE=/dev/null`; fix is `-c advice.graftFileDeprecated=false`.
- 151 stale mutant anchors in `tests/sync/test_mutations.py` (the frozen list `tests/sync/owed_stale_mutant_anchors.txt`): re-anchor, or make
  the harness refuse to start when an anchor does not match exactly once (today it reports a harness error per mutant and exits 1). Done
  here only for `RV6B`, `RV13G` and `AG06`.
- git-lfs filter narrowing: a globally installed smudge filter blames a user's edit (stated conservative cost); narrowing needs the
  attribute files, which are not all read.
- R5-B limit: after exit 0, a hidden (assume-unchanged or skip-worktree) path the write failed to create is not seen by the
  status read-back; a read-back of the target's blobs at hidden paths is the follow-up.
- R5-A limit: the `strace`-injected end-to-end run of the engine (three runs, both flags) is the reviewer's evidence; the repository's
  tests reproduce the end state, not the injection, so no test depends on `strace`.

## Fix round 2 (review round 2, protocol v2)

Review report: NO-GO on two regressions of the gate-verdict surface; both fixed by class, not by instance.

- RG-1 (closed): `commit_present` gained `final=False`; the settle decision (`work_tree_left_target_content`) and the
  next run's target-object note pass `final=True`. Class audit of every read in `write_settled` and
  `work_tree_left_target_content`: `read_head`, `ls-files -s`, `CHANGED_ARGS`, `read_target_tree`,
  `hidden_index_paths`, `ignorecase_folds`, `render_inputs_configured` and `blob_relation` were already `final=True`;
  `commit_present` was the only one that was not. Tests: stop and deadline arriving during a write that fails cleanly
  (index.lock), with and without a hidden path (`Con537V2FixRound2`); mutant AI01.
- RG-2 (closed): the exit-0 read-back no longer blames every tracked status record. `exit_zero_write_unfinished`
  blames only a path of the target that is gone (` D`) or holds a byte prefix of the content git writes, and anything
  that cannot be told (fail closed); the target's own blob, a user's edit or staged file, a path outside the target and
  a directory or special file at a path are not the write's. Case (b) (CRLF file modified by a new `text` attribute)
  is FIXED, not kept as a cost: the file equals the target's raw blob, so the path is complete. Stated cost kept in
  the manual: a user deleting, or cutting to a prefix, a path of the target inside the window is blamed.
- OM10 adopted as AI03; OM03 as AI07; OM09 as AI08; the other new mutants are AI02, AI04, AI05, AI06.
- FU-2 docstring and hint text, FU-3 count pin (151), FU-4 (above), FU-5 docstring: done. FU-1 closes with the tests.
- Not closed: the note site of the next run (`commit_present(..., final=True)` at the target-object-absent note) has no
  test that drives a stop signal through the whole run; the change is a one-argument pass-through.

## S2b: the exit-0 decision table decides the verdict (design note, tracked; round 2 of the independent review)

This section is the tracked design note of CON-537 S2b (commits d850ba09, bb945fd8 and the round-2 fix); it replaces the
untracked review working note the engine docstrings used to cite (section 11.4.215).

Rules (D1, D2, D3), as implemented in `exit_zero_table_verdict` and `compare_pre_verdict` of `scripts/sync/sync_all_upstreams.py`:

- D1 / R3b / R4f: for a path with W=absent, H is skip-worktree only if the post-write tag is `S` AND sparse checkout is in force
  (`h_effective`); the Q=missing to real mapping happens only for such a path whose parent is still missing and whose pre-write
  tag is `S` or which the target adds. Any other missing parent stays unsettled. Extended by the whole-range review fix (WH-1,
  section below): a REMOVAL whose parent chain is missing before and after, and a blocked path whose blocker the target put there.
- D2: the verdict `write_settled` returns for exit 0 is the table's (`done` only). The old predicate
  `exit_zero_write_unfinished` runs only when no pre-write snapshot exists.
- D3 / R6 (racy pre-write leaf, no filter program configured, W read by the no-follow walk): RT = the target blob rendered
  under the TARGET commit's attributes (`--attr-source`), RP = the pre-write blob under the pre-write commit's. Untracked or
  ignored `.gitattributes` on the chain, or a tracked one whose own verdict is not done: unsettled. (class, bytes) equal to
  the target's rendering: done. Equal to the pre-write rendering or to the pre-write raw blob: failed. A strict prefix of the
  target's rendering: failed. Anything else: unsettled, never done. A pre-write leaf OLDER than the racy window (2 s, newer of
  mtime and ctime) is compared by identity (same stat tuple = the file was not replaced = failed).

Round 2 (review `con537_s2b`, NO-GO on proof, not on behaviour):

- F1: tests for pre-write files aged past the window (`D3Aged`): a real exit-0 `git checkout` that cannot unlink the old file
  leaves it in place for content, mode, delete and type changes; never done, verdict failed. Mutants R12 (identity always
  changed) and R16 (always same) added and killed.
- F2: the racy class of every test is FORCED (mtime one hour ahead, so the age is negative whatever the load) and ASSERTED from
  the snapshot's own `racy` flag; the aged class is asserted the same way.
- F3: X1 is NOT equivalent (a racy update of a tracked `.gitattributes` is refused because the file is in its own chain); it is
  pinned by `test_D3_23`. F4 (that false refusal, safe direction) stays a follow-up: CON-PENDING-CON537-S2B-F4.
- F5: R15 (the raw pre blob left in place) is reachable by a real exit-0 write when the index records the raw file's stat
  (`test_F5_raw_blob_left_in_place_is_failed_not_done`). F6: R7 (unanswered target-tree read) is pinned at table level.
- F7: `tests/sync/test_faults.sh` forces the update's files racy in every run, checks that a second control run makes the same
  calls, and fails a fault run whose faulted call is not the control's call at that index.
- Follow-ups kept: F8 (cache sentinel), F4 above, CON-PENDING-CON537-S2B-SNAPSHOT-NONE, -MARKER-RECHECK, -STAGEPIN-UNRESOLVED-PARENT,
  -R6-PREENTRY-COMPARE, -S2A-F8-ORACLE-INDEPENDENCE, S2B-F11 (D1 false refusal when git recreates the parent), S3/S4.

## Whole-range review fix round (review `con537_whole`, NO-GO on WH-1)

Blocking finding WH-1 (source-defect, important, gate verdict): with non-cone sparse patterns `/*` and `!/sp/` the target
removes `sp/a.txt` (outside the cone, never on disk); the write is correct, but the table saw Q=missing, T=absent and
reported it failed (marker kept). The D1 mapping (Q=missing becomes real) covered only a target class f, x, l, g. Main
`605cfbd2` and the v2 base `06955346` reported done, so it was a regression of the same class as RG4-2 ("a correct write
reported failed because of how a path is observed").

Fix (`exit_zero_table_verdict`): (1) a REMOVAL (T=absent, W=absent) whose parent chain was missing before AND is missing now
reads Q=real (row R2a, done): a removal fails only by leaving the file (W is then not absent), so there is nothing the write
could have left old; the sparse tag is one way to get here, a directory the user deleted first is another (the same defect
in the non-sparse form, found by the class enumeration below); (2) a blocked path (W=blocked) with Q=missing and C=yes (the
target itself turned an ancestor into a file or link) reads Q=real (row R0). A parent that exists after the write keeps
Q=missing (unsettled).

Class check (section 11.4.276(C); class = "a CORRECT write reported failed/unsettled"). Instrument:
`tests/sync/exit0_class_matrix.py` (committed since round 2; the round-1 text below describes its first, uncommitted form): (11 scenarios + 2 CONTROL scenarios) x {checkout, merge --ff-only} x
{racy, aged} = 52 runs, each built from a real git write; the controls are a plain write (must be done) and a write that
could not unlink or create the file in a read-only parent (must be not done); both behaved as expected in all 8 control runs.
The sparse removal and the other sparse kinds are in the committed `WH1SparseClass` test, which has 8 shapes. Q/T members:
T=absent with Q=missing (sparse non-cone and cone mode, nested, executable, last file below, two removals, removal plus add, symlink
and gitlink removal, a user-deleted directory with and without siblings): FOUND and CLOSED (the user-deleted directory and the
sparse removal below a directory the target turns into a file were new members, both regressions against main); T in f, x, l, g with Q=missing (modify, add, mode change, add executable, symlink removal): done already; W=blocked with
Q=missing and C=yes: found and closed. Scoped out, with reason (safe direction, unchanged from the S2b design): Q in symlink,
nondir or unreadable BEFORE the write (a user-made chain; git exits 0 for a removal or a modify below a symlinked directory and
main said done, the tip says unsettled; measured with `cmp2.py`; C=no): CON-PENDING-CON537-S2B-PREEXISTING-BLOCKED-CHAIN, UNCONFIRMED
whether any rule could prove such a write correct. A parent that exists after the write is NOT a failure by itself and not
foreign interference: the write itself creates it whenever the target adds a sibling in the same directory (round 2, WH-1R,
below); the round-1 conjunct that treated it as one was wrong and is removed.

Tests: `WH1SparseClass` (6 tests, 52 shapes by subTest; RED before the fix: 16 failures for the sparse removals, then 12 for the
user-deleted directory and dir-to-file members) and `WholeRangeReviewPins` (4 tests) in `tests/sync/test_exit0_s2b.py`; mutants
W7, W8, W21, W22 (reviewer survivors, all NOT equivalent: each is now killed) and WH1a to WH1f in
`tests/sync/test_exit0_s2b_mutations.py`.

Round 2 (WH-1R, blocking, source-defect, important; regression against main). The round-1 removal mapping also required
`post["q"] == "missing"` (the parent still missing after the write). That is false for a correct write that creates the parent
itself: non-cone sparse `/*` `!/sp/` `/sp/keep.txt`, the target removes `sp/a.txt` and adds `sp/keep.txt` (git creates `sp/`);
the same without sparse (the user deleted `a/`; the target removes `a/x.txt`, adds `a/y.txt`). Reported `failed` /
`write-left-changes`, marker kept, both operations, racy and aged (main: done). Fix: the conjunct is dropped. Argument: a
removal fails only by leaving the old file, which is `W != absent`, and that is judged by the rows before the mapping; with the
pre-write chain missing (Q=missing, nothing old was on disk) and the leaf absent now, no parent state can bring the old file back,
whoever created the parent. Pre-write Q other than missing keeps its own Q (reviewer mutant A2: an unreadable pre-write chain stays
unsettled; pinned by `test_WH1R_golden_false_removal_mapping_needs_the_pre_write_chain_missing`). The blocked mapping keeps
`Q == "missing"` and `C == yes` (reviewer mutant A5: a pre-write non-directory ancestor stays unsettled; pinned by
`test_WH1R_golden_false_blocked_mapping_needs_the_pre_write_chain_missing`). RED first: the new test failed 8 of 8 shapes
at the tip (`WH1SparseClass`, 9 tests, 8 failures), GREEN after. `test_WH1_removal_parent_created_after_the_write_is_not_done`
encoded the wrong expectation and is replaced by `test_WH1R_removal_whose_parent_the_write_itself_creates_is_done`; mutant WH1a
(the conjunct dropped) is now the engine, and WH1e restores the conjunct and is killed. Class instrument committed:
`tests/sync/exit0_class_matrix.py`; class members enumerated there (round 3 of the fixes corrected this claim: the list below was NOT complete, the member 'a file the write turns into a directory while the pre-write chain was missing' was absent, see WH-1R2 below): write creates the parent (removal plus add in the same
directory, sparse and not, one level and nested, exec and link adds, two removals one add, removal plus modify in cone), the write
removes the parent (all files removed, directory replaced by a file or a symlink), a file replaced by a directory (the write creates
the parent; racy leaves are failed in the safe direction, the documented WH-2 cost), a new directory added. Broken-write controls
(more than a modify): removal left in a read-only directory, with and without a second parent created by the same write (sparse
and not), a created file removed again. Control needle: the same matrix against an engine without the removal mapping reports
64 to 68 mismatches. No false `done` found by the hunts listed in the report.

Round 3 (WH-1R2, blocking, source-defect, important; regression against main of the whole range). A member of the WH-1R class
the instrument did not enumerate: non-cone sparse checkout `/*` `!/sp/` `/sp/x.txt/in.txt`; the target turns the out-of-cone FILE
`sp/x.txt` into a DIRECTORY holding the in-cone file `sp/x.txt/in.txt`. git exits 0, HEAD is at the target, `git status` is
empty (a correct write; main: done); the tip reported `failed` / `write-left-changes` in all four columns (checkout and
fast-forward merge, racy and aged), and the same for a user-deleted `a/` with `a/x.txt` turned into `a/x.txt/in.txt`.
Mechanism: the removal mapping fired only for W=absent; here the leaf is a directory the write created (W=d) and the pre-write
chain was missing, so Q stayed `missing`, which is outside the table's domain, so the path was unsettled. RED first
(`test_WH1R2_a_file_the_write_turns_into_a_directory_with_a_missing_pre_write_chain_is_done`, 8 subtests, all failing at the
tip; the class matrix with the new shapes at the tip engine: see the evidence file), GREEN after. Fix: the mapping fires for
W in (absent, d) with T=absent and the pre-write chain missing; W=f, x, l, blocked, u, o stay unmapped (reviewer mutant V1,
here WH1h, shows 20 false-done rows when a file or link leaf is mapped; killed by the golden-FALSE tests). Argument: a
directory cannot be the old file, which is all a removal must not leave; the row that then reads the path (R2b: leaf identity
changed) already answers done for a file the write turned into a directory when the pre-write chain was real. Stated side
effect, decided: a foreign directory put at the removed path after the write reads done, racy or aged (an unpinned, documented
consequence; a directory is not the old file, and with a real pre-write chain row R2b already reads that done when aged). No
old content is hidden by it: every path below such a directory is an affected path or an ignored/untracked one judged by its
own row or by the status read. Reviewer mutants: V8 = WH1g (mapping only for W=absent; killed by the new test), V1 = WH1h,
V3 and V4 = WH1a and A2 (killed), V10 stale W (killed); V5 = WH1i (the mapping also for a pre-write symlink or non-directory
chain): ARGUED EQUIVALENT, not a survivor to fix: for W=absent or d with T=absent the table reads Q only in R0a
(Q=unreadable), and Q=symlink and Q=nondir are in the domain and read by no other row on that path, so the mapping changes no
verdict; pinned by `test_WH1R2_pin_a_pre_write_symlink_or_nondir_chain_with_the_path_absent_after_is_done_by_row_R2a`, which
states the current answer (done by R2a) so that a future row reading Q is noticed. Class check, redone with the reviewer's
extension shapes now in the instrument: depth 3 and 4, cone mode (`sp/inner`), rename within a directory (sparse and user
deleted), a symlink added in the cone, untracked content keeping the parent, file turned into a directory (flat, deeper child,
with a sibling added, user deleted, depth 4). The class is now enumerated by leaf kind W of the removed path: absent (WH-1,
WH-1R), directory the write created (WH-1R2), file or link or unreadable (golden-FALSE, never mapped), blocked (the WH-1 blocked
mapping). Measured (round 3): the class matrix is 168 runs; at the round-2 engine it reports 20 mismatches, all in the five WH-1R2 shapes (the
reviewer's other extension shapes were already green there); at the fix 0 mismatches and 0 blind controls; needle 1 (removal mapping
disabled) 108 mismatches, needle 2 (table always done) 4 mismatches and 18 blind control runs. Instrument: a second control needle (a table that always says done) now makes the broken-write controls read blind and a
shape mismatch, so the property "the controls are live" is checked and not claimed (finding N-4); the author report's
"16 reach the table / 4 not" figure was wrong, the reviewer measured 18 of 20 control runs reach the table, the other 2 being
the merge-modify controls where git itself exits 1. Minor round-3 items: T-1 (the A5 test comment stated a false ground truth:
after `checkout -f` the blocker IS the target's file and the write is correct; the test now says it pins a fail-closed design
choice, the pre-write chain must be missing); D-1 (manual line 414 still stated the round-1 rule, now the real one, manual
revision 20); H-1 (the review harness row `udel_pre_user_puts_foreign_file_after` never applied its foreign file, its
want label is wrong; harness only, noted here, the engine answer there is the correct-write answer). Review-round budget (whole-range review of CON-537, protocol v2): 2 independent review rounds consumed (round 1 found WH-1, round 2
found WH-1R2, both NO-GO); this change is the fix for round 2 and goes to review round 3 of the default cap of 3.

Other review items:
- WH-2 (minor): the racy-window false failed cost (a file the target turns into a directory, a write through autocrlf or a smudge
  filter) is stated in the manual (revision 19). Safe direction, by design.
- WH-3: the manual describes the S2b decision table, the pre-write snapshot, the racy cost and the fallback (revision 19).
- WH-4 / P-4, tracked-item text for the conductor (placeholder `CON-PENDING-CON537-STAGEPIN-UNRESOLVED-PARENT`, no id minted):
  "advance-pin stages a submodule pin in the root's index although the root's own state could not be read. Reproduction (harness
  `con537_s1_r2`, fault rc77): at call 84 (`ls-tree -r -z HEAD`) or call 85 (`ls-files -s -z`) after the root's merge the root
  is blind (`root.result=blind`), yet `vendor/t` is `updated` with actions `unresolved:parent-gitlinks` then `advance-pin` and is
  STAGED in the root's index; on main `605cfbd2` the same at calls 79 and 80. Pre-existing on main, not introduced by CON-537.
  Expected: stage-pin must refuse (no staging) when `unresolved_for(parent)` is not empty. Reviewer measurement: faults at calls 108/109/121
  leave vendor/t unstaged; call 123 leaves it STAGED with `unresolved:stage-pin-verify`."
- WH-7, tracked-item text (placeholder `CON-PENDING-CON537-S2B-SNAPSHOT-NONE`, no id minted): "when no pre-write snapshot exists
  (SNAPSHOT_MAX = 200000 affected paths, or the snapshot read did not answer) `write_settled` falls back to
  `exit_zero_write_unfinished`, which keeps the RG4-1 and RG4-2 behaviour (a converted path and a symlink-hidden removal read
  as settled). Expected: the fallback is unsettled, not trusted, or the bound is raised with a streaming snapshot."
- Pre-existing on main `605cfbd2`, NOT fixed here, placeholder `CON-PENDING-KILLPG-GUARD-MAIN-TESTS`: `cm_killpg_pgid_guard`
  FAILs with 23 unguarded sites, all in main's own files (`tests/lib/test_scratch_root_mutations.py` x19,
  `tests/lib/test_scratch_root_runner_mutants.py` x3, `tests/deps/test_pdftotext_setup_dependency.sh` x1); not attributable to
  this branch.
- N1: this document's revision header is bumped (7).

## Structural replacement (CON-537 structural design rev 3.1): amendments

Binding design: the structural design note rev 3 (author note outside the repository: `/mnt/DATA7TB/claude-tmp/plans/con537_structural_design_rev3.md`,
sha256 `2bacc7f75b5ba665692391d7f87667df785fb855bb491c871dcd85c833208d1c`) PLUS the delta-review report
(`/mnt/DATA7TB/claude-tmp/reviews/con537_design_review3/report.md`, sha256 `c81d92ab6b98b0eb8b33c1209fb90d7156d1c863a24c844bfbdab7a0d28de779`, verdict GO-with-changes).
Operator decisions in force: O-1 A, O-2 B, O-3 A, O-4 A, O-6 A, O-7 A; second review cap of 3 granted (total 3+3). The mechanism of rev 3
(EQ-1: for Q=missing the verdict equals the verdict with Q=real, except the closed list MD-I, MD-H, MD-A, MD-RM, MD-GL, all `unsettled`;
observation K of the raw post-write index tag read twice and unioned; row R5h with the strict compare; layer-2 outcome `pre`; the
rc model RC-1..RC-4; the reference-tree oracle; expectation register ER-1..ER-9) is unchanged. Rev 3.1 adds exactly these five amendments:

- **R3-1 (important, closes the DR-2 / DR-4b class for removal operations).** `rm-f` x HIDE none x OUT `old-back-before-write` (the old bytes put
  back and the parent made read-only after the snapshot): git exits 0, the old file stays, and the engine answers **done** on the tip for
  CHAIN present aged and for CHAIN leaf-only-deleted aged and racy (row R2b). Fix, scope O-7 A (every Q): a new row `R2p` inserted
  immediately before R2b, `{"T": absent, "W": f/x/l, "I": changed}`, verdict `compare-rm`; its resolver reads the layer-2 outcome `pre` (the
  work-tree blob id equals the PRE-write index blob id AND the path class equals the pre-write class): `pre` -> **unsettled** (every raw Q),
  any other outcome -> done as R2b did (a foreign file at a removed path stays done, O-3 A). `W = d` keeps R2b. It lands in T2b with the
  `pre` outcome. ER-6 and ER-7b become disjoint: ER-6 (a foreign file or link at a removed path) excludes OUT in {old-left,
  old-back-before-write, foreign-oldbytes}; ER-6 is restated per CHAIN: missing chain not done (MD-RM); real chain present aged done; real
  chain present racy not done (I unreliable, R6, no compare for T absent); CHAIN leaf-only-deleted done aged AND racy (no old leaf at the
  snapshot, I changed). ER-7b gains the removal case: bytes equal to the pre-write blob at a removed path, any Q: not done, label-agnostic.
  The cell `rm-f` x leaf-only-deleted x racy x old-back-before-write joins the register and T-fast group S3. A T3 RED/GREEN test pins it. The
  tip false done is filed in T0 as `CON-PENDING-CON537-R31-REMOVAL-OLDBACK-FALSE-DONE`. Following from O-7 A (not a new decision): O-3 stays as decided
  (a file at a removed path whose bytes are NOT the pre-write blob is still done on a real chain).
- **M-1 (T-fast escape for MD-GL).** T-fast group S5 is added: OP {gl-update, gl-add} x CHAIN {userdel-d1, userdel-d2} x HIDE none x
  AGE aged x OUT foreign-edit (a file or link put at the gitlink path) = 4 cells; T-fast upper bound 656. Tiers of needles and killers:
  needles (a), (b), (d), (e), (f), (g) and the MD-RM / MD-GL halves of (c) run in T-fast (MD-RM via S3 `rm-f` x userdel-d1, MD-GL via S5);
  cell killers MK1, MK4, MK5, MPre1..4, MGL1 (cell), MRC (unit) run in T-fast; MPre5, MO1..MO2 and every cell the T-fast groups do not
  contain (OUT foreign-oldbytes, SIB removes-others, WOP merge for hidden paths, racy x {prefix, target-missing} on visible paths) run
  in T-full only and are labelled so in the runner output.
- **M-2 (which HIDE values fix the chain).** `n-a:chain-fixed-by-sparse` applies to sparse-cone-excluded, sparse-noncone-excluded and
  sparse-empty-pattern-file ONLY (the path is excluded, no leaf, no parent). `sparse-no-pattern-file` does NOT fix the chain: git
  writes the path, so its CHAIN x OP cells are real cells (the D1_7 shape), subject to the other closed `n-a` reasons.
- **M-3.** The MK2 killer test T3-K2 (write, then `update-index --assume-unchanged`, then foreign bytes) runs with AGE **aged**; in the racy form
  the written file is I unreliable, the route is R6 compare-pre, and the mutant survives (measured by the reviewer).
- **M-4.** In s2b1 every hand-built observation comes from the helper `obs_for`; `G` and `K` are added THERE (and in the base dict of
  `test_D3_12_unreliable_shapes_never_compare`), not per call site, and a test-side check asserts that a hand-built observation carries every
  `EXIT0_DIMS` key, so a not-done assertion can never be satisfied by a missing key (an engine missing key stays unsettled by design).

### T0 owed items (placeholders only; no tracker id minted here)

Four §11.4.302 items for the conductor to file. Each has a reproduction line and evidence (path + sha256). Placeholders until the tracker mints ids.

| Placeholder | Reproduction | Evidence | Closure |
| --- | --- | --- | --- |
| `CON-PENDING-CON537-DR4A-HIDDEN-REALCHAIN-PREFIX` | real chain, hand skip-worktree, CHAIN leaf-only-deleted, git writes a strict prefix of the target: tip answers done (R5b on X none) | `/mnt/DATA7TB/claude-tmp/plans/rev3_ev/hunt2_tip.txt` ("H1 skipwt leaf-only prefix"), sha256 `bbd352e6274ce1ee48c3844a340954efb5c5662e6b6d576db454ababeb142997` | closed by the T3 RED/GREEN test `test_DR4a_hand_skip_worktree_leaf_only_prefix_is_failed` |
| `CON-PENDING-CON537-DR4B-REALCHAIN-AGED-RACE` | real chain, aged: the old bytes put back and the parent read-only after the snapshot, `git checkout --detach` exits 0 ("unable to unlink old"): tip answers done (layer 2 `other`) | same file ("H2 P2 ... aged"), same sha256 | closed by `test_DR4b_real_chain_aged_old_bytes_back_ro_parent_is_unsettled` |
| `CON-PENDING-CON537-STRICT-AUTOCRLF-FALSE-REFUSAL` | real chain, hand skip-worktree, leaf-only-deleted, `core.autocrlf=true`, correct write: tip done, the strict compare answers unsettled (`conv()` -> undecidable). Safe direction | `/mnt/DATA7TB/claude-tmp/plans/rev3_ev/hunt5_tip.txt`, sha256 `a0aae9095a4e0555b6a8e16f52acab09438bacb36960678919e65e515afbf07f` | OPEN. Option: exempt the built-in autocrlf / eol conversion from `conv()` in the strict compare; pinned meanwhile by `test_strict_autocrlf_false_refusal_is_unsettled` |
| `CON-PENDING-CON537-R31-REMOVAL-OLDBACK-FALSE-DONE` | `rm-f` x HIDE none x OUT `old-back-before-write` x CHAIN present aged, or leaf-only-deleted aged and racy: git exits 0 ("warning: unable to unlink"), the old file stays, the engine answers done (R2b) | `/mnt/DATA7TB/claude-tmp/reviews/con537_design_review3/ev/hunt6_rmleft_tip.txt`, sha256 `99b14398d9bcf9eddcc7a3a2db0bce72ef1798f973d28ca94a4a41346c1148e0` | closed by row R2p (T2b) and the T3 test `test_R31_removal_old_bytes_back_is_unsettled` |

