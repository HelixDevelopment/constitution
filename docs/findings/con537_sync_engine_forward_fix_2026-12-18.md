# CON-537 sync-engine forward fix: review findings, what changed, what is owed

**Revision:** 4
**Last modified:** 2026-12-18T23:30:00Z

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

Mutation harness (found in round 5, pre-existing at `0a9b8952`): 153 of the 495 mutants of `tests/sync/test_mutations.py` had an anchor that no longer occurs exactly once in the engine (the engine was reformatted after they were written); the harness reports those as errors. They are NOT re-anchored here (listed in the report as an item to file); the 17 that this round broke itself are re-anchored or replaced.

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
