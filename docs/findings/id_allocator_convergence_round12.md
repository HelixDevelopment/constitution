# Id allocator: structural round after review r7 of revision 11 (revision 12)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-16 |
| Last modified | 2026-12-16 |
| Status | active (PROVISIONAL: revision 12 is not yet independently reviewed) |
| Tool | `scripts/workable-items/id_allocator.py` (revision 12) |
| Review budget | the budget of 5 rounds that began with revision 10: round 1 (review r6 of revision 10) and round 2 (review r7 of revision 11) returned NO-GO; this is round 3 and, because the same class recurred, a STRUCTURAL round (§11.4.276(E)) |
| Roadmap item | CON-2001 |

## Table of contents

- [What review r7 found](#what-review-r7-found)
- [The class](#the-class)
- [Ground truth (probes)](#ground-truth-probes)
- [Design of revision 12](#design-of-revision-12)
- [Class enumeration](#class-enumeration)
- [Findings of review r7 and their fate](#findings-of-review-r7-and-their-fate)
- [RED and GREEN](#red-and-green)
- [Mutants](#mutants)
- [Final runs on the committed head](#final-runs-on-the-committed-head)
- [Disclosures](#disclosures)
- [Owed and UNCONFIRMED](#owed-and-unconfirmed)

## What review r7 found

Review r7 of revision 11 (reviewer artefacts in `/mnt/DATA7TB/claude-tmp/rv2-ida-out/`) returned
NO-GO. Its critical finding (N1): the stored-NULL proof of revision 11 writes the private snapshot
(`UPDATE main."<name>_content" SET c<k> = '00' WHERE c<k> IS NULL`). A write fires the triggers
the database under inspection defines. A contentless FTS5 table `c` holding an id, next to a decoy
ordinary table `c_content` (a NULL cell) whose `AFTER UPDATE` trigger runs
`INSERT INTO c(c) VALUES ('delete-all')`, or next to a VIEW `c_content` with an `INSTEAD OF UPDATE`
trigger doing the same, was emptied by the proof's own write: the table then returned no NULL, the
proof passed, and the id read as free. Measured by the reviewer on revision 11: `check` said free,
`next` returned the id the database holds and `reserve` reserved it. The other findings: the
super-journal checksum survived two mutants (RR3, RR4: N2); a proof write that fails was taken as a
proof (RR46: N3); two mutants were killed only by a stale test label (RR13, RR47: N4); the
super-journal length boundary had no test (RR2: N5); the text of a vanished copy was not asserted
(RR16: N6); the mutation runner counted any non-zero exit as a kill (N7); and stale descriptions
(N8).

This is the second round in a row in which the same class produced a false "free" from a
full-text table (round 2: a table's NAME was trusted; round 3: the proof's write ran code from the
database). Under §11.4.276(E) this round re-derives the design instead of patching the instance.

## The class

**Any state the tool executes or trusts from inside the database under inspection can make an id
read as free.** The database is input written by anyone. Everything in it that sqlite RUNS when the
tool reads or writes (triggers, view bodies, foreign-key actions, schema expressions, collations,
functions, virtual-table modules) and everything it STORES that the tool would TRUST (names,
catalogue kinds, root pages, indexes, statistics, journal records) is a member. The members are
enumerated one by one in [Class enumeration](#class-enumeration), each with the probe that measured
it on BOTH sqlite builds of this host and the way revision 12 closes it or fails closed.

## Ground truth (probes)

Every probe ran on the system Python 3.14.4 (sqlite 3.46.1) and on Python 3.14.10 from `uv`
(sqlite 3.53.1). The scripts and their logs are in `/mnt/DATA7TB/claude-tmp/reviews/ida_r8/probes/`
(copied from the work directory; usernames replaced by `<U>`; `typeprobe` and `tblnameprobe` were
re-run once their script names were fixed: `logs/typeprobe_rerun.log`,
`logs/tblnameprobe_rerun.log`). The results that decide the design:

- **A trigger cannot be put on a virtual table** (`cannot create triggers on virtual tables`, P1),
  so the FTS `integrity-check` INSERT cannot fire one; an external-content table whose content
  table carries a trigger fires nothing on that INSERT (P6). Only the stored-NULL proof's UPDATE of
  an ordinary or shadow table can run database code.
- **Triggers off** (`SQLITE_DBCONFIG_ENABLE_TRIGGER` false, read back with `getconfig`) stops both
  attacks: the decoy table's `AFTER UPDATE` does not run (P4), and an UPDATE of a view fails with
  `cannot modify x_content because it is a view` (P3). A `BEFORE UPDATE RAISE` on the real shadow
  table aborts the write with triggers on and does not run with triggers off (P2).
- **Foreign-key actions run with triggers off** when `foreign_keys` is on (classprobe5: an
  `ON UPDATE CASCADE` changed the child row with triggers off and `foreign_keys = 1`, not with
  `foreign_keys = 0`), so the connection must also have `foreign_keys` off.
- **`SQLITE_DBCONFIG_DEFENSIVE` forbids the proof's write** on the real shadow table AND on an
  ordinary table that only carries a shadow name (`table x_content may not be modified`,
  `table c_content may not be modified`; defensiveprobe). With it, every full-text table that
  returns a NULL would be CANNOT READ, so DEFENSIVE is not used; triggers and foreign keys are
  turned off instead and the result is cross-checked.
- **A forged trigger schema row**: a `tbl_name` that disagrees with the trigger's SQL, or a type
  changed to `table`, makes sqlite refuse the whole schema (`malformed database schema`, classprobe2
  Q2, tblnameprobe); a type written `TRIGGER` in capitals loads and RUNS (typeprobe), and the stored
  table name may be in any letter case (classprobe2 Q4: `"X_CONTENT"`).
- **A forged covering index** (a partial index whose schema row is rewritten to a full one, planner
  statistics steering the query to it) hides a row from `SELECT *`, also with `NOT INDEXED` on a
  WITHOUT ROWID table; sqlite's per-table integrity check sees it (`wrong # of entries in index`,
  classprobe2 Q1, classprobe3 R7, partialprobe, icprobe2). A table whose ROOT PAGE is pointed at
  another b-tree, or at an empty b-tree with its own page left unused, reads other rows or none,
  and the per-table check says `ok`; only the WHOLE-FILE check sees it (`*** in database main ***`,
  `2nd reference to page N` or `Page N: never used`; classprobe3 R3, icprobe2, partialprobe).
- **The whole-file check also returns per-table and full-text rows** (`unable to validate the
  inverted index for FTS4 table ...` for a contentless FTS4 table, `malformed inverted index ...`
  for a broken external FTS4 table; wholeprobe, 24 fixtures), so only its b-tree row (the one that
  starts with `*** in database `) may make a copy BLIND.
- **The whole-file check RAISES** when schema code names a function or a collation sqlite lacks: a
  CHECK, a VIRTUAL generated column, an index on an expression and a partial-index WHERE that name an
  unknown function (`unknown function: no_such_fn()`), and an index column with an unknown collation
  (`no such collation sequence`) (quickprobe, fnprobe, fnshapes). `PRAGMA quick_check` raises for
  three of these five shapes too, so it is no alternative. A STORED generated column and a column
  (not index) collation that sqlite lacks pass the check and are read (classprobe4 S3, quickprobe).
- **Functions with side effects, and functions whose OUTPUT depends on connection state, are the class** (review r8 F2: `changes()` and `total_changes()` in the body of a view that is the content of a full-text table; revision 13 switches views off on the read connection). Side effects: `load_extension()` is `not authorized` and the
  two-argument `fts3_tokenizer()` is disabled on both builds (classprobe P11); no function is
  registered on the tool's connection.
- **A virtual table whose module is missing** does not make the whole-file check raise: the
  existing rule `unknown_module` (that table CANNOT READ, another table still read) passes on both
  builds with the whole-file check in place.
- **An FTS5 `content='aux.t'` or `content='temp.t'`** reads a MAIN table literally named `aux.t`
  or `temp.t` (classprobe4 S2): no other database is attached or read.
- **A view's computed output is not stored**: an id that exists only as the output of a view (no
  table holds its bytes; control: the file's raw bytes do not hold it) is not read (viewcompute,
  both builds). Documented as a limit.
- **Connection defaults** (both builds): `foreign_keys = 0`, `recursive_triggers = 0`,
  `trusted_schema = 1`, `DEFENSIVE` false, `ENABLE_TRIGGER` true, `ENABLE_VIEW` true (classprobe4
  S5).

## Design of revision 12

The tool still reads only a private snapshot (revision 10), never attaches another database, and
registers no function, collation or module. Before any table is read:

1. **The whole-file b-tree check** (`_structure`, `PRAGMA main.integrity_check`). A row that starts
   with `*** in database ` is page damage: the copy is BLIND ("fails (...)"). A check that cannot
   run is not a pass: the copy is BLIND ("cannot run (...)"). Other rows are the per-table and
   full-text checks, judged table by table below (a contentless FTS4 table stays CANNOT READ, not
   BLIND).
2. **items must be ONE ordinary table** (name matched in any letter case, as sqlite matches it): a
   view, a virtual table or a second kind is BLIND. items must pass its own integrity check, else
   BLIND. (`items.atm_id` as a generated column was already BLIND.)
3. **Every ordinary and shadow table is read only when its own integrity check passes**
   (`_integrity`, the name always quoted: `integrity_check(7)` checks the whole file with at most 7
   errors, `("7")` the table named 7, numprobe). Else that table is CANNOT READ. A catalogue kind the
   tool does not know (sqlite lists `table`, `shadow`, `virtual` and `view` today) is CANNOT READ,
   never skipped.
4. **The stored-NULL proof keeps writing, behind three independent layers:**
   - **L1, an inert connection** (`_make_inert`, `_is_inert`): triggers off
     (`SQLITE_DBCONFIG_ENABLE_TRIGGER`, which also covers a view's `INSTEAD OF` triggers) and
     `foreign_keys` off, both READ BACK at the point of use. A Python without `setconfig` /
     `getconfig` (older than 3.12), or a build that refuses, reads not inert: no proof runs and the
     table is CANNOT READ.
   - **L2, no trigger on the shadow table** (`_shadow_triggers`): any trigger whose table is
     `<name>_content`, the name and the type matched in any letter case, makes the table CANNOT
     READ before anything is written. A trigger row whose table name disagrees with its SQL makes
     sqlite refuse the copy (BLIND). A table name sqlite hands back as `str` is compared as its
     UTF-8 bytes, and a name of any other type is listed (found in self-review: the first draft
     skipped every name that was not `bytes`, so L2 depended on the connection's `text_factory`;
     `test_r12_l2_table_names_of_any_type`).
   - **L3, the rows are unchanged** (`_rows_changed`, the independent cross-check): every row of the
     table read back after the write must be the rows read before with only the NULLs of the proven
     column replaced by ONE value (compared as multisets, no rowid), else CANNOT READ. A write that
     fails proves nothing (CANNOT READ). Everything is rolled back.
5. **The FTS `integrity-check` INSERT** stays: it cannot fire a trigger (sqlite allows none on a
   virtual table) and is rolled back.

Why the proof still writes: the only no-write alternatives measured are DEFENSIVE (forbids the
write, so every full-text table that returns a NULL would be CANNOT READ) and not proving at all
(the same over-block). L1 alone closes both attacks of review r7; L2 and L3 each close them on
their own when L1 is knocked out (tests `test_r12_l2_trigger_on_shadow_table` and
`test_r12_l3_rows_changed_by_the_proof` knock out the other layers by patching the module).

## Class enumeration

Status: CLOSED (the member cannot make an id read as free; tested), FAIL-CLOSED (the member makes
a table CANNOT READ or the copy BLIND; tested), LIMIT (documented, the id is NOT read; guide
`Limits`), or N/A (sqlite refuses the shape). "Both" means sqlite 3.46.1 and 3.53.1. Rules marked
"x4" run on each of the four copy sources (own, sibling, `--db`, committed tree).

| Member | Ground truth (both builds) | Revision 12 | Tests |
| --- | --- | --- | --- |
| Trigger on a decoy ordinary `<x>_content` (`AFTER UPDATE` empties the table) | fires on the proof's UPDATE with triggers on, not off (P4) | FAIL-CLOSED: L1, L2, L3 each | `contentless_fts5_trigger_decoy_table`, `contentless_fts4_trigger_decoy_table` (x4); `test_r12_trigger_decoy_never_issues_a_used_id` (`next`, `check`, `reserve`); `test_r12_l2_*`, `test_r12_l3_*` |
| View `<x>_content` with `INSTEAD OF UPDATE` | runs with triggers on; with triggers off the UPDATE fails (P3) | FAIL-CLOSED: L1 (write fails), L2, L3 | `contentless_fts5_trigger_decoy_view`, `contentless_fts4_trigger_decoy_view` (x4) |
| Trigger on the REAL shadow table (`BEFORE UPDATE RAISE`, any trigger) | aborts the write with triggers on (P2) | FAIL-CLOSED: L2 (CANNOT READ, the id still read from `x_content`) | `stored_fts5_null_raise_trigger`, `stored_fts4_null_raise_trigger` (x4); `test_r12_raise_trigger_reason` |
| Trigger on a virtual table | `cannot create triggers on virtual tables` (P1); the `integrity-check` INSERT fires nothing (P6) | N/A | (sqlite refuses the shape) |
| Trigger schema row forged: other letter case in the table name or in the type | loads and runs (typeprobe, classprobe2 Q4) | FAIL-CLOSED: L2 matches both in any case | `test_r12_l2_trigger_on_shadow_table` |
| Trigger schema row forged: `tbl_name` other than the SQL's table, type `table` | `malformed database schema` (classprobe2 Q2, tblnameprobe) | FAIL-CLOSED: copy BLIND | `test_r12_trigger_on_another_table_name_is_blind` |
| Foreign-key actions (`ON UPDATE CASCADE`) | run with triggers off when `foreign_keys` is on (classprobe5) | FAIL-CLOSED: L1 turns `foreign_keys` off and reads it back; L3 | `test_r12_inert_connection`, `test_r12_proof_refused_when_connection_not_inert` (unit level; see Disclosures) |
| CHECK constraint on the proof's target (refuses `'00'`) | the UPDATE fails (classprobe P13) | FAIL-CLOSED: a failed write proves nothing | `contentless_fts5_decoy_check_proof_fails` (x4) |
| View `<x>_content` with NO trigger | the UPDATE fails (P13) | FAIL-CLOSED | `contentless_fts5_decoy_view_proof_fails` (x4) |
| `UNIQUE ON CONFLICT REPLACE` on a shadow column | the proof's UPDATE fails (`database disk image is malformed`, classprobe3 R8) | FAIL-CLOSED: a failed write proves nothing | covered by the same branch as the two rows above |
| Generated column, VIRTUAL, built-in function | read (classprobe4 S4) | CLOSED: read | `generated_column_other_table` (x4) |
| Generated column, VIRTUAL, function sqlite lacks | whole-file check raises; `SELECT *` raises (fnshapes) | FAIL-CLOSED: copy BLIND (over-block) | `user_function_in_generated_column` (x4) |
| Generated column, STORED, function sqlite lacks | check passes, stored value read (quickprobe) | CLOSED: read | (probe only) |
| Schema code that raises only at run time (a VIRTUAL generated column with `abs()` of the smallest integer, or `json_extract()` of text that is not JSON) | both integrity checks say `ok`; `SELECT` raises `integer overflow` / `malformed JSON` (runtimeerr) | FAIL-CLOSED: the read raises, the copy is BLIND through `read_db`'s read handler (over-block; unchanged since revision 11, now tested) | `runtime_error_in_generated_column` (x4); `test_r12_runtime_error_after_checks_is_blind_with_its_text` |
| `items.atm_id` generated | unchanged since revision 9 | FAIL-CLOSED: BLIND | `items_generated_atm_id` (x4) |
| CHECK naming a function sqlite lacks | whole-file check raises (quickprobe) | FAIL-CLOSED: copy BLIND (over-block) | `user_function_in_check` (x4); `test_r12_btree_check` |
| Index on an expression / partial-index WHERE naming a function sqlite lacks | whole-file check raises (fnshapes) | FAIL-CLOSED: copy BLIND (over-block) | `user_function_in_index_expression`, `user_function_in_partial_index` (x4) |
| Collation sqlite lacks, on a column | check passes, read (classprobe4 S3) | CLOSED: read | `forged_unknown_collation` (x4) |
| Collation sqlite lacks, on an index column | whole-file check raises (quickprobe) | FAIL-CLOSED: copy BLIND (over-block) | `unknown_collation_in_index` (x4) |
| User-defined functions | none registered by the tool; `load_extension()` not authorized, 2-argument `fts3_tokenizer()` disabled (P11) | CLOSED | (probe only) |
| Virtual-table modules | a full-text table is read only when proven (revision 10); any other module, or a module this sqlite lacks, is CANNOT READ | FAIL-CLOSED (unchanged) | `unknown_module`, `rtree_aux`, `fts5vocab` rules (x4) |
| FTS shadow tables (a NAME trusted) | sqlite lists any `<x>_content` as `shadow` (revision 11) | CLOSED (revision 11), and read like any table | `external_fts5_decoy_content_table` (x4, label-independent: N4) |
| Attached or auxiliary databases | never attached; `content='aux.t'` / `'temp.t'` reads a MAIN table of that literal name (classprobe4 S2) | CLOSED | (probe only) |
| Pragmas that execute | the tool runs `integrity_check` (whole file, and per table with the name always quoted: numprobe), `table_list`, `table_xinfo`, `table_info`, `foreign_keys`; no pragma takes a value from the database except a quoted table name | CLOSED | `test_r12_integrity_error_is_cannot_read`, numeric-name pin in `_integrity` |
| Planner statistics + forged covering index | hides a row from `SELECT *`; the per-table check sees it (Q1, R7) | FAIL-CLOSED: that table CANNOT READ; on items BLIND | `forged_covering_index_rowid`, `..._without_rowid`, `..._items` (x4) |
| Root page pointed at another b-tree / an orphan b-tree | per-table check `ok`; only the whole-file check sees it (R3, icprobe2, partialprobe) | FAIL-CLOSED: copy BLIND | `forged_covering_index_shared_page`, `forged_table_root_shared`, `forged_table_root_orphan` (x4); `test_r12_btree_check` |
| Catalogue kinds | `table`, `shadow`, `virtual`, `view` today (P9); the catalogue itself was read with `SELECT ... FROM pragma_table_list`, which the database can shadow (review r8 F1, closed in revision 13: the statement `PRAGMA main.table_list`) | FAIL-CLOSED: an unknown kind is CANNOT READ; the catalogue is no longer trusted from the database | `test_r12_unknown_catalogue_kind_is_cannot_read` |
| items as a view, a virtual table, other letter case | a view's integrity check says `ok`; a name match without NOCASE finds nothing | FAIL-CLOSED: BLIND | `items_is_a_view`, `items_is_a_view_other_case`, `items_is_fts5` (x4) |
| A view's computed output (the id exists only as output) | not stored in the file (viewcompute) | LIMIT: not read | guide `Limits` |
| Journal and super-journal | revision 11 (super-journal BLIND before the snapshot is written) | FAIL-CLOSED; the checksum and length boundary now tested (N2, N5) | `test_r12_super_journal_*`, `test_r11_super_journal_*` |
| `trusted_schema` (default 1) | an external FTS5 table over a view reads the same with it on or off (P14) | revision 13: switched off as well (defence in depth; the view itself is refused) | `test_r13_inert_connection_switches_views_and_schema_functions_off` |
| UTF-16 database | text read back as UTF-8 (classprobe4 S1) | CLOSED: read | `utf16_database` (x4) |

## Findings of review r7 and their fate

| Finding | Fate |
| --- | --- |
| N1 (critical): the proof's write fires database triggers; a contentless table reads as free | Fixed structurally (see [Design](#design-of-revision-12)): L1 inert connection, L2 no trigger on the shadow table, L3 rows unchanged. Rules on every copy source for FTS4 and FTS5: an `AFTER UPDATE` on a decoy table, an `INSTEAD OF UPDATE` on a decoy view, a `BEFORE UPDATE RAISE` on the real shadow table. End to end: `next` does not issue the id the database holds, `check` is not "free", `reserve` takes nothing. The reviewer's proposed one-line fix (triggers off only) was checked against the RAISE case: it proves and reads `x` (`red_raise_fix_no_triggers.log`), so L2 is needed for the reason text, and L3 for a trigger that L1 or L2 would miss. Paired mutants: `R12-inert-call-dropped`, `R12-triggers-left-on`, `R12-shadow-trigger-check-skipped` and the other R12 mutants below. |
| N2: RR3 and RR4 survived (super-journal checksum) | Killed: `test_r12_super_journal_signed_byte_0x80` (a name with the byte 0x80, Cyrillic `р`), `test_r12_super_journal_negative_signed_sum` (a negative signed sum, no 0x80), both with the SIGNED sum: BLIND. |
| N3: RR46 survived (a failed proof write taken as a proof) | Killed: `contentless_fts5_decoy_view_proof_fails`, `contentless_fts5_decoy_check_proof_fails` (x4): CANNOT READ with the stored-NULL reason. |
| N4: RR13 and RR47 killed only by a stale label | RR13 killed by the label-independent rule `external_fts5_decoy_content_table` (a readable external-content table and an ordinary `e_content` holding an id: USED from `e_content`). RR47 only changes the ORDER in which tables are read, so it can only change which table is reported first; it is killed by `test_r8_db08` and the `fts5_shadow` rules, whose descriptions are now correct (N8). See Disclosures. |
| N5: RR2 survived (super-journal length boundary) | Killed: `test_r12_super_journal_length_boundary` (a name that fills the journal up to its 16-byte trailer: BLIND; one byte longer: no record, the row is read). |
| N6: RR16 (vanished copy) | Killed by asserting the text: `test_r12_vanished_copy_is_blind_with_its_text`. |
| N7: the runner counted any non-zero exit as a kill | Fixed: a kill needs `Ran N` with N > 0 and a `FAIL:` or `ERROR:` line, else NO-RUN, which fails the run; a test name that selects no test is BLIND (exit 2) before any mutant runs. Proven by `tests/test_id_allocator_mutation_selftest.sh` (five cases: killed, survived, stale name, no FAIL line, no run): RED on the revision-11 runner (3 of 5 cases fail), GREEN on the new one, and four runner mutants RN1 to RN4 each killed by it (`/mnt/DATA7TB/claude-tmp/reviews/ida_r8/n7/`). Every kill is re-verified under the stricter rule by the named mutation runs below. |
| N8: stale descriptions | Fixed: `fts5_shadow`, `DB08` and the comment in `test_r8_db08` say the virtual table is read; the guide's stored-NULL text; the round-11 record's "Fixed class-wide" claim (now scoped, revision 3 of that record); this index's revisions. |

## RED and GREEN

Every new test was run first against the revision-11 tool (the tip `4e233d51`, copied to the work
directory, sha256 `aefe75ee…f023d8`) with the final test file, on both builds. Logs:
`/mnt/DATA7TB/claude-tmp/reviews/ida_r8/red/` and `green/`.

**Consolidated RED** (`red/red_final_{sys,uv3531}.log`; 28 selectors: the class `Round12Test` and
the 27 new rule keys, each rule on its four copy sources): `Ran 124 tests`, `FAILED (failures=132,
errors=9)`, exit 1, on sqlite 3.46.1 and on 3.53.1 alike (the counts include sub-tests; 69 tests
fail, the same 69 on both builds).

| Group | Tests | Fail or error on revision 11 | Pass on revision 11 |
| --- | --- | --- | --- |
| N1 (trigger and view decoys, RAISE on the shadow table, end to end, L1/L2/L3 units) | 32 | 14 | 18 |
| N2 (super-journal signed checksum) | 2 | 0 | 2 |
| N3 (a failed proof write) | 8 | 0 | 8 |
| N4 (label-independent rule) | 4 | 0 | 4 |
| N5 (super-journal length boundary) | 1 | 0 | 1 |
| N6 (vanished copy text) | 1 | 0 | 1 |
| The class (b-tree, catalogue kinds, per-table integrity, schema code) | 76 | 55 | 21 |

Why tests pass on revision 11:

- **N2 to N6** are mutant-killing tests over behaviour revision 11 already had right; their RED is
  review r7's measurement that the reviewer's mutants (RR2, RR3, RR4, RR13, RR16, RR46) survived
  revision 11's suite, and each is killed by the new tests (see [Mutants](#mutants)).
- **N1**: the `contentless_fts4_trigger_decoy_*` rules (a contentless FTS4 table was already CANNOT
  READ on revision 11, the outcome the rule expects) and the `stored_fts{4,5}_null_raise_trigger`
  rules (already CANNOT READ with the id read from `x_content` on revision 11); the RAISE case's
  reason text is pinned by `test_r12_raise_trigger_reason`, which fails on revision 11 on both
  modules (`red/red_raise_tip.log`). `test_r12_l3_keeps_a_proven_null` is a pin.
- **The class**: pins of behaviour that must not change (`forged_unknown_collation`,
  `generated_column_other_table`, `items_generated_atm_id`, `utf16_database`,
  `test_r12_rules_cover_every_member`, `test_r12_trigger_on_another_table_name_is_blind`) and
  `user_function_in_generated_column`, already BLIND on revision 11 through the `SELECT *` error.
- Three unit tests (`test_r12_btree_check`, `test_r12_inert_connection`,
  `test_r12_proof_refused_when_connection_not_inert`) error on revision 11: the functions they test
  do not exist there.

**L2 self-review hardening** (`test_r12_l2_table_names_of_any_type` with
`test_r12_l2_trigger_on_shadow_table`; `red/l2types_*.log`, `green/l2types_wt_*.log`):

| Tool | sqlite 3.46.1 | sqlite 3.53.1 |
| --- | --- | --- |
| revision 12 before the hardening | FAILED (failures=1): `[] != ['r']` on a `str` connection | the same |
| revision 11 (tip) | FAILED (failures=3, errors=1) | the same |
| revision 12 | Ran 2, OK | Ran 2, OK |

**N7 runner** (`n7/`): the five-case self-test on the revision-11 runner fails 3 of 5 cases
(`red_selftest_on_rev11_runner.log`, `cases: failed=3`, exit 1); on the new runner all five pass
(`green_selftest.log`, `cases: failed=0`). Four runner mutants each fail it:
RN1 (FAIL line not required: case `no-fail`), RN2 (stale-name check dropped: `stale`), RN3 (NO-RUN
not failing: `no-fail`, `no-run`), RN4 (`Ran 0` read as a survivor: `no-run`)
(`runner_mutants_summary.txt`).

**GREEN pre-checks before the commit**: the full suite on sqlite 3.46.1 before the L2 hardening and
the three schema-code rules (`green/green_full_sys_pre2.log`: `Ran 673 tests`, `OK (skipped=4)`,
the four skips the FTS5 `contentless_unindexed` rule that needs sqlite 3.48.0, run on 3.53.1); the
new rules on both builds (`green/green_part6_{sys,uv3531}.log`: `Ran 21`, OK); the full suite on
sqlite 3.53.1 with the final tool (`green/green_full_uv3531_pre3.log`: `Ran 686 tests`, OK, no
skip; the five tests of the M4 fix below came after it). The final GREEN is the two full runs per
build on the committed head ([Final runs](#final-runs-on-the-committed-head)).

**The named mutation pre-run found one survivor** (`pre/mutation_named_pre2.log`, the tree hashed
before and verified after it): `killed=283 survived=1 no-run=0`, the survivor M4 (the `except
sqlite3.Error` handler of `read_db` turned into a silent `return`). Root cause: revision 12's
whole-file check raises for a file that is not a database, so the fixture of
`test_unreadable_db_copy_is_blind` is now BLIND earlier ("cannot run") and no test reached the
handler, although a read that raises after both checks pass still does (probe `runtimeerr`, both
builds: a VIRTUAL generated column whose expression is rewritten to `abs()` of the smallest integer
passes both checks and raises `integer overflow` on `SELECT`). Fixed by the rule
`runtime_error_in_generated_column` (four copy sources) and
`test_r12_runtime_error_after_checks_is_blind_with_its_text` (`check` and `next`, the error text
asserted, the whole-file path excluded), both named for M4 (`red/m4fix_*.log`,
`green/m4fix_rev12_*.log`, driver `red/m4fix_driver.log`):

| Tool (7 tests selected) | sqlite 3.46.1 | sqlite 3.53.1 |
| --- | --- | --- |
| revision 11 (tip) | OK (a pin: revision 11 was BLIND through the same handler) | OK |
| revision 12 with M4 applied | FAILED (failures=10): the four rule cells and the text test, `test_unreadable_db_copy_is_blind` still ok | the same |
| revision 12 | OK | OK |

## Mutants

The mutant file (`tests/id_allocator_mutants.py`) now holds **284 mutants**: the 244 carried from
earlier revisions, the **8 mutants of review r7 adopted verbatim** (RR2, RR3, RR4, RR13, RR16, RR30,
RR46, RR47; each compared byte for byte with the reviewer's mutant file in
`/mnt/DATA7TB/claude-tmp/rv2-ida-out/mutants.A4xfD6p3`, `mut/rr_verbatim_check.txt`), and **32 own
mutants over the new code** (`R12-*`). Every mutant's find text is checked to occur exactly once in
the tool before any mutant runs (`apply_all`; a site that occurs 0 or 2 times is BLIND, exit 2).

| Layer or function | Own mutants (R12) |
| --- | --- |
| L1 inert connection (`_make_inert`, `_is_inert`, its call) | `inert-call-dropped`, `triggers-left-on`, `foreign-keys-left-on`, `inert-ignores-foreign-keys`, `inert-ignores-triggers`, `inert-check-skipped` |
| L2 shadow triggers (`_shadow_triggers`) | `shadow-trigger-check-skipped`, `shadow-trigger-name-case`, `shadow-trigger-str-not-encoded`, `shadow-trigger-odd-name-skipped`, `trigger-type-case` |
| L3 rows unchanged (`_rows_changed`) | `rows-changed-ignored`, `rows-other-cells-unchecked`, `rows-earlier-values-kept`, `rows-one-value-unchecked`, `rows-not-read-again` |
| Per-table integrity (`_integrity`) | `table-integrity-ignored`, `integrity-report-ignored`, `integrity-error-passes` |
| items kind and integrity | `items-kind-unchecked`, `items-name-case`, `items-integrity-unchecked` |
| Catalogue kinds | `unknown-kind-skipped`, `view-kind-unknown`, `shadow-kind-unknown` |
| Whole-file check (`_structure`) | `structure-check-skipped`, `structure-blind-dropped`, `structure-prefix-wrong`, `structure-any-row-blind`, `structure-error-passes`, `structure-str-rows-ignored`, `structure-first-row-only` |

Each mutant names the tests that must kill it; under the N7 rules a kill needs `Ran N` with N > 0
and a `FAIL:` or `ERROR:` line. The pre-run before the commit killed 283 of 284; the survivor M4
(a carried mutant) and its fix are described under [RED and GREEN](#red-and-green); M4 now also
names `runtime_error_in_generated_column` and
`test_r12_runtime_error_after_checks_is_blind_with_its_text`. The outcomes on the committed head
are in [Final runs](#final-runs-on-the-committed-head).
The N7 runner itself has four mutants (RN1 to RN4), each killed by the runner self-test (see
[RED and GREEN](#red-and-green)).

## Final runs on the committed head

Run on `f916b267` by `final_runs.sh` (one run at a time, `nice -n 10`, the 1-minute load at most
25 before each start), 2026-12-16 03:11 to 06:25 CET. Logs and the summary are in
`/mnt/DATA7TB/claude-tmp/reviews/ida_r8/final/`. The working tree was clean before and after, and
the five code and test files hashed before the first run verified after the last one
(`final_tree_verify.txt`: all `OK`, `verify_rc=0`, the head still `f916b267`).

| Run | Result | Exit | Seconds |
| --- | --- | --- | --- |
| Full suite, sqlite 3.46.1, run A | `Ran 691 tests`, `OK (skipped=4)` | 0 | 817 |
| Full suite, sqlite 3.46.1, run B | `Ran 691 tests`, `OK (skipped=4)` | 0 | 844 |
| Full suite, sqlite 3.53.1, run A | `Ran 691 tests`, `OK` | 0 | 972 |
| Full suite, sqlite 3.53.1, run B | `Ran 691 tests`, `OK` | 0 | 1006 |
| Named mutation run A | `test names: 234, each selects at least one test`; `killed=284 survived=0 no-run=0` | 0 | 4028 |
| Named mutation run B | the same | 0 | 3958 |
| Runner self-test | five cases ok, `cases: failed=0` | 0 | 4 |
| Live database read, sqlite 3.46.1 | 666 ids, the same as the sqlite3 CLI read-only; positive and negative needles hold; the original file unchanged; `PASS` | 0 | 1 |
| Live database read, sqlite 3.53.1 | the same; `PASS` | 0 | 0 |

Both 3.46.1 runs skip the same four tests (the FTS5 `contentless_unindexed` rule, which needs
sqlite 3.48.0; it runs on 3.53.1). The two mutation runs give the same verdict for every one of
the 284 mutants. `test names: 234` is the 232 of the pre-run plus the two names added for M4.

**Not matching the earlier runs:** both 3.53.1 suite runs print four `ResourceWarning: unclosed
database` lines (none in the 3.46.1 runs, none in revision 11's final 3.53.1 run). Three appear
while `test_r12_l2_table_names_of_any_type` imports the tool and one during
`test_r5_expansion_budget`: these are the moments the garbage collector freed the connections,
not where they were opened. Which test or which in-process tool call opened them is UNCONFIRMED.
No test result is affected. Finding and closing the connections is owed (see
[Owed](#owed-and-unconfirmed)).

## Disclosures

- **L3 compares multisets, not rows by identity.** No rowid is trusted (an FTS5 table NAMED rowid
  returns one value for `rowid`). A trigger that swaps two rows' other cells while leaving the
  multiset unchanged would pass L3; L1 and L2 each stop such a trigger first (L1: it does not run;
  L2: it is listed on the shadow table).
- **Over-blocks added in revision 12** (each makes something CANNOT READ or BLIND that sqlite could
  read; none can make an id look free): schema code naming a function or a collation sqlite lacks
  makes the whole copy BLIND (the whole-file check cannot run, and a forged root page could sit
  beside such code); any trigger on a shadow table, even a harmless one, makes that table CANNOT
  READ; on a Python older than 3.12 (no `setconfig`) every full-text table that returns a NULL is
  CANNOT READ.
- **The foreign-key member is tested at unit level** (`_make_inert` / `_is_inert` and the knock-out
  of L1), not by an end-to-end cascade fixture; an end-to-end cascade into a full-text table cannot
  be built (a foreign key cannot reference or be declared on a virtual table), and a cascade into an
  ordinary table is caught by L3 when it changes the full-text table's rows.
- **RR47 is label-only by construction**: it reverses the read order, and the read order decides
  only which table is reported first (the first table that holds an id). No outcome differs, so
  only a label assertion can kill it.
- **The b-tree row is recognised by its prefix** `*** in database ` (`_BTREE_ROW`), measured on
  sqlite 3.46.1 and 3.53.1; another sqlite version that words it differently would let a forged
  root page through the whole-file check (the per-table checks still run).
- **The super-journal length boundary (N5) is taken from sqlite's source** (`pager.c`
  `readSuperJournal` rejects `len > szJ - 16`), not measured by playing back such a journal. If a
  build rejected the boundary itself, the tool would over-block (BLIND), never read a journal sqlite
  plays back differently.
- **A view's computed output is not read** (an id that exists only as the output of a view's SQL,
  not stored in any table): LIMIT, both builds.
- **Some new tests pass on revision 11** (controls and pins): see the RED table.
- **Revision 12 left one carried mutant (M4) without a reaching test** until the named mutation
  pre-run found it; the tests added for it pass on revision 11 too (the behaviour is unchanged);
  their RED is M4 applied to revision 12. The over-block it documents (a read that raises after
  both checks makes the whole copy BLIND) is unchanged since revision 11.
- **The reviewer's probe scripts were copied into the work directory** before use (brief); the
  copies ran, the originals were not changed.

## Owed and UNCONFIRMED

- The independent review of revision 12 (round 4 of the budget that began with revision 10);
  revision 12 is PROVISIONAL.
- The full-mode mutation run (the whole suite against every mutant) is still owed; the named mode
  ran.
- The mutation self-test (`tests/test_id_allocator_mutation_selftest.sh`) and the runner are not
  wired into a gate.
- The four `ResourceWarning: unclosed database` lines of the sqlite 3.53.1 suite runs (see
  [Final runs](#final-runs-on-the-committed-head)): find which test or in-process tool call
  leaves a connection open, and close it.
- UNCONFIRMED: every result above on sqlite versions other than 3.46.1 and 3.53.1.
- UNCONFIRMED: the super-journal length boundary by measurement (see Disclosures).
- Ids split across overflow pages of a large database: UNCONFIRMED (unchanged).
- The F6 limit (token-equivalent stale external text) and the view-output limit stay.
- Spotted while updating the findings index (out of this item's scope, §11.4.293; NOT filed: no id
  can be minted until the allocator lands): 13 tracked documents under `docs/findings/` are not
  linked from `docs/findings/README.md`, which says it indexes every document there (for example
  `kimi-token-expired.md`, `tui_glitch_root_cause_measured.md`, `warning-triage.md`). Measured
  2026-12-16 on this branch and on `main` (the same file is present and unindexed on both).
