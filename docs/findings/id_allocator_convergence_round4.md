# Id allocator review convergence: round 4 (structural round)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09 |
| Status | active (PROVISIONAL: the round-4 change has no independent review verdict yet) |
| Tool | `scripts/workable-items/id_allocator.py` (revision 4) |
| Review budget | R_max 5 (§11.4.276); this is round 4, structural by §11.4.276(E); one round remains |

## Table of contents

- [Convergence assessment](#convergence-assessment)
- [Class enumeration before the fix](#class-enumeration-before-the-fix)
- [Classes closed class-wide](#classes-closed-class-wide)
- [RED and GREEN](#red-and-green)
- [Mutants](#mutants)
- [Equivalent or untested members](#equivalent-or-untested-members)
- [Owed](#owed)

## Convergence assessment

Review round 3 (report `review_idalloc_r3.md`, evidence `/mnt/DATA7TB/claude-tmp/rv-idalloc-r3.7EFGdJ/`)
returned NO-GO. Classes (a) membership and (b) the int64 id domain reappeared for the third time
(round 1 E8/E4, round 2 S2/F5, round 3 F1/F2). Revision 3 had fixed members of each class with
predicates that still had a third case nobody named: a worktree that cannot be examined was read as
"not a member", and a digit run was converted with `int()` before it was bounded. Revision 4 is a
new design for both, plus the framing class F3 that review round 3 named:

1. Membership is a THREE-outcome predicate (`classify()`): member, not a member (only with a proof),
   cannot tell (everything else). Cannot tell is never "free": `next` and `reserve` exit 2.
2. One digit parser (`parse_digits()`) bounds every digit run by its length before any conversion.
3. Every git output that carries a name or a message is NUL- or length-framed and decoded with
   `os.fsdecode`; commit objects are read raw through `git cat-file --batch`.

This is the author's assessment, not a verdict; the independent round-4 review decides.

## Class enumeration before the fix

Instrument: `/mnt/DATA7TB/claude-tmp/r4-idalloc.h6AfBEiw/gt/enum_classes.py`, an AST walk over the
tool (not a text grep). Controls ran first in the same process: a synthetic snippet with four known
members reported exactly those four; a comment and a string that only mention `int(` and `.split(`
counted 0; a fabricated needle counted 0; the known-present members `int(header[2])` and
`os.path.exists(work_db)` were found in the real file. Output:
`/mnt/DATA7TB/claude-tmp/r4-idalloc.h6AfBEiw/out/enum_before.log` (revision 3) and
`.../out/enum_after.log` (revision 4, needles `int(t)` and `os.path.realpath(p)`).

Revision 3 (tip e36698a1), every member and its fate in revision 4:

| Class | Members found | Members that were defects | Revision 4 |
| --- | --- | --- | --- |
| F1 presence and membership calls | 12 | `exists(work_db)`, `isfile(sib_db)`, `isfile(extra)` (a dangling link or an unexaminable path read as absent); `isdir(p)` and the `prunable` key (unexaminable and prunable entries skipped as not a member); `realpath(lines[0/1])` (common-dir output split by lines) | `db_present()` (absent only on ENOENT/ENOTDIR); `classify()`; `rev_parse_path()` one flag per call, one trailing newline removed |
| F2 `int()` conversions | 8 | all seven conversions of digit runs (DB row, reservation ref, ref name, tag message, commit message, blob text, given id) could exceed the 4300-digit limit and raise `ValueError`, mapped to exit 64 | every digit run goes through `parse_digits()`; the eighth, `int(header[2])` (a `cat-file` size), is checked with `isdigit()` first and comes from git |
| F3 split/decode/strip calls | 45 | `--show-toplevel` with `.decode().strip()` (twice: a path ending in a space or holding a newline); `for-each-ref` strict `.decode()` (non-UTF-8 ref name gave 64); the `%x00 ... %x01` message framing (a `\x01` or NUL byte in a message cut it); common-dir `splitlines()`; worktree porcelain without `-z` | `one_path()`; `for-each-ref` with `%00` records and `os.fsdecode`; raw commit objects via `cat-file --batch`; `worktree list --porcelain -z`. The other members split hex object names or only build labels |
| EX exception and exit sites | 20 | `except ValueError -> 64` (any decoding or `int()` failure while scanning became a usage error) | `UsageError` is the only path to 64; any other exception while scanning is `BLIND: internal error`, exit 2 |

Members that are ABSENCES (no code line to find, found by probes in
`/mnt/DATA7TB/claude-tmp/r4-idalloc.h6AfBEiw/gt/gt*.py`, logs `out/gt1.log` to `out/gt4.log`):
registrations that `git worktree list` omits (an unreadable or removed `gitdir` file, gt3); a
directory git cannot enter is printed `prunable` (gt3, so `prunable` is no proof); worktree HEADs
that are on no ref (F1b); tags that name a tree (no database lookup there); lazy fetch in a partial
clone; a BLOB-typed `atm_id`; a `--db-path` that leaves the repository.

## Classes closed class-wide

**F1 membership (three outcomes).** Every member of the "cannot tell" side has its own test:

| Shape | Outcome | Test |
| --- | --- | --- |
| locked worktree, path absent (drive not mounted) | cannot tell | `test_r4_locked_absent_worktree_is_blind` |
| exit codes per command under cannot tell | `next` 2, `reserve` 2 (no ref made), `check` 1 when found else 2, `audit` 1 on a collision else 2, `"partial": true` | `test_r4_cannot_tell_semantics_per_command` |
| `.git` link with mode 000 (git fails inside) | cannot tell | `test_r4_git_refusing_inside_worktree_is_blind` |
| dubious ownership (`GIT_TEST_ASSUME_DIFFERENT_OWNER`) | cannot tell | `test_r4_dubious_ownership_worktree_is_blind` |
| directory with mode 000 (git says prunable) | cannot tell | `test_r4_prunable_unreadable_path_is_blind` |
| parent not searchable, unlocked (prunable) and locked | cannot tell | `test_r4_unsearchable_parent_is_blind` |
| registration git does not list (gitdir unreadable / removed) | cannot tell | `test_r4_unlisted_registration_is_blind` |
| relative `gitdir` (`worktree.useRelativePaths`) | member (positive control) | `test_r4_relative_gitdir_registration_is_read` |
| path with a newline; path that is not UTF-8 | member, read | `test_r4_newline_in_worktree_path_is_read`, `test_r4_non_utf8_worktree_path_is_read` |
| stale, other repository, bare, `core.worktree` elsewhere | not a member (revision 3 tests, unchanged) | `test_member_*` |

**F1b worktree HEADs are tips**: `test_r4_current_detached_head_db_counts`,
`test_r4_prunable_worktree_head_db_counts`; a tag on a tree: `test_r4_tag_on_tree_db_copy_counts`.

**F2 digit runs**: `test_r4_long_digit_runs_are_counted_not_usage` (5000 digits in a message, a tag
message and a blob: counted, `next` answers), `test_r4_long_digit_db_row_is_blind_not_usage`,
`test_r4_zero_padded_run_is_one_number_everywhere` (`CON-<4400 zeros>9` is 9 in a message, `check`,
`reserve --id`, and a database row), `test_r4_long_given_id_is_usage`, `test_r4_digit_parser_bounds`.

**F3 framing**: `test_r4_non_utf8_ref_name_is_read`, `test_r4_soh_in_commit_message_is_read`,
`test_r4_nul_in_commit_message_is_read`, plus the two worktree-path tests above.

**F4 reviewer survivors**: RX1 `test_r4_stash_untracked_commit_is_read`, RX2
`test_r4_older_stash_message_is_read`, RX3 `test_r4_db_without_atm_id_column_is_blind` (no
`atm_id` column, and no `items` table at all).

**Strict presence of a database file**: `test_r4_unreadable_db_directory_is_blind`,
`test_r4_dangling_symlink_db_is_blind` (current and member worktree),
`test_r4_db_path_directory_is_blind`, `test_r4_db_symlink_in_tree_is_blind`; plus
`test_r4_blob_atm_id_is_counted`, `test_r4_malformed_reservation_ref_is_text`,
`test_r4_db_path_must_be_relative_inside`, `test_r4_partial_clone_is_blind_without_fetch`.

**F5 documentation**: the tool docstring and the guide (revision 4) were rewritten against the
code: SOURCES names tree tips and worktree HEADs; malformed reservation names are read as text;
the exit-code table is per command; the contention message no longer says "in a row" (the count
is cumulative). Round-3 F5.6: whether round 2 raised an S8 or an S10b is still UNKNOWN; the round-2
report text was not found under `/mnt/DATA7TB/claude-tmp/rv-idalloc-r2/` or in the session
scratchpad. F5.7: the trailer stays `Roadmap-Item: UNFILED - owed`. The allocator could issue an
id only by `reserve` (a ref in the real repository) or by `next` over the real repository (which
opens other worktrees' WAL databases and leaves side files); both were forbidden for this round,
so no id was minted.

## RED and GREEN

All runs: `bwrap --unshare-net --clearenv`, `/` read-only, a tmpfs `/tmp`, HOME unset
(`/mnt/DATA7TB/claude-tmp/r4-idalloc.h6AfBEiw/bw.sh`).

- RED, written first, against the revision-3 tool through its real invocation path:
  `Round4Test` 30 tests, `FAILED (failures=28, errors=1)`; 24 test methods failed (subtests count
  separately); the 6 that passed are RX1, RX2 and RX3 killers (revision 3 behaved correctly there),
  the symlink-in-tree test, the long given id, and the relative-gitdir positive control
  (`out/red_round4.saved.log`).
- RED of the tests added after the first GREEN, against revision 3: 5 tests, 7 failures
  (`out/red_round4_added.log`). Two of them fail on the message only (revision 3 was already exit 2
  there, for another reason): the directory at the database path and the symlink in a tree.
- GREEN, revision 4: the full suite, 82 tests, OK (`out/green_final.log`).

## Mutants

`scripts/workable-items/tests/id_allocator_mutants.py` holds 83 mutants: the 44 earlier ones
(16 of them with their find text moved to revision 4's code, listed in the file's header; for the
reviewer mutants RM2, RM3 and RV3 this is a port, no longer verbatim), the
reviewer's RX1, RX3 and RX4 VERBATIM, RX2 PORTED (its site, the `git log --all *stash` message
read, does not exist in revision 4; the port removes the same input, the stash entries, from the
commit walk), and 35 R4-* mutants, one per closed member above. The runner gained `--full`, which
runs the whole suite against every mutant (the reviewer's mode). The reviewer's own runner cannot
run `r3_mutants.py` verbatim on revision 4 for the same reason (RX2's find text is gone).

Results, from a `git archive e36698a1` copy with the four changed files laid over it, in
`mktemp -d` under the sandbox above (`out/mut_named.log`, `out/mut_full.log`; file hashes in
`out/final_code_sha256.txt`): named-test mode (baseline green on 69 tests) killed 83, survived 0;
full-suite mode (baseline 82 tests green) killed 83, survived 0. Both runs exited 0. A first
named-test run killed 82 of 83 and showed `R4-stdout-strict` SURVIVING
(`out/mut_named_pre.log`): Python escapes stdout by itself under C, POSIX and C.UTF-8 locales, so
the sandbox could not see a strict stdout. The test now forces a strict stdout with
`PYTHONIOENCODING=utf-8:strict` (what an `en_US.UTF-8` user gets), was observed RED on the mutant
and GREEN on the tool, and kills it.

## Equivalent or untested members

- `classify()`: "git reports no top level there" (common directory matched, top level not
  reported) has no fixture; no way to reach it was found. It answers cannot tell.
- `db_blob_at()`: a directory or submodule at the database path in a tree answers "no database";
  `path != want` in the `ls-tree` loop is not reachable with literal pathspecs (equivalent).
- `cat_file_batch()`: the header's object-name comparison is defence in depth (git answers in
  order).
- The catch-all `BLIND: internal error` has no known input after revision 4.
- A reservation ref with a digit run longer than a file name allows cannot be created (refs are
  files); `parse_digits()` is tested directly instead.
- Stale working directories `/mnt/DATA7TB/claude-tmp/idalloc-test-jkh8ip70` and
  `/mnt/DATA7TB/claude-tmp/idalloc-test-w992r1_b` were found and left untouched: their creator is
  UNKNOWN.

## Owed

- The independent round-4 review (round 5 is the last one under R_max 5).
- Re-measurement of revisions 3 and 4 on the real repository (not run: it would open other
  worktrees' WAL databases and leave side files).
- A real roadmap item id for the trailer (`Roadmap-Item: UNFILED - owed`).
- Everything owed by the guide's Departures (engine wiring, cross-clone reservations, the gate,
  `remint_ids.py`).
