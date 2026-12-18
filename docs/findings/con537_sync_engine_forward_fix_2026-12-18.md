# CON-537 sync-engine forward fix: review findings, what changed, what is owed

**Revision:** 3
**Last modified:** 2026-12-18T12:00:00Z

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

N1: a hidden (assume-unchanged / skip-worktree) path present before a failed ff and absent after is blamed, and the next run keeps the marker while such a path is left (new `hidden_present_before`, `earlier_write_left_hidden`). N2: the index is compared as raw bytes (lossy on either side is not settled). N3: render inputs are judged by value (smudge/process, attributesfile, autocrlf not false/no/off/0/input, eol not lf); the real-git tests are isolated from global config (`GIT_CONFIG_GLOBAL`, `GIT_CONFIG_NOSYSTEM`). N4: an untouched hidden path is never blamed. N5: mutants S37-S62 (S57 is equivalent and not added) cover R02/R03 and the new decisions. N6: doc claims fixed (the config-read count, the mutant-id claims, the I23/I33 mutant columns). The hidden-path and decoded-names classes are enumerated by property in the inventory. The only call-site change is `ls-tree` moving to `read_target_tree` (gate row renamed).

## UNFILED - owed (round 4)

F6 (process-doc note), F8 (commit-time check that a commit touching a gate's mutation-test anchors runs that test),
M6 and P1 (`scripts/setup.sh` pipe-lint, pre-existing). The reporting engine and the project's item database are the
conductor's, so they are recorded here, not filed (N7 disposition: not filed, named, nothing dropped).

## UNFILED - owed (round 3, unchanged)

F6 (process-doc note), F8 (commit-time check that a commit touching a gate's mutation-test anchors runs that test),
P1 (`scripts/setup.sh` pipe-lint, pre-existing).
