# Id allocator: structural round after review r2 of revision 7 (revision 8)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-15 |
| Last modified | 2026-12-15 |
| Status | superseded: the independent review of revision 8 (round 4 of the budget) returned NO-GO; revision 9 answers it ([`id_allocator_convergence_round9.md`](id_allocator_convergence_round9.md)) |
| Tool | `scripts/workable-items/id_allocator.py` (revision 8) |
| Review budget | fresh budget of 5 rounds that began with revision 6 ([`id_allocator_convergence_round6.md`](id_allocator_convergence_round6.md)): round 1 (revision 6) GO-with-follow-ups, round 2 (revision 7) NO-GO, this is round 3, made structural under §11.4.276(E) by a fresh fixer |
| Roadmap item | CON-2001 |

## Table of contents

- [Why a structural round](#why-a-structural-round)
- [The two case tables](#the-two-case-tables)
- [Findings of review r2 and their fate](#findings-of-review-r2-and-their-fate)
- [RED and GREEN](#red-and-green)
- [Mutants](#mutants)
- [Owed and UNCONFIRMED](#owed-and-unconfirmed)

## Why a structural round

Review r2 of revision 7 (report `/mnt/DATA7TB/claude-tmp/reviews/review_id_allocator_r2.md`,
evidence `/mnt/DATA7TB/claude-tmp/reviews/ida_r2/`) returned NO-GO. Its three important findings
had one shape: the database read (G1, G2) and the advisory decision (G3) were each proven by one
or two tests, so seven reviewer mutants of those two pieces survived the whole suite. A point fix
per surviving mutant would repeat the shape. Instead each piece now has ONE case table in the test
file, written as data before the tests, with one test per row and a meta-test that fails when a
row has no test or a test has no row. The code changes are small (G4, G8); the proof is what was
replaced.

## The two case tables

`DB_READ_CONTRACT` (DB01 to DB12): a missing copy is not created; a row that is only in the
`-wal` file is read; the database file and its `-wal` file are byte-identical after `check`,
`next` and `audit`, for the working-tree copy and a `--db` copy; `items` itself is read in every
column; every ordinary table is read, also one whose name ends like a shadow table; every id in
one value, TEXT and BLOB; FTS5 content through its shadow table, labelled with the shadow table's
name; a virtual table whose module this sqlite lacks is skipped, not BLIND; a TEXT cell that is
not UTF-8, in another table and in an `items` title, is read without BLIND; a committed copy gets
the same read.

`ADVISORY_DECISION` (ADV01 to ADV10), each read in both copy orders: sibling notes with different
`created_at` give one notes advisory with the two notes; a shared unique `created_at` joins the
rows and gives none; a batch stamp joins nothing, so the advisory fires; one appended note, two
appended notes, whitespace on one side or both sides, and identical titles give none; different
titles with one unique `created_at` give only the `created_at` advisory; different titles with
different `created_at` are a collision; and the output prints each unordered pair once and never
prints two different titles as one string, also when three titles differ further apart than the
view width.

## Findings of review r2 and their fate

| Id | Finding (r2) | Fate in revision 8 | Test |
| --- | --- | --- | --- |
| G1 | read-only contract pinned only for "missing file not created"; RC1, RC2 survive; no WAL fixture | WAL fixture (writer commits, then `os._exit`); USED for a WAL-only row, `db` and `-wal` byte-identical; RC1, RC2 adopted verbatim | DB02, DB03 |
| G2 | the all-tables claim proven by one test; RC3, RC4, RC5 survive | one row per case; RC3 to RC5 adopted verbatim | DB04, DB06, DB07, DB08 |
| G3 | RC7 survives: no test of sibling notes with a shared unique `created_at` | rows for unique, batch and different stamps; RC7 adopted verbatim | ADV01 to ADV03 |
| G4 | one undecodable TEXT cell makes the run BLIND | every TEXT value read as bytes, in `items` (decoded with replacement) and in the other tables (matched on bytes); the now unreachable `str` branch of the cell loop removed | DB10, DB11 |
| G5 | Limits overstated: encoded ids in database cells are not read | listed under "Shapes still NOT read" in the guide | n/a (document) |
| G6 | the recorded next free id cancelled itself | the number is no longer written; the record states that writing a number blocks it; this commit's message names no candidate id | n/a (document) |
| G7 | CON-2020..2022 mapping wrong; CON-2022 incomplete | mapping from `baace676` (S2, S1, S3 as 2020, 2021, 2022); the 8 commit subjects of PR #68 and `docs/CONTINUATION.md:131` that use CON-2022 for S1; CON-2022 names up to four items, all provisional | n/a (document) |
| G8 | 40-character cuts print two titles identically; pairs printed in both orders | full titles in JSON, a `notes` field, each unordered pair once, one-line views that keep different titles different (widened when the differences are far apart) | ADV01, ADV10 |
| G9 | round-6 owed list stale | updated in revision 3 of that record | n/a (document) |
| G10 | RED log taken on an earlier test text | regenerated on the committed text (below) | n/a (evidence) |
| O1 | findings README indexes 20 of 33 documents (measured after merging `main`) | out of scope; recorded as UNFILED - owed in [`id_collisions_con_2021_2026.md`](id_collisions_con_2021_2026.md) | n/a |

RC6 and RC10 were reported as "no behaviour change; drop or document". Both do change behaviour
on inputs the r2 fixtures did not reach, and both are adopted: RC6 (virtual tables read) makes the
run BLIND on a virtual table whose module is missing (DB09, `no such module`) and labels FTS5 ids
with the virtual table instead of its shadow table (DB08); RC10 (whitespace not folded in
`different_notes`) gives a false advisory when the whitespace differs on both sides
(`'Port  (x)'` against `'Port (x) '`, ADV06). RC8 and RC9 were already killed and are kept.

## RED and GREEN

Evidence directory: `/mnt/DATA7TB/claude-tmp/reviews/ida_r3_structural/`.

- `red_round8_final.log`: the final `Round8Test` text against the revision-7 tool (`21e8558d`):
  21 tests, 5 failures and 2 errors (ADV01 in both orders: no `notes` field; ADV10: pairs printed
  twice, titles cut alike; DB10 and DB11: BLIND on an undecodable cell); then GREEN, 21 OK, on the
  working-tree tool. `red_round8.log` is the first RED, on the first test text.
- `pre_fix_rc_kills.txt`, `pre_fix_RC*.log`: before any tool change, each reviewer mutant RC1 to
  RC7 and RC10 applied verbatim to the revision-7 tool fails at least one `Round8Test` row that
  passes on the unmutated revision-7 tool.
- `red_round7_regenerated.log` (G10): the committed round-7 test text of `21e8558d` against the
  revision-6 tool (`c6b05dab`): `test_r7_worktree_db_id_only_in_another_table_is_used` (the
  committed `assert_used("008", ...)` form, line 1905) and the sibling-notes test FAIL; the same
  tests pass on the revision-7 tool.
- `final_tree_sha256.txt`: sha256 of the tool, the test file, the mutant list and the runner the
  final runs used (the files of this commit).
- `suite_final_A.log`, `suite_final_B.log`, `suite_rc.txt`: the whole suite, twice, on that tree.
  `suite_run1.log` and `mutation_named_run1.log` are an earlier pair on a test text that differed
  only in two comments.

## Mutants

The mutant list grew from 161 (revision 7) to 179: the ten reviewer mutants RC1 to RC10, adopted
verbatim, and eight own mutants `R8-*` for the fixes of this round (bytes read of other tables and
of `items`, pairs printed once, the `notes` field, uncut JSON titles, distinct views, the widened
view window). Each find text occurs exactly once in the tool, and each named test exists.

| Run | Mode | Baseline | Result | Time | Load at start |
| --- | --- | --- | --- | --- | --- |
| `mutation_named_final_A.log` | named | green on 137 tests | killed 179, survived 0 | 619 s | 39.47 |
| `mutation_named_final_B.log` | named | green on 137 tests | killed 179, survived 0 | 502 s | 38.07 |
| `suite_final_A.log` | unit suite | - | 159 tests OK | 151 s | 41.97 |
| `suite_final_B.log` | unit suite | - | 159 tests OK | 172 s | 40.86 |

Both named runs and both suite runs used the tree recorded in `final_tree_sha256.txt`; each named
log holds 18 `KILLED` lines for RC1 to RC10 and `R8-*`. The full mode (every mutant against the
whole suite) was not run in this round; it is owed (below).

## Owed and UNCONFIRMED

Revision 2 of this record (2026-12-15) adds what the independent review of revision 8 (review
r4, NO-GO) measured; it is the reviewer's measurement, quoted, not re-run by the author:

- The independent review of revision 8 is done: NO-GO (F1 to F4, S1, S2, D1, D2). Revision 9
  answers it ([`id_allocator_convergence_round9.md`](id_allocator_convergence_round9.md)).
- The full-mode mutation run (the whole suite against every mutant) is still owed.
- `-shm` (D1, measured by the reviewer): `check` changed an EXISTING `-shm` file of a WAL fixture
  while the database file and its `-wal` file stayed byte-identical; a cleanly closed WAL database
  passed with `--db` was left with a new 0-byte `-wal` file and a 32768-byte `-shm` file. DB03 does
  not check `-shm` files; the guide says such files can be created or changed.
- Two different non-UTF-8 titles DO merge (S1, measured by the reviewer): `b"abc \xff"` and
  `b"abc \xfe"` both decoded to `"abc \ufffd"` and `audit` treated them as one item (revision 7
  was BLIND, exit 2, on them). Revision 9 decodes with `surrogateescape`.
- Encoded ids in a committed database blob (D1, measured by the reviewer on one small fixture): a
  base64 id in a TEXT cell and a zlib-compressed id in a BLOB were reported USED by the tree scan;
  with `--no-tree-scan` the answer was UNKNOWN (exit 2, fails closed). An id split across overflow
  pages of a large database remains UNCONFIRMED.
- The guide's statement that virtual-table content is in shadow tables that are read was FALSE
  for a contentless FTS5 table (D2: its id was reported free); external-content FTS5 is read.
  Revision 9 reports a contentless FTS table as CANNOT READ.
- Everything owed in [`id_allocator_convergence_round6.md`](id_allocator_convergence_round6.md)
  stays owed (wiring into `add --prefix`, `report_item.sh`, `remint_ids.py` and `subtask-add`,
  shared reservations, the audit gate).
