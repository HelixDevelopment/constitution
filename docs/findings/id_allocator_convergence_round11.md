# Id allocator: fix round after review r6 of revision 10 (revision 11)

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-15 |
| Last modified | 2026-12-16 |
| Status | active (PROVISIONAL: revision 11 is not yet independently reviewed) |
| Tool | `scripts/workable-items/id_allocator.py` (revision 11) |
| Review budget | the budget of 5 rounds that began with revision 10 (the structural replacement after review r5): round 1 (review r6 of revision 10) returned NO-GO; the review of revision 11 is round 2 |
| Roadmap item | CON-2001 |

## Table of contents

- [What review r6 found](#what-review-r6-found)
- [What changed](#what-changed)
- [Findings of review r6 and their fate](#findings-of-review-r6-and-their-fate)
- [RED and GREEN](#red-and-green)
- [Mutants](#mutants)
- [Final runs on the committed head](#final-runs-on-the-committed-head)
- [Disclosures](#disclosures)
- [Owed and UNCONFIRMED](#owed-and-unconfirmed)

## What review r6 found

Review r6 of revision 10 (`/mnt/DATA7TB/claude-tmp/reviews/ida_r6_review/`) returned NO-GO. Its
critical finding (F1) was a false "free": revision 10 took a full-text table as readable and read
only `<name>_content` whenever the catalogue listed a table of that name as `shadow`. sqlite lists
ANY table named `<fts>_content` as `shadow`, an ordinary table the user created included, so a
contentless FTS5 table with an ordinary `c_content` next to it (created before or after it) was
read through the ordinary table, and the contentless table's ids were named free. The same shortcut
read the transformed text of an FTS4 table with `compress=` and the UNINDEXED-only shadow of an FTS5
table with `contentless_unindexed=1` (sqlite 3.48 or later). The other findings: a symbolic link to
a database copy was read with the `-wal` and `-journal` next to the LINK, where sqlite never keeps
them (F2); two reviewer mutants survived (RW1: a part that cannot be read is taken as absent; RW9:
only the first declared column is scanned) and a third (RW2) was offered for review (F3); a part was
opened with a plain `open()` (a FIFO blocked the tool for ever), its type was not checked and its
size had no limit (F4); a column name that is not UTF-8 made the whole run BLIND ("internal error
while scanning: UnicodeDecodeError", measured on revision 10) instead of that one table (F5); an external content table whose stale text gives the same tokens passes the FTS
integrity check (F6). A note of the review: a `-journal` that names a super-journal made the tool
delete the file the journal names.

## What changed

- **No name is trusted (F1).** The `<name>_content` shortcut is gone. Every full-text table that
  passes the module and integrity checks is read through the table itself
  (`SELECT <declared columns> FROM <table>`), so an FTS4 `compress=` text arrives uncompressed and
  the indexed columns of a `contentless_unindexed=1` table arrive as NULL. A NULL the table returns
  counts as "no text here" only when it is PROVEN to be a NULL stored in the shadow table: in the
  private snapshot every NULL cell of the matching column of `<name>_content` (`c<k>` for FTS5,
  `c<k><column name>` for FTS3/4) is set to the text `00`, the column is read again through the
  table, and it must return no NULL; the change is rolled back. A contentless table, an external
  content table, a `contentless_unindexed` table and an ordinary table that only carries a shadow
  name all keep returning NULL, so they are CANNOT READ (fail closed). No rowid is used to match
  rows: a probe showed that an FTS5 table NAMED `rowid` returns its hidden table-name column for
  `rowid`, the same value for every row, on sqlite 3.46.1 and 3.53.1
  (`/mnt/DATA7TB/claude-tmp/reviews/ida_r7/exp/probe_r11_rowid.txt`). An earlier draft of this
  round matched rows by rowid; it was replaced after that probe, before any commit.
- **A symlinked copy is read at its target (F2).** A working-tree or `--db` path is resolved with
  `os.path.realpath(path, strict=True)`; its `-wal` and `-journal` are read next to the target. A
  path that cannot be resolved (a link loop) is BLIND ("the path cannot be resolved"), never read and
  never "absent".
- **Parts are opened without waiting, checked and capped (F4).** Each part is opened with
  `O_RDONLY | O_NONBLOCK | O_CLOEXEC`, its type is checked on the opened descriptor (`S_ISREG`) and
  at most `copy_limit() + 1` bytes are read. `copy_limit()` is `MemAvailable // 16`
  (`MEMORY_DIVISOR`); `ID_ALLOCATOR_MEMORY_BUDGET` does not lower it, because that budget bounds
  what a git blob may expand to and a database copy is never expanded. A FIFO, a device, a
  directory, a part that cannot be read (for example mode 0) or a part larger than the limit is
  BLIND. A part that does not exist is still absent.
- **A column name that is not UTF-8 makes only its table CANNOT READ (F5),** for an ordinary table
  and for a full-text table; every other table is still read.
- **A super-journal is BLIND.** Before anything is written to the snapshot, the `-journal` is read
  the way sqlite reads it (`readSuperJournal` in `pager.c`): the length at offset -16, the checksum
  at -12 and the magic `d9d505f920a163d7` at -8 from the end. A journal whose first byte is 0 is not
  hot and is read as it is; a record sqlite ignores (length 0, a length past the start of the
  journal, a checksum that matches neither the signed nor the unsigned byte sum of the name) is not
  a record. Any other record makes the copy BLIND: sqlite, playing such a journal back, would first
  ask whether the named file exists and, after the roll back, delete it.
- **F6 is documented, not fixed.** The guide's `Limits` section states it, and
  `test_r11_f6_token_equivalent_stale_content_is_a_documented_limit` pins the behaviour so a change
  is noticed.

## Findings of review r6 and their fate

| Finding | Fate |
| --- | --- |
| F1 (critical): the `<name>_content` name trusted; contentless table read through an ordinary table; FTS4 `compress=` and FTS5 `contentless_unindexed` read from the shadow | Fixed for the shapes below, NOT class-wide (corrected in revision 3 of this record: review r7 of revision 11, finding N1, made a contentless table read as free through the proof's own write, which fired a trigger the database defines; see [round 12](id_allocator_convergence_round12.md)): no name is trusted, every full-text table is read through the table, a NULL counts only when the sentinel proof shows it stored. Generated rules, each on every copy source: an ordinary `c_content` next to a contentless FTS4 and FTS5 table, three shapes (plain, shadow layout with a NULL cell, shadow layout with a text cell) in both creation orders, plus `contentless_delete=1`; `compress=` with `hex` and `lower` for FTS4 (and FTS3, which has no such option: measured, the two words become ordinary columns); `contentless_unindexed=1` (SKIP with reason on sqlite older than 3.48.0); an external content table on a view whose SECOND column holds the id; stored NULLs in FTS3, FTS4 and FTS5 (first and later cells); an FTS5 table named `rowid` (stored and external). |
| F2: symlinked copy read next to the link | Fixed: `realpath(strict=True)`; rules `symlink_wal_only` and `symlink_hot_journal` on the own, sibling and `--db` copies (a row only in the target's `-wal`; a hot journal next to the target); `test_r11_unresolvable_path_is_blind` (a link loop). |
| F3: RW1 and RW9 survived; RW2 offered | RW1 and RW9 adopted VERBATIM from the reviewer's `make_mutants.py` and killed (RW1 by `test_r11_unreadable_part_is_blind`, RW9 by the second-column and FTS4 `compress=` rules). RW2 recorded EQUIVALENT with its reason (see [Disclosures](#disclosures)); not run. |
| F4: blocking open, no type check, no size limit | Fixed: `O_NONBLOCK`, `S_ISREG` on the opened descriptor, `copy_limit()`. Tests: `test_r11_special_file_part_is_blind_and_never_waits` (a FIFO `-wal` and `-journal`, a link to a FIFO, a directory: BLIND, and the command finishes within 20 s), `test_r11_unreadable_part_is_blind` (mode 0), `test_r11_part_size_limit` (files of known size and a small limit set on the module; no device file is read). |
| F5: a column name that is not UTF-8 fails the run | Fixed: rule `column_name_bytes` (that table CANNOT READ, a second ordinary table read, on every copy source). |
| F6: token-equivalent stale external content passes the integrity check | Documented as an inherent limit of the FTS integrity check (guide, `Limits`); characterisation test. |
| Super-journal note: the tool deleted the file a journal names | Fixed: BLIND before the snapshot is written; `test_r11_super_journal_is_blind_and_deletes_nothing` (the named file exists or not: BLIND, and the file is still there), `test_r11_super_journal_in_a_journal_that_is_not_hot_is_read`, `test_r11_super_journal_checksum_either_char_sign`, `test_r11_super_journal_bad_checksum_is_read` (bad checksum, length 0, a length past the start: read, decoy file kept). |

## RED and GREEN

RED: the tool of revision 10 (commit `8c4a0700`, file sha256 `52b80979709aa745634e17d5562e0a2b5b4f4a7d584cd8d91dc33c69a9af7723`,
selected with `ID_ALLOCATOR`) against the final test file, every test of this round (`-k` on the
new rule names, `Round11Test` and `symlink_`, which also picks up three older tests that pass):
117 test methods on each sqlite version. Logs: `red-tests/red_final_sqlite3461.log` and
`red-tests/red_final_sqlite3531.log` in `/mnt/DATA7TB/claude-tmp/reviews/ida_r7/`.

| | sqlite 3.46.1 | sqlite 3.53.1 |
| --- | --- | --- |
| Result | 117 tests, 100 failures, 1 error, 4 skipped | 117 tests, 108 failures, 1 error |
| Test methods failing | 55 | 59 (the four `contentless_unindexed` cells, skipped on 3.46.1) |

Failing test methods by finding (the same set on both versions apart from `contentless_unindexed`):

| Finding | RED on revision 10 | Passing on revision 10 (controls and test gaps) |
| --- | --- | --- |
| F1 | contentless FTS5 with an ordinary `c_content` (6 shapes x 4 sources), `contentless_delete=1` (4), FTS4 `compress=` (2 x 4), external FTS5 table named `rowid` with a NULL (4), `contentless_unindexed` (4, sqlite 3.53.1) | contentless FTS4 with an ordinary `c_content` (16: revision 10's FTS4 integrity check already stopped them), FTS3 `compress` (8: the option does not exist), external content on a view, second column (8: the RW9 test gap), stored NULLs (12), stored FTS5 table named `rowid` (4) |
| F2 | `symlink_wal_only` and `symlink_hot_journal` on the own, sibling and `--db` copies (6), `test_r11_unresolvable_path_is_blind` | the same two rules on the committed copy (2: a link in a tree is read as a blob) |
| F4 | `test_r11_special_file_part_is_blind_and_never_waits` (FIFO `-wal`, FIFO `-journal`, link to a FIFO, directory), `test_r11_part_size_limit` (2 failures, 1 error) | `test_r11_unreadable_part_is_blind` (the RW1 test gap: revision 10 already made a mode-0 part BLIND) |
| F5 | `column_name_bytes` (4: the whole run was BLIND) | |
| Super-journal | `test_r11_super_journal_is_blind_and_deletes_nothing` (the named file existing or not: it was deleted), `test_r11_super_journal_checksum_either_char_sign` | `..._in_a_journal_that_is_not_hot_is_read`, `..._bad_checksum_is_read` (controls: revision 10 read every journal) |
| F6 | | `test_r11_f6_token_equivalent_stale_content_is_a_documented_limit` (characterisation) |

GREEN: the same selection on revision 11 before the commit, `green-tests/green3_sqlite3461.log`
(116 tests, OK, 4 skipped) and `green-tests/green3_sqlite3531.log` (116 tests, OK), run before
`test_r11_unresolvable_path_is_blind` was added (its own GREEN run was not saved to a log); the
rowid pair and the super-journal record subtests are `green-tests/green_rowid_bad_*` (11 tests, OK
on both). The full suite on the committed head is the GREEN of record
([Final runs](#final-runs-on-the-committed-head)).

## Mutants

`scripts/workable-items/tests/id_allocator_mutants.py` now holds 244 mutants (222 in revision 10).
Six mutants whose site moved in revision 11 are PORTED (suffix `-PORTED11`; `_RETIRED_R11` names
the ones they replace, each removes the same input or the same check on the new code), the
reviewer's RW1 and RW9 are adopted verbatim, and 20 R11-* mutants cover the new code (open without
waiting, type check, the size limit at three points, the copy limit taken from the blob budget,
path resolution and its BLIND, the six super-journal conditions, the sentinel write and its
result, the FTS3/4 and FTS5 shadow column names, rows keyed by rowid, the column-name decode
error). A run of only these 28 mutants against their named tests, before the commit: 28 killed,
0 survived (`/mnt/DATA7TB/claude-tmp/reviews/ida_r7/mut/new_mutants_pre.log`; its last line is an
`rmdir` failure of the runner's own sandbox, which still held a `__pycache__` directory, removed by
hand afterwards). Two changes were considered and not run because they are equivalent: removing the
rollback after the stored-NULL proof, and `realpath` without `strict` (the reasons are in the
mutants file).

## Final runs on the committed head

The runs used commit `b30e5eb6bc80770e60de5832e7ed3117a21b926d` with a clean worktree. They ran one
at a time under `nice -n 10`, after a check of `/proc/loadavg`. The sha256 of the four code files
(`id_allocator.py`, `tests/test_id_allocator.py`, `tests/id_allocator_mutants.py`,
`tests/test_id_allocator_mutation.sh`) was taken before the first run and checked after the last:
all four OK, `verify_rc=0`, and the head was unchanged afterwards. The commit that records these
results changes no code file. The logs, the summary table (`final_runs_summary.tsv`) and the hash
files are in `/mnt/DATA7TB/claude-tmp/reviews/ida_r7/`.

| Run | Started (CET) | Load | Exit | Seconds | Result |
| --- | --- | --- | --- | --- | --- |
| Full suite, sqlite 3.46.1, run A | 2026-12-15 21:24:50 | 2.74 | 0 | 384 | 561 tests OK (skipped=4) |
| Full suite, sqlite 3.46.1, run B | 2026-12-15 21:31:14 | 4.04 | 0 | 373 | 561 tests OK (skipped=4) |
| Full suite, sqlite 3.53.1 | 2026-12-15 21:37:27 | 5.16 | 0 | 387 | 561 tests OK |
| Named mutation run, A | 2026-12-15 21:43:54 | 4.40 | 0 | 1131 | baseline green on 194 tests; killed=244 survived=0 |
| Named mutation run, B | 2026-12-15 22:02:45 | 3.69 | 0 | 1139 | baseline green on 194 tests; killed=244 survived=0 |

The four skips on sqlite 3.46.1 are all `contentless_unindexed` rules, each with the reason "sqlite
3.46.1 is older than 3.48.0, which this rule's table needs". On sqlite 3.53.1 the same rules ran and
passed.

## Disclosures

- **A NULL counts only when proven stored.** An external content table with a real NULL cell is
  CANNOT READ: the proof writes the shadow table, and an external content table does not read it.
  This over-blocks (no id can hide in such a NULL when the integrity check passes); it is the price
  of not trusting a name.
- **The F4 limit ignores `ID_ALLOCATOR_MEMORY_BUDGET`.** A snapshot holds at most four parts at
  once (three, plus the second read of one), so its peak is about four times `MemAvailable // 16`.
- **The super-journal check over-blocks** in three cases that sqlite would read normally:
  - a record whose length is not smaller than the name buffer (`len >= nSuper`), which sqlite
    ignores;
  - a record whose name begins with a 0 byte. This case was found in the self-review after the
    commit. Measured on sqlite 3.46.1 and 3.53.1, such a journal is rolled back as if it named no
    super-journal (`exp/probe_r11_super_nul.txt`);
  - a checksum that matches only one sign of `char`. The tool accepts a match on either sign,
    because sqlite's sum depends on the platform.

  In each case the copy is BLIND although sqlite might have read it. None of these cases can make
  an id look free.
- **F6 is documented, not fixed.**
- **Two expectations were corrected by measurement, before the commit.** FTS3 has no `compress=`
  option (measured on sqlite 3.46.1): the first draft expected the id under the virtual table; it is
  read from `x_content`, where the plain text is. The early RED logs (`red_sqlite3461.log`,
  `red_sqlite3531.log`) still count the two FTS3 `compress` rules as RED on that wrong expectation;
  the final RED below uses the corrected one. A draft design that matched rows by rowid was replaced
  after the probe described above.
- **`contentless_unindexed` needs sqlite 3.48.0.** On this host the system Python has sqlite
  3.46.1, so those rules SKIP with that reason there, and the mutation runner (system Python) does
  not exercise them; they run on sqlite 3.53.1 (Python 3.14.10 from `uv`).
- **The `realpath` BLIND branch** is reached only by a link loop or a race (a target removed between
  the presence check and the resolution); the link loop is tested directly.
- **Two test descriptions are out of date (found after the final runs, left unchanged).** In
  `tests/test_id_allocator.py`, the rule `fts5_shadow` and the contract row `DB08` still say "the
  virtual table is skipped". The comment in `test_r8_db08` makes the same claim. That was true in
  revision 10. In revision 11 the virtual table is read through itself (`virtual_table_rows`).
  The tests still pass for the right reason. Ordinary and shadow tables are read before virtual
  tables, so the id is reported under `x_content`. Only the first table that holds an id is
  reported, so the `assertNotIn` on `:x)` still holds. Changing these strings would change a code
  file after the final runs, so they are left as they are and listed as owed below.
- **RW2 is recorded equivalent by an argument, not a measurement:** a rollback journal holds only
  original page images, so playing back any prefix of a changed journal onto an unchanged database
  file leaves that file as it was; a change to the database file itself is caught by the file's own
  comparison. A change and its exact undo between the two reads (ABA) is the snapshot's general
  limit for every part.

## Owed and UNCONFIRMED

- The independent review of revision 11 (round 2 of the budget that began with revision 10);
  revision 11 is PROVISIONAL.
- The full-mode mutation run (the whole suite against every mutant) is still owed; only the named
  mode ran.
- UNCONFIRMED: that `pragma_table_list` lists every table named `<fts>_content` as `shadow` on every
  sqlite version; measured on 3.46.1 and 3.53.1 only. The tool no longer depends on it.
- UNCONFIRMED: that sqlite versions other than 3.46.1 and 3.53.1 (where the tests ran) read a
  super-journal record exactly as described above.
- Ids split across overflow pages of a large database: UNCONFIRMED (unchanged).
- The F6 limit stays: a stale external text that gives the same tokens as the index is read as it
  is now.
- Correct the descriptions of `fts5_shadow` and `DB08`, and the comment in `test_r8_db08`, so that
  they say the virtual table is read (see Disclosures). These are description changes only. Done in
  revision 12 (review r7 N8).
