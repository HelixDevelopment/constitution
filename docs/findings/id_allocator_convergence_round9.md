# Id allocator: fix round after review r4 of revision 8 (revision 9)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-15 |
| Last modified | 2026-12-15 |
| Status | active (PROVISIONAL: revision 9 is not yet independently reviewed) |
| Tool | `scripts/workable-items/id_allocator.py` (revision 9) |
| Review budget | the budget of 5 rounds that began with revision 6: round 1 (revision 6) GO-with-follow-ups, round 2 (revision 7) NO-GO, round 3 (revision 8, structural), round 4 (review r4 of revision 8) NO-GO; the review of revision 9 is round 5, the last of the budget (§11.4.276(E)(3)) |
| Roadmap item | CON-2001 |

## Table of contents

- [What review r4 found](#what-review-r4-found)
- [The generated database-read contract](#the-generated-database-read-contract)
- [Findings of review r4 and their fate](#findings-of-review-r4-and-their-fate)
- [RED and GREEN](#red-and-green)
- [Mutants](#mutants)
- [Final runs on the frozen tree](#final-runs-on-the-frozen-tree)
- [Owed and UNCONFIRMED](#owed-and-unconfirmed)

## What review r4 found

Review r4 of revision 8 returned NO-GO. Its main finding (F1) was the class revision 8 meant to
close: the database read was proven for one copy source at a time, so four reviewer mutants that
break the read for one source, or for one shape of table, survived the suite (RD1: other tables
skipped for a `--db` copy; RD2: skipped for a sibling worktree's copy; RD3: an ordinary table whose
DDL contains the word VIRTUAL treated as a virtual table; RD9: only the first 256 bytes of a value
scanned). Its other findings: non-UTF-8 `atm_id` and `created_at` untested (F2, mutants RD6, RD7);
the advisory test did not tie each note to its own title (F3, mutant RD4); a reservation of another
prefix moved the next id of this prefix (F4, mutant RD8); two different non-UTF-8 titles merged in
`audit` (S1); a table NAME that is not UTF-8 makes `check` and `next` BLIND (S2); and two documentation
findings (D1, D2).

## The generated database-read contract

`DB_READ_CONTRACT` in `scripts/workable-items/tests/test_id_allocator.py` is now the round-8 rows
(DB01 to DB12, unchanged, with their tests) plus a GENERATED cross product: every copy source
(`own` working tree, `sibling` worktree, `dbopt` file passed with `--db`, `tree` committed copy)
times every read rule in `DB_READ_RULES`. Each cell is one generated test,
`test_r9_db_<source>_<rule>`, which writes the rule's fixture into that source and runs
`check --no-tree-scan` on the rule's id, so only the sqlite read can find it, expecting the exact
`USED (<where>)` line (or, for a contentless FTS table, CANNOT READ and UNKNOWN, exit 2). Every cell
also checks a negative control id that is not in the fixture (UNKNOWN, exit 2, because the scan is
partial) and, where the rule names one, the exit status of `next --no-tree-scan`.

The rules: an id in a column of `items`; in another ordinary table, also one whose name needs
quoting; in a table whose name ends like a shadow table (five suffixes); every id in one value, TEXT
and BLOB; in an FTS5 table (read through its `_content` shadow table); in a virtual table whose
module this sqlite lacks (skipped, `next` still exit 0); in a TEXT cell that is not UTF-8; in an
ordinary table whose DDL contains the word VIRTUAL; after more than 4 KB of text and inside a 9000
byte BLOB; in a contentless FTS5 table (CANNOT READ); in an external-content FTS5 table (read
through its content table); and one rule per `items` column holding bytes that are not UTF-8
(`atm_id`, `title`, `created_at`, `location`).

The meta-test `test_r9_db_cells_are_generated` fails when a cell has no test, a test has no cell, a
rule key or rule id repeats, the negative control id appears in a rule, or the loader does not see
every generated test name.

## Findings of review r4 and their fate

| Finding | Fate |
| --- | --- |
| F1 (important): RD1, RD2, RD3, RD9 survive | Test gap. The generated contract above; the four mutants adopted verbatim, each KILLED before the tool change (see below). |
| F2: non-UTF-8 `atm_id`, `created_at` untested | Test gap. One rule per `items` column; RD6 and RD7 adopted verbatim and KILLED. |
| F3: ADV01 does not tie notes to titles | Test gap. ADV01 asserts `notes[i] == trailing_notes(titles[i])` for every i; RD4 adopted and KILLED. |
| F4: a reservation of another prefix moves this prefix | Test gap (revision 8 already counted only its own prefix). `test_r9_reservation_counts_only_its_own_prefix` (a reservation ref of prefix ABC: the next CON id is unchanged, the ABC id is reserved, the next ABC id follows it); RD8 adopted and KILLED. |
| S1: two non-UTF-8 titles merge in `audit` | Fixed. `_text()` decodes with `surrogateescape`, which is lossless, so `b"abc \xff"` and `b"abc \xfe"` stay two titles. ADV11 (`test_r9_adv11_undecodable_titles_are_told_apart`): the two undecodable titles are reported with two distinct views, in both orders; a valid UTF-8 pair of control characters is still a collision. Mutant R9-items-decoded-with-replace KILLED. |
| S2: a non-UTF-8 table NAME makes `check`/`next` BLIND | Documented, not handled. The read fails closed (BLIND, exit 2), which never names a used id free; the guide no longer says every TEXT value is read. A probe on 2026-12-15 reproduced it: exit 2, `BLIND: database copy file:... cannot be read: Could not decode to UTF-8 column 'name' ...`. |
| D1: side effects and encoded ids | Guide and the round-8 record now carry the reviewer's measurements (an existing `-shm` changed while the database and `-wal` stayed byte-identical; a cleanly closed WAL database given with `--db` gained a 0-byte `-wal` and a 32768-byte `-shm`; a base64 id in a TEXT cell and a zlib-compressed id in a BLOB were found by the tree scan, UNKNOWN with `--no-tree-scan`). Ids split across overflow pages stay UNCONFIRMED. |
| D2: guide says virtual-table content is in shadow tables that are read | Fixed in the tool and the guide. A contentless FTS table (`content=''`) keeps no text; revision 8 named its id free. Revision 9 reports such a table as CANNOT READ (the scan is partial: `next` is BLIND, a free answer from `check` is UNKNOWN). External-content FTS5 is read through its content table. Other virtual tables whose module is missing are skipped, as before. |

## RED and GREEN

- RED (tool of revision 8, commit `d2939bf0aa5792a1820431e22c4ee5ebc096d6e6`, against the
  round-9 tests before the external-content rule was added): 61 tests ran, 10 failed: ADV11 in
  both orders, and the contentless FTS5 cell for all four sources (two assertions each). Every
  other cell passed on revision 8, so F1, F2, F3 and F4 were test gaps, not tool defects.
- Reviewer mutants on the tool of revision 8, run against the round-9 tests: RD1, RD2, RD3, RD4,
  RD6, RD7, RD8 and RD9 all KILLED (evidence `pre_fix_rd_kills.txt`).
- GREEN (tool of revision 9, with the external-content rule): the round-8 and round-9 classes, 84
  tests, OK.

Evidence: `/mnt/DATA7TB/claude-tmp/reviews/ida_r5/` (`red_round9.log`, `pre_fix_RD*.log`,
`pre_fix_rd_kills.txt`, `green_round9.log`).

## Mutants

`scripts/workable-items/tests/id_allocator_mutants.py` grows from 179 to 191 mutants: the eight
reviewer mutants RD1, RD2, RD3, RD4, RD6, RD7, RD8 and RD9, copied verbatim, and four of the author's
own (R9-contentless-not-reported, R9-contentless-any-content-option, R9-contentless-never-matches,
R9-items-decoded-with-replace). RD5 (a lock change) was not adopted: it concerns locking, which this
round did not touch. Every mutant applies exactly once to the tool of revision 9.

## Final runs on the frozen tree

The four code files were hashed before the runs (`final_tree_sha256.txt`) and checked again
after them from the worktree root: all four OK (`final_tree_verify.txt`). The first check, chained
to the end of the runs, ran from the tests directory, could not open the files by their relative
paths and printed a misleading `verify_rc=0`; it is not counted.

| Run | Started (CET) | Load at start | Result | Seconds |
| --- | --- | --- | --- | --- |
| Unit suite A | 2026-12-15 16:01:36 | 74.23 | 222 tests, OK, exit 0 | 178 |
| Unit suite B | 2026-12-15 16:04:34 | 37.86 | 222 tests, OK, exit 0 | 185 |
| Named mutation A | 2026-12-15 16:07:39 | 34.42 | killed 191, survived 0, exit 0 | 467 |
| Named mutation B | 2026-12-15 16:15:26 | 50.67 | killed 191, survived 0, exit 0 | 429 |

Evidence: `suite_final_A.log`, `suite_final_B.log`, `mutation_named_final_A.log`,
`mutation_named_final_B.log` in `/mnt/DATA7TB/claude-tmp/reviews/ida_r5/`. All runs used
`nice -n 10`, one at a time.

## Owed and UNCONFIRMED

- The independent review of revision 9 (round 5, the last of the budget); revision 9 is
  PROVISIONAL.
- The full-mode mutation run (the whole suite against every mutant) is owed; only the named mode
  ran.
- DB03 still does not compare `-shm` files; the guide says a run can create or change them.
- Ids split across overflow pages of a large database: UNCONFIRMED.
- A table name that is not UTF-8 is not read: the scan fails closed (BLIND), never names a used
  id free, but it does not answer.
- The S2 probe on 2026-12-15 ran the tool with `--repo` set to the worktree of this round, so it
  also opened the read-only database copies of the other worktrees of the repository. No `-wal` or
  `-shm` file in them had a modification time from the probe, but sqlite can write a `-shm` file
  through a memory map without moving its time, so whether the probe changed one is UNCONFIRMED.
