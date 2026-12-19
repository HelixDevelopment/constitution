# workable-items — §11.4.93 SQLite-SSoT Go binary

**Revision:** 9
**Last modified:** 2026-12-17T01:53:00Z
**Description:** Authoritative source-of-truth registry for every workable item in every consuming project. Bidirectional regen between SQLite DB and Markdown trackers per Constitution §11.4.93.

## Overview

Per Constitution §11.4.93, every consuming project's workable-items
inventory (Issues.md / Fixed.md / Issues_Summary.md / Fixed_Summary.md /
Status.md fleet / CONTINUATION.md §3) is reconstructible from this
DB-backed registry. The DB is the **authoritative** source; all
Markdown / HTML / PDF surfaces are generator output.

Sync drift is mechanically impossible because every regeneration
starts from the DB.

## Layout

| Path | Purpose |
| --- | --- |
| `schema.sql` | DDL — 6 tables: items + item_history + obsolete_details + operator_block_details + firebase_metadata + meta |
| `cmd/workable-items/main.go` | Go binary entrypoint (Phase 2 scaffold) |
| `pkg/itemsdb/` | SQLite access layer (Phase 2 scaffold) |
| `pkg/mdparser/` | Markdown→DB parser (Phase 3 scaffold) |
| `pkg/mdrender/` | DB→Markdown renderer (Phase 4 scaffold) |
| `tests/` | Unit + integration + stress + chaos tests per §11.4.85 |

## Subcommands (implemented)

All subcommands below are implemented and tested against a real SQLite DB
(no mocks). `--db <path>` is required by every subcommand.

```
workable-items sync md-to-db --db <p> [--issues <p>] [--fixed <p>]
                                    # parse Issues.md+Fixed.md → upsert DB
workable-items sync db-to-md --db <p> [--out-issues <p>] [--out-fixed <p>]
                                    # regen MD docs from DB (byte-identical round-trip)
workable-items diff --db <p> [--issues <p>] [--fixed <p>] [--partial-scope] | --db-only
                                    # show DB vs MD divergence (CI gate).
                                    # REFUSES rather than emit a verdict it cannot
                                    # support: with NO Markdown path (BOB-155), and
                                    # when the supplied path(s) do not account for
                                    # every DB item's current_location (BOB-186) —
                                    # e.g. --issues alone while the DB holds Fixed
                                    # rows, which previously reported "in sync"
                                    # having compared none of them.
                                    # --db-only     : DB-internal checks only, reads
                                    #                 no Markdown (verdict says so).
                                    # --partial-scope: compare only the tracker(s)
                                    #                 supplied; the verdict names the
                                    #                 locations it did NOT cover and
                                    #                 never claims a full sync.
workable-items validate --db <p>    # invariant + schema sanity (pre-build gate)
workable-items add <type> <severity> --db <p> --title <T> --description <D> [--id <id>] [--prefix <P>]
                                    # create a new Queued item in Issues; --id
                                    # auto-generated as <PREFIX>-NNN when absent
                                    # (PREFIX defaults to WIT). §11.4.91 floor
                                    # enforced on --description at entry.
workable-items update --id <ID> --db <p> [--title|--severity|--description|--type|--status|--created-by|--assigned-to ...] [--location Issues|Fixed]
                                    # mutate ONLY the explicitly-set fields on an
                                    # existing item; regenerate body_md; append an
                                    # item_history 'Updated' row (§11.4.34). Rejects
                                    # unknown ids, no-field calls, §11.4.91-short desc.
workable-items reopen --id <ID> --db <p> --why <reason> --who <AI|User> --when <ISO> --incident <p> [--location Issues|Fixed]
                                    # set Status=Reopened with the four §11.4.34
                                    # attribution facts (By/On/Reason/Evidence). --why
                                    # drawn from the closed set: test-failed |
                                    # manual-testing-detected | captured-evidence-
                                    # contradicts | end-user-report | cycle-re-
                                    # discovered | design-reconsidered. ALL four
                                    # mandatory (a reopen is a §11.4.7 demotion).
workable-items block --id <ID> --db <p> --details <WHAT> [--why <T>] [--unblock <T>] [--who <T>] [--location Issues|Fixed]
                                    # set Status=Operator-blocked + an
                                    # operator_block_details row (§11.4.21). --details
                                    # (the WHAT) is mandatory and non-empty.
workable-items close <atm-id> --db <p> --status <fixed|implemented|completed|obsolete> --evidence <p>
                                    # atomic Issues→Fixed move (§11.4.19); --evidence
                                    # mandatory (§11.4.5/§11.4.90); records item_history.
workable-items report --db <p> [--by-type|--by-status|--by-severity|--by-assigned|--by-creator|--obsolete-audit]
                                    # read-only grouped tally; --obsolete-audit lists
                                    # Obsolete items + flags missing §11.4.90 details.
workable-items export --db <p> [--out-dir <d>] [--formats|--no-formats] [--out-issues <p>] [--out-fixed <p>]
                                    # regenerate Issues.md + Fixed.md (byte-identical
                                    # round-trip) + Issues_Summary.md (§11.4.12 open-
                                    # only Type×Status tally) + Fixed_Summary.md
                                    # (§11.4.53 closed-only) + §11.4.65 HTML/PDF/DOCX
                                    # siblings via pandoc (--pdf-engine=weasyprint)
                                    # ONLY when the constitution formats-export switch is ON
                                    # (DOCS_EXPORT=1 / docs/context/doc_export.policy
                                    # enabled=1 / --formats); default OFF = Markdown only
                                    # + an honest "formats export disabled" line. Same for
                                    # subtask-export.
                                    # Sibling steps are exec.LookPath-gated: when
                                    # pandoc/weasyprint is absent the .md is still
                                    # written + an honest message printed — NO fake
                                    # sibling is fabricated (§6.J/§11.4.6).
workable-items add|update ... [--reproduction-state S] [--investigation-state S]
                              [state detail flags] --states-updated-by <who>
                                    # §11.4.294 reproduction / investigation records
                                    # (see "Reproduction and investigation states").
workable-items states import --db <p> --tsv <file> --by <who> [--at <RFC3339Z>] [--dry-run]
                                    # apply a canonical states TSV in ONE transaction:
                                    # all-or-nothing, idempotent.
workable-items states freeze --db <p> --by <who> [--at <RFC3339Z>] [--dry-run]
                                    # arm the closure gate ONCE; a second freeze is refused.
workable-items restore-created-at --db <p> --id <ID> --value "YYYY-MM-DD HH:MM:SS"
            --evidence <file> --evidence-sha256 <hex> --reason <text>
            [--evidence-id <ID>] [--location Issues|Fixed] [--representation section|table]
            [--by AI|User] [--dry-run]
                                    # move ONE row's created_at back to a value a
                                    # committed tracker database records (CON-339);
                                    # see "created_at" below.
workable-items mask-account-paths --db <p> [--repo-root <dir>]... [--account <name>] [--apply]
                                    # mask a local account name in every text cell
                                    # (CON-584); without --apply only reports;
                                    # see "mask-account-paths" below.
```

Positional and flag arguments may be given in either order (e.g. both
`add Bug Critical --db x …` and `add --db x … Bug Critical` are accepted).

`add`, `update`, `reopen`, `block`, and `close` all mutate the DB *and*
keep the §11.4.93 byte-identical round-trip intact: they generate / regenerate
/ move the canonical `## <ID> — <title>` item block + its `doc_segments` entry
so a subsequent `sync db-to-md` regenerates a well-formed, re-parseable tracker
(add is a stable fixed point; close round-trips and re-validates; update/reopen/
block regenerate `body_md` with the new status + any §11.4.34/§11.4.21 detail
line embedded in the heading-adjacent meta block).

## Id grammar (CON-456)

One grammar, defined once in `cmd/workable-items/idgrammar.go`, is read by the
renderer, the parser, `add` (and `intake-match`, which mints through `add`),
`validate` and `sync md-to-db`. An id is written in one of the two heading
forms the parser reads:

| Shape | Pattern | Heading | Examples |
| --- | --- | --- | --- |
| canonical | `[A-Z]{3}-[0-9A-Za-z]+` | `## <id> — <title>` | `CON-123`, `CON-14b`, `CON-PENDINGengine` |
| legacy code | `[A-Z][A-Za-z0-9]*` with at most one `-[A-Za-z0-9]+` part | `## <id>. <title>` | `G01`, `GS-2`, `BJ-SOURCE`, `AB-001`, `CATS-001` |

- Every command that writes an item judges the WHOLE item, not only its id,
  before it writes anything: the text `sync db-to-md` would write for the item
  is read back by the parser of the item's tracker (`parseFixed` for Fixed,
  `parseIssues` for Issues), and must be exactly one item segment with the
  same id (an exact match; the `#N` dedup counter is ignored), the same
  representation (section or table), a byte-identical body, the same title,
  type, status, severity, created-by, assigned-to and state records, and for a
  table row the same closure date, round and commit. Any operator text the
  command embeds (a description, the four block values, a reopen reason and
  incident path, evidence, the four obsolete-details values) must also appear
  unchanged in that text; `obsolete-details` also refuses a line break in any
  of its four values, because they are written into one Markdown line. Otherwise the command refuses (exit
  1, nothing written) and names the cause: the id, the title or the text.
  The commands are `add`, `update`, `move`, `block`, `reopen`, `close`,
  `obsolete-details`, `states import` and `repair-bodies`.
- `add` makes these checks before it opens the database, so a refused `add`
  on a new `--db` path creates no file. It refuses an id that does not
  round-trip (a second hyphen such as `CON-PENDING-x2`, a lowercase key,
  digits only, an empty suffix, whitespace inside, dots, `#`, brackets, `§`,
  an em dash, non-ASCII) and a title or description the parser would read
  differently: a `[XX-N]` bracket in a legacy item's title (the parser takes
  the bracket as the id), a `` — `Status` `` suffix in a title (the parser cuts
  the title there), a line in the title or description that reads as a
  heading (`## CON-811 — x` adds an item; `## Notes` detaches the text after
  it), and a description line that reads as one of the item's own metadata
  lines (`**Status:** …`, which the generator rewrites from the columns).
  Outer whitespace around an explicit id, a title, a severity, created-by and
  assigned-to is trimmed. A placeholder id has one hyphen:
  `CON-PENDINGengine`, never `CON-PENDING-x`.
- `sync db-to-md` writes each item's own `**Type:**`, `**Severity:**`,
  `**Created-By:**` and `**Assigned-To:**` lines from the columns (the
  symmetry the Status line and the state records already had), so a column
  changed by a path that did not rewrite the body is no longer reverted by the
  next `md-to-db`. `repair-bodies` stores the same lines in the body.
- `sync md-to-db` parses and judges BOTH documents before it writes, and
  writes both in one transaction: a refusal on the Fixed side, or a failure
  while Fixed is written, leaves the database unchanged. It refuses when a
  stored item would be lost or changed although its text is still in the
  Markdown (the parser reads it as no item, as another id, as a table row, or
  truncated). A heading removed from the Markdown is a real deletion and is
  applied; a real edit of a field is imported.
- `validate` reports every stored item whose rendered text does not read back
  as the item, under the same checks.
- The grammar was not widened. A four-letter key (`CATS-001`) is written in
  the legacy dot form the parser already read.
- Behaviour changes:
  - No engine path reopens a legacy table-row item: `reopen --location
    Issues` is refused (`parseIssues` reads no pipe rows) and `reopen
    --location Fixed` is refused too (the row reads back as `Fixed`, not
    `Reopened`). Main broke the next `db-to-md` in the first case and
    silently reverted the reopen in the second. The real tracker has no table
    rows. A reopen path for table rows (convert the row to a section) is not
    built.
  - `update` of a field a table row cannot carry is refused; titles and
    severities are trimmed.
  - Round 3: `scripts/reporting/report_item.sh` sets a Bug's states with the
    state flags (`--reproduction-state UNREPRODUCED --investigation-state
    not-started --states-updated-by <reporter> --states-updated-at <time>`)
    instead of appending two record lines to the description; the engine
    renders the records. `add` still accepts a description that carries the
    two exact lines that script used to append (`**Reproduction:** none —
    UNREPRODUCED (§11.4.292)` and `**Investigation:** not-started
    (§11.4.294)`): each line, when it is a whole line, occurs once and no
    state flag sets its block, is read as the state it names and replaced by
    the canonical record line. No other record text in a description is read
    as a state; it is refused as before.
  - A tracker that already holds a Bug minted by an older engine with those
    two lines as description text (stored state `UNSET`, body line
    `**Reproduction:** none — UNREPRODUCED (§11.4.292)`) is reported by
    `validate` (malformed record) and `sync md-to-db` refuses the unchanged
    Markdown (nothing written) because the record would change the stored
    state; `update` refuses the item too (malformed record in the body). The
    main engine instead set the state to `UNREPRODUCED` silently on the next
    `md-to-db`. The repair is one Markdown edit: delete ` (§11.4.292)` from
    that line, then `sync md-to-db` imports the state and `validate` is clean
    (measured in `docs/qa/engine_idgrammar_2026_11_17/r3/`). The real tracker
    holds no such item.
  - Round 3: `add --prefix` refuses, before it allocates, when an existing id
    with that prefix has a number that does not fit a 64-bit counter or is the
    largest one (`CON-9223372036854775807`); the next id would not exist.
    Main allocated `CON--9223372036854775808`, which no parser reads. Use an
    explicit `--id` in that tracker.
  - Round 3: `sync md-to-db` keeps the stored `operator_block_details` row of
    an Operator-blocked item whose block text in the Markdown (the
    `**Operator-Block-Details:**` block and `**Unblock-Choices:**`) is
    unchanged since the row was stored, instead of re-splitting the line on
    the words `WHAT:` / `WHY:` / `UNBLOCK:` / `WHO:`. On the real tracker the
    re-split grew CON-263's UNBLOCK from 220 to 695 characters on the first
    cycle. An edited block is re-derived as before.
- Known limits, not changed here: `sync md-to-db` re-derives the description
  column from the Markdown (on the real tracker it changes 279 of 491 items
  on the first round trip and none on the second); `md-to-db` does not carry
  `parent_atm_id`, `destination`, `logic_group` or `session_ref` (on the real
  tracker 17 sub-tasks of CON-033 lose their parent link on the first round
  trip, before and after this change; later round trips have nothing left to
  lose); this is tracked as CON-396. A sub-task
  child of a canonical parent (`ATM-025-001`, `subtaskAddCmd`, not reachable
  from the command line) does not round-trip, and `validate` reports it.

## mask-account-paths (CON-584)

A local operator account name that reached tracker cells is removed by this verb;
it walks every table from the schema, so a new column is covered without an edit.

- `--db` must name an existing regular file; a missing path is refused, never created.
- `--repo-root` (repeatable) must be an absolute path other than `/`, without
  control characters; its existence is not checked. A path under it becomes
  repo-relative only where the root begins a path (start of a value or after a
  delimiter); inside `file://...`, another path or a sibling directory name it is
  left alone and only the account name becomes `USER`.
- The root also stays where the rest would read differently on its own: it starts
  with one of `~ # - $ ! : + * ? % ^`, or its first part is only dots. With nested
  roots the longest one decides, whatever the argument order.
- `--account` defaults to `$HELIX_LOCAL_USER`, else the running OS account. Names
  too common to tell apart from ordinary text, names that are part of `USER` and
  names with control characters or invalid UTF-8 are refused, as is a `--db`
  path holding `?`.
- Without `--apply` the file is opened read-only; every changed line is listed
  old -> new with the account name shown as `<U>`.
- With `--apply` each affected item gets one `Updated` history row (it names the
  columns and the rewritten `item_history` row ids, never the old value),
  `items.last_modified` of each affected item moves (and `meta.last_modified` of a masked `meta` row, only that row). Inside the same transaction every record is rebuilt from its declared columns and every index from its table (`UPDATE t SET c=c`, `REINDEX`; a database with a trigger is refused), so a record field that no declared column reads cannot be copied into the rebuilt file. The file is then `VACUUM`ed
  (always, also when no cell needed a rewrite: a freed page can hold the name, and whether a
  search could see it depends on the page layout) and checkpointed (`PRAGMA wal_checkpoint(TRUNCATE)`): the tracker runs in WAL mode, and while
  another connection holds the database open a close cannot checkpoint, so the rebuild could stay in the `-wal`
  while the main file, the only file git stores, kept every old page. If the checkpoint cannot complete the verb exits 4 and names the other connection.
  Then four checks run, in this order: the decoded content
  (every column of `sqlite_master`, every cell of every table, blobs also as UTF-16), the raw bytes of the
  file, `-wal` and `-journal`, and a b-tree gate that reads the pages of the main file itself (each b-tree from every root page the schema lists, every cell
  payload reassembled across its overflow chain and searched whole, so undeclared record fields and index keys are read, and the unused bytes of every b-tree, overflow and free-list page it reads (pointer-map pages and the lock-byte page are skipped by number, as SQLite places them); a page no tree reaches, or a free page, is refused). Every search folds Unicode case (simple folding as Go's `(?i)` does it; a multi-character fold such as `ß` to `SS` is not applied) and looks for the name as UTF-8 and as
  UTF-16 in both byte orders at EITHER byte offset (a name in a blob or a page need not be 2-byte aligned).
  Every stage after the commit answers exit 4 when it fails or finds the name (one error site); exit 1 is only for a run that wrote nothing.
  The success line is printed only when all of them found nothing. It says what was searched; it does not claim that no structure nobody listed holds the name.
  The raw search needs the name contiguous in the file, so a name a b-tree splits across two non-adjacent pages is found by the
  decoded check and by the b-tree gate only (tested with blobs of both byte orders and with odd and even offsets).
  A TEXT cell whose bytes hold the name in UTF-16 is refused on the dry run too, like a blob.
- A table without an `atm_id` column (`meta`, `group_paths`, a custom table) and
  a row whose `atm_id` is empty get no history row.
- The reproduction and investigation `*_updated_at` / `*_updated_by` stamps do not
  move: they are part of the body record lines and this verb rewrites text, not
  state.
- With `--apply` the file must be a tracker database (an `items` table with the
  columns `atm_id`, `type`, `status`, `title`); any other file is refused before
  it is opened for writing, so the tracker schema is never created inside it.
  A dry run accepts any SQLite file for the plan. It never opens the real file through SQLite, and it
  never writes beside it: it copies the file (and its `-wal`) byte for byte into a private `0700` directory
  `mask-dry-*` under `$HELIX_MASK_SCRATCH` (default: the system temp directory), after checking that the
  volume has three times the file's size plus 64 MiB free, plans on that copy, and for a tracker schema runs
  the WHOLE `--apply` path on it (migrations, the write transaction, VACUUM, checkpoint, decoded check, raw
  search, b-tree gate), then deletes the copy. So the dry run and `--apply` run the same code and give the
  same exit (1 or 4) for a name that no cell rewrite removes; a stored generated column that is stale in ANY row
  (written or not) is refused on both; an unmigrated tracker is migrated on the copy by the dry run and on the
  file by `--apply`, and both succeed. What a dry run does NOT see: a lock another process holds on the real
  file (taking it would mean opening the file for writing; `--apply` then says "database is locked"), and
  anything that changes between the dry run and `--apply`. A copy that cannot be made (no room, no scratch
  directory, a copy error, the file or its `-wal` changed while it was copied, the copy not deletable) ends with
  exit 5 and "dry run NOT simulated": only the plan was made, never the same answer as a finished simulation.
  A hot rollback journal next to the file is named in the refusal (exit 1) and nothing is copied. SIGINT and
  SIGTERM remove the copy; SIGKILL cannot, so a `mask-dry-*` directory (0700, holding a copy of the data) may
  stay under the scratch directory and is the operator's to delete. The file's bytes, size and modification time
  and the directory around it were compared before and after (rollback-journal and WAL databases larger
  than SQLite's default page cache, also with SIGINT and SIGKILL in the middle of the simulation) in
  `TestMaskS5DryRunLeavesOriginalIdentical` and `TestMaskS5InterruptedDryRun`; reading the file can still move its
  access time, which is not compared.
- A column declared `DATE`, `DATETIME` or `TIMESTAMP` is read as text like any other
  (every column is read through an expression), so a dry run and `--apply` see the
  same cells. A relative `--db` is made absolute even when `PWD` is unset.
- The plan that is written is read INSIDE the write transaction, which takes the
  write lock at BEGIN (`_txlock=immediate`), after the migrations ran on their own
  handle: an edit committed between the first (report-only) read and the write is
  kept, a name added in that window is masked, and rowids moved by a migration are
  never reused from an older read.
- The verb REFUSES a database it cannot fully analyse (exit 1, file untouched,
  also on a dry run, the message names each feature): a text encoding other than
  UTF-8; any trigger; any view the tracker schema does not itself declare (the
  tracker's own `test_diary_summary` view is allowed, because the real tracker
  has it); any virtual table (full-text included, contentless too) and any table
  SQLite classes as a shadow table; any `WITHOUT ROWID` table; any table with a
  foreign key (an action can change a cell the verb never named); any
  expression index or partial index (its keys can hold a value no cell holds); a database
  whose `PRAGMA integrity_check` does not report exactly one row `ok` (an index inconsistent with its
  table can keep a key that holds the name, and `VACUUM` copies it; the check compares every index
  with its table, which `quick_check` does not; the tracker's plain column indexes are accepted
  because, in a database that passes it, their keys repeat cell values); a blob that holds the name
  in UTF-8 or in UTF-16 (either order, either offset), on a dry run too; an
  `item_history` table with columns other than the ten the audit row writes; a
  connection without immediate foreign keys; a cell whose `atm_id` names no item.
  The list is what the verb was written and tested to refuse; it does not claim
  that no other SQLite feature can hide a copy of the name (a feature nobody
  listed is not claimed to be handled), and the verb does not try to reason
  about the ones it enumerated.
- Each cell is written with `UPDATE OR ABORT` (a table's `ON CONFLICT REPLACE`
  never deletes another row to make room) and read back. The final-state check
  is independent of the writes: before the first write a snapshot holds, for
  EVERY cell of every table (the `sqlite_*` tables and STORED generated columns included; VIRTUAL generated columns hold nothing in the file and are not; before any masking the records are rebuilt once and a stored generated value that changes is refused as stale, so only values the plan itself changes are expected to move), a hash of its
  storage class and exact bytes (`hex()`, because `quote()` stops at a NUL byte;
  a REAL also adds its IEEE bits, because SQLite prints `-0.0` as `0.0`), and
  the expected final value of every cell is computed from that snapshot and the
  plan alone: the original value, except the planned cells (their masked text),
  the stamped `items.last_modified` cells and a masked `meta` row's
  `last_modified` (the stamp), each audit row (all ten columns) and the
  `item_history` row of `sqlite_sequence` (the last audit id). After the last
  write (cells, stamps and audit rows) a second snapshot must equal the expected
  one, cell by cell: the planned cells and stamps are compared for their final
  value, not excluded. A cell deleted, added or different, a changed schema or
  table list, refuses the run and rolls everything back. The refusal names the
  table, row id and column, never a value. The stamp time is read once from
  SQLite and written as a value; the audit row's id is decided in Go.
- `VACUUM` rebuilds the file and may renumber the implicit rowids of a table
  without an `INTEGER PRIMARY KEY` (rows `1,3` become `1,2`); no engine code keys
  by such a rowid, and the values do not change.
- The `validate` checks run inside the writing transaction before and after the
  rewrite; if anything new would be reported (for example an evidence path below a
  directory named after the account), nothing is written and the run exits 1.

Exit: `0` done or dry run; `1` refused, the rewrite wrote nothing; `5` (dry run only) not simulated, only the plan was made; `4` the rewrite
is committed or was not needed, but the file may still hold the name.

### How `bin/.source.sha256` is computed

The tracked binaries are built with
`GOEXPERIMENT=nodwarf5 GOPROXY=off go build -trimpath -buildvcs=false -ldflags=-buildid= -o bin/workable-items ./cmd/workable-items`
(two builds give one hash; the binary holds no account name). `bin/.source.sha256`
is the hash of the sources they were built from, one hex line:

```
cd scripts/workable-items && find . -type f \( -name '*.go' -o -name go.mod -o -name go.sum \) \
  -not -path './bin/*' | LC_ALL=en_US.UTF-8 sort | xargs sha256sum | sha256sum | cut -d' ' -f1
```

The sort order is locale dependent: the formula needs the `en_US.UTF-8` locale
(`LC_ALL=C` gives another value). The file must be re-recorded with every source
change; the formula reproduces the value recorded at the previous commit.

## created_at (CON-339)

`items.created_at` is the time an item was created. It is written once, when the
row of a new item is inserted (`add`, or `sync md-to-db` for an id the database
does not hold), and no other command changes it except `restore-created-at`.

Before the CON-339 fix two commands lost it: `close` deleted the Issues row and
inserted the Fixed row without the column, and `sync md-to-db` deleted every row of
a document and inserted them again the same way; in both cases the column default
`datetime('now')` stamped the close or sync time over the real one. Now `close`
reads the value before the delete and inserts it again, and `sync md-to-db` takes
one snapshot of every row's value inside its one transaction, before the delete, and inserts each row
with its own value (an item that moved between Issues.md and Fixed.md gets the
earliest value recorded for that id). An item new to the database still gets the
column default. `TestCON339_CreatedAtPreservedByEveryMutatingCommand` runs
every command that writes `items` on a real database and checks that created_at
did not change and that the expected history rows were written (or, for a command
that writes none, that none were); `TestCON339_CommandEnumerationGuard` fails when
the dispatch in `main()` names a subcommand the test does not classify, and
`TestCON339_ItemsWriteSitesCarryCreatedAt` fails on a new `REPLACE INTO items`, an
`INSERT INTO items` without created_at outside the new-item paths, or a
`DELETE FROM items` outside the two functions that re-insert the value.

`restore-created-at` repairs a row the defect already rewrote. It changes one row
and only to an earlier value that evidence records:

- the evidence is a separate SQLite file (normally `git show <commit>:<db path>`
  extracted to a file), named with its sha256; it is opened read-only and
  immutable, so it is never modified; a file with a non-empty `-wal` or `-journal`
  sidecar, the live database itself, or a file whose sha256 differs is refused;
- the evidence must hold the item (`--evidence-id` when a landing re-minted the
  id) with the same type and title, and record the value either as its
  `items.created_at` or as the time of its `Opened` history row;
- the value must not be later than the item's first history row in the live
  database, and not later than the value it replaces;
- the value must not be earlier than the tracker's first well-formed history row
  by more than 60 seconds (`VALUE-BEFORE-TRACKER`; the slack covers `add`
  writing the items row and the Opened row with two clock reads);
- the row is selected by id, narrowed by `--location` / `--representation` when
  the item has more than one row; an item with two matching rows is refused.

A restore updates the row (compare-and-set on the old value) and writes one
`Updated` history row whose reason records the old value, the new value, the
evidence sha256, which row attested the value and the operator's reason, in one
transaction. A second run with the same value prints `already` and writes
nothing; `--dry-run` runs every check and writes nothing. Every refusal prints
`restore-created-at: refused [CODE]: ...` and exits 1 (codes: USAGE, VALUE-FORMAT,
EVIDENCE-SHA256, DB-MISSING, EVIDENCE-UNRESOLVED, EVIDENCE-NOT-FILE,
EVIDENCE-IS-LIVE-DB, EVIDENCE-WAL, DB-UNREADABLE, ITEM-NOT-FOUND, ITEM-AMBIGUOUS,
EVIDENCE-NOT-DB, EVIDENCE-ITEM-MISSING, EVIDENCE-ITEM-MISMATCH,
EVIDENCE-DOES-NOT-ATTEST, HISTORY-UNREADABLE, NO-HISTORY, VALUE-AFTER-FIRST-EVENT,
VALUE-BEFORE-TRACKER, CURRENT-UNREADABLE, VALUE-LATER-THAN-CURRENT,
CONCURRENT-CHANGE, WRITE; 23 codes). `--dry-run` opens the live database like a
real run and needs write access to it; a read-only database is refused as
DB-UNREADABLE.

Limits: the engine cannot prove that the evidence file is the committed database
it claims to be; the audit row records its sha256 so a reviewer can compare it with
`git show <commit>:<path> | sha256sum`. A hand-built evidence file that records an
earlier value inside the tracker's lifetime passes; reading the evidence from a
git blob is a tracked follow-up. The package's static guard checks that every
`INSERT INTO items` names created_at as a column, not the value it inserts; the
value is covered by the close and md-to-db behaviour tests. The restore of CON-243 and CON-308 is a
data plan, `docs/qa/engine_created_at_2026_11_13/restore_plan.tsv`, applied with
`apply_restore_plan.sh` from the same directory.

## Reproduction and investigation states (schema v8, §11.4.294)

Every item carries two closed-vocabulary state fields (§11.4.294(A)). The `items`
columns are authoritative; the item body carries one single-line record per field
(the human-readable mirror and the carrier of the details). Both default to
`UNSET`; a pre-v8 database is migrated losslessly the first time the binary opens
it (the columns and the `repro_gate_exemptions` table are added, nothing is
backfilled, so every existing item is `UNSET`).

| Column | Closed vocabulary (exactly these six values) |
| --- | --- |
| `reproduction_state` | `UNSET` · `UNREPRODUCED` · `reproduced-live` · `reproduced-host-fixture` · `not-reproducible-with-evidence` · `blocked-no-device-with-recorded-blocker` |
| `investigation_state` | `UNSET` · `not-started` · `in-progress` · `root-cause-found-with-evidence` · `root-cause-unconfirmed` · `closed-no-defect` |

`UNSET` means never assessed (permanent and correct for a non-defect item);
`UNREPRODUCED` means assessed and no capture of the symptom exists. The two are
different facts and no output merges them.

**One spelling of every state.** The sixth reproduction value is stored, rendered
(body line, `Issues_Summary` / `Fixed_Summary` cell), written into the `Updated`
history reason and printed by every message in its long form
`blocked-no-device-with-recorded-blocker`, which is the §11.4.292(B) spelling.
The short `blocked-no-device` is an INPUT ALIAS only: it is accepted as the value
of `--reproduction-state` and as a `reproduction_state` cell of a `states import`
TSV, and is normalised to the long form before anything is stored. It is never
stored and never rendered, and a `**Reproduction:**` body line that starts with it
is not a state: `validate`, `diff`, `update` and `states import` report it
(`head "blocked-no-device" is not a canonical Markdown result token`). Any other
spelling is refused with the closed set listed.

### Body records (database to Markdown and back, byte-identical)

```
**Reproduction:** <result> — <REPRODUCED|UNREPRODUCED> [— surface <live-target|host-only>] [— evidence `<path>`]
    [— red-command `<cmd>`] [— green-command `<cmd>`] [— env `<id>`] [— signature `<text>`]
    [— blocker `<text>`] [— updated <RFC3339Z>] [— by `<who>`]            (ONE physical line)
**Investigation:** <state> [— root-cause `<text>`] [— evidence `<path>`] [— updated <RFC3339Z>] [— by `<who>`]
```

`<result>` is the reproduction state, or `none` for `UNREPRODUCED` (§11.4.292(C));
`UNSET` writes no line. The label `REPRODUCED` / `UNREPRODUCED` is never stored: it
is computed from the record (a `reproduced-live` or `reproduced-host-fixture`
record is `REPRODUCED` only with surface, evidence, red-command, env and signature
present, and a host fixture only on a `host-only` surface) and a hand-edited label
that disagrees with the record is a parse problem. Free-text values are CommonMark
code spans; a line whose remainder does not start with a closed-set head is legacy
prose and is neither interpreted nor rewritten. `Issues_Summary.md` and
`Fixed_Summary.md` carry two trailing columns, Reproduction and Investigation.
`validate` and `diff` report a column that disagrees with its body record
(column-to-body desync), a malformed record and a pipe-table row that carries a
state (a table row cannot hold a record).

### Setting states

```
workable-items update --id WIT-123 --db tracker.db \
    --reproduction-state reproduced-live --reproduction-surface live-target \
    --reproduction-evidence qa-results/wit123/red.txt \
    --reproduction-red-cmd 'bash tests/red.sh --board D2' --reproduction-env 'D2 serial 998fd' \
    --reproduction-signature 'count=0' \
    --investigation-state in-progress --states-updated-by conductor
workable-items update --id WIT-124 --db tracker.db --reproduction-state blocked-no-device \
    --reproduction-blocker 'needs: D2 board; missing: HDMI capture rig' --states-updated-by conductor
    # the alias is accepted on input; the stored value, the body line and the
    # history reason read blocked-no-device-with-recorded-blocker
```

`add` takes the same flags. Any state flag needs `--states-updated-by` (attribution,
§11.4.34); `--states-updated-at` defaults to now. A block whose content changes is
stamped with `updated` / `by` and the change appends an `Updated` history event in
the same transaction (`reproduction <old> -> <new>` or `investigation <old> -> <new>`).
Setting a state to `UNSET` clears that block's details. Record invariants checked on
every write: `reproduced-live`, `reproduced-host-fixture` and
`not-reproducible-with-evidence` need an evidence path that exists;
`blocked-no-device-with-recorded-blocker` needs a blocker text;
`root-cause-found-with-evidence` needs a root-cause text and an evidence path that
exists; `closed-no-defect` needs an evidence path that exists; details need a state
other than `UNSET`.

### `states import` (bulk, all-or-nothing, idempotent)

```
workable-items states import --db tracker.db --tsv states.tsv --by conductor [--at 2026-11-04T10:00:00Z] [--dry-run]
```

The TSV header is exactly (tab separated, no quoting, one item per line)
`atm_id location reproduction_state reproduction_surface reproduction_evidence
reproduction_red_cmd reproduction_green_cmd reproduction_env reproduction_signature
reproduction_blocker investigation_state investigation_root_cause
investigation_evidence`; `location` is `Issues`, `Fixed` or empty (empty is
refused when the id exists in both). Per block, a non-empty state cell REPLACES that
record with exactly the row's values (write `UNSET` to clear it); an empty state cell
leaves the block as stored and its detail cells must then be empty too. Every row is
checked before anything is written (unknown or ambiguous item, pipe-table row,
closed sets and the alias, formats, evidence resolution, a malformed record already
in the body, the closure invariants below); one bad row writes nothing. A row equal
to the stored record is a no-op, so a re-run changes nothing and re-stamps nothing.
`--dry-run` checks every row and writes nothing.

### Closure gate (§11.4.294(D)), armed once by `states freeze`

| Check | Armed | Rule |
| --- | --- | --- |
| C1 | always | an item closed `Fixed` / `Implemented` / `Completed` that carries a reproduction record must be labelled `REPRODUCED`; an `UNREPRODUCED` item (including `blocked-no-device-with-recorded-blocker` and `not-reproducible-with-evidence`) stays PROVISIONAL-DONE (`Ready for testing` / `In testing`) and is refused a VERIFIED closure by `close`, `move` and `update --status` |
| C2 | after `states freeze` | a `Bug` closed `Fixed` / `Implemented` / `Completed` must carry a reproduction record (`UNSET` is the never-reproduced case); refused up front by `close`, `move` and `update --status`, reported by `validate` |
| C3 | after `states freeze` | a defect item closed `Obsolete` must carry one of the four results, unless its §11.4.90 reason is a non-defect one (`duplicate-of`, `superseded-by-design-change`, `superseded-by-later-mandate`, `feature-removed`, `unsupported-topology`); reason `not-reproducible` requires `not-reproducible-with-evidence`; reported by `validate` (a close to `obsolete` is not refused up front: its §11.4.90 reason is recorded after the close) |

`states freeze --db <p> --by <who>` records the gate as armed (`meta`
`repro_gate_armed_at` / `repro_gate_armed_by`) and writes a `repro_gate_exemptions`
row for every item that was already closed and would fail C2 / C3 today, so only
later closures are checked. `--dry-run` prints how many items would be exempted and
how many unconditional (C1) problems stay reported. A second freeze is refused.
Until `states freeze` has run against a database, only C1 and the record invariants
are active.

### Path anchoring: flags vs. stored values (CON-696)

The engine distinguishes two classes of path, and they deliberately do NOT share
an anchor:

- **CLI flag values** (`--db`, `--out-dir`, `--out-issues`, `--out-fixed`) are
  typed by a human at a shell and resolve **relative to the invoking shell's
  `$PWD`** — that is what makes
  `go run -C <tool-dir> ./cmd/workable-items --db docs/workable_items.db`
  write into the caller's tree rather than the tool's own source tree (HXC-201).
- **Values stored in the database** (`item_history.evidence_path`,
  `items.reproduction_evidence`, `items.investigation_evidence`,
  `group_paths.path_glob`) are **repo-root-relative** and resolve against the
  **database's own root**, derived from the database's location: the parent of
  the directory holding the database when that directory is named `docs` (the
  documented `<root>/docs/workable_items.db` layout), otherwise the database's
  own directory. An **absolute** stored path is used as-is.

So a stored path is written relative to the repository root and is read the same
way, from any working directory: `validate` returns the SAME verdict whether it
is invoked from the repository root, from a subdirectory, from an unrelated
directory, or with a relative `--db`. CON-696 fixed this — the anchoring used to
follow the reader's `$PWD`, so the same database and the same binary reported
`OK — 616 items` from the repository root and 173 fabricated violations from
`/tmp`, a §11.4.201(1) false-positive refusal that also buried any genuine
finding.

A consumer whose database lives outside the `<root>/docs/` layout declares its
root explicitly with `WORKABLE_ITEMS_EVIDENCE_ROOT` (an absolute directory).
When neither the override nor a decidable root is available (an in-memory or
empty `--db`), resolution falls back to the invoking shell's `$PWD` — the
previous behaviour, never worse.

### Honest boundaries

- The engine checks that an evidence path EXISTS when a state is written or
  validated; it does not record or re-verify a sha256 of the evidence file, and it
  does not demote a state whose evidence later disappears (clause (C) asks for both;
  `validate` reports the unresolved path, nothing is demoted automatically).
- The lifecycle transitions that need a commit or a status outside the tracker (a
  fix commit needing a reproduction, the regression reopen of clause (F), the
  external-tracker mirror of clause (I)) are consumer work (the deferred gates
  `OWED-GATE-177`, `OWED-GATE-178` and `OWED-GATE-179`), not engine features.
- A rehearsal of `states freeze --dry-run` on a copy of a consumer database exists
  (2026-11-03, 66 closed items would be exempted, 0 unconditional problems); the
  behaviour of this binary on a real consumer database is UNCONFIRMED until the
  consumer runs it.

## Anti-bluff coverage (mandatory per §11.4.93 + §11.4.85)

| Layer | Test |
| --- | --- |
| Unit | every CRUD operation + every schema invariant + closed-set validators |
| Integration | full MD→DB→MD round-trip byte-identical (modulo whitespace tolerance) |
| Stress per §11.4.85 | 1000-row insert; 10 concurrent writers; sustained read throughput |
| Chaos per §11.4.85 | mid-write SIGKILL; corrupt-DB recovery; disk-full; FD exhaustion |
| Paired §1.1 mutation | strip CRUD function → unit test FAILs |
| Paired mutation, states | `python3 -I mutation/states_mutation_runner.py` (run from this directory) applies 19 mutants to the state code (closed sets, round trip, desync detector, closure gate, import, migration) and requires every one to be killed by a named `^TestStates` / `^TestStatesCLI` test; the unmutated control must pass |
| HelixQA Challenge | `CME-WORKABLE-ITEMS-001` exercises end-to-end DB→MD→DB→MD |

## 6-phase migration per §11.4.93 (consuming-project work)

1. **Phase 1** — Issues entry `§LA` filed, scope-locked.
2. **Phase 2** — Go binary scaffold + DDL committed (this PWU).
3. **Phase 3** — `sync md-to-db` lands + captures initial migration.
4. **Phase 4** — `sync db-to-md` lands + byte-identical round-trip CI gate.
5. **Phase 5** — Existing bash generators (`generate_issues_summary.sh` etc.)
   become Go-binary shims.
6. **Phase 6** — Legacy text-direct edits prohibited (pre-commit hook).

## Composes with constitution anchors

§11.4 / §11.4.12 / §11.4.15 / §11.4.16 / §11.4.17 / §11.4.19 /
§11.4.21 / §11.4.27 / §11.4.30 / §11.4.33 / §11.4.34 / §11.4.42 /
§11.4.43 / §11.4.44 / §11.4.45 / §11.4.50 / §11.4.52 / §11.4.53 /
§11.4.54 / §11.4.55 / §11.4.56 / §11.4.57 / §11.4.58 / §11.4.60 /
§11.4.65 / §11.4.74 / §11.4.77 / §11.4.83 / §11.4.85 / §11.4.86 /
§11.4.87 / §11.4.89 / §11.4.90 / §11.4.91 / §11.4.92 /
§11.4.292 / §11.4.294.

## Canonical authority

[`../../Constitution.md`](../../Constitution.md) §11.4.93.
