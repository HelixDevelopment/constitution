# Local account name masking — structural replacement

**Revision:** 12
**Last modified:** 2026-12-19T14:30:00Z

## Class

Reviews of the earlier vehicle kept finding members of the same classes, so the classes were removed
instead of patched.

| Class found by review | What replaced it |
| --- | --- |
| A list of path forms; each round found another separator encoding | one rule on the name itself, plus one truncated-name rule |
| The tool also wrote files and databases (special files, sidecars) | the shipped tool is read-only |
| Output echoed the name or pieces of it | one redaction of every output line; content is never printed |
| Worktree scanned instead of what is committed | the git index, or `--rev` |
| Exclusions by glob, a changed excluded file unnoticed | exact paths, pinned by hash; a stale row fails |
| Compressed PDF streams skipped | every stream is tried as Flate |
| The gate exceeded the 900-second sweep budget | 32 to 75 seconds measured |
| Item ids minted without the allocator | none minted; the unmerged rows were dropped |

## Review round 1 of this replacement

Verdict `NO-GO`, findings F1 to F14. What changed:

| Findings | Change |
| --- | --- |
| F1 to F3 | a row exempts exactly what it pins, per view and per occurrence; duplicate cells and schema objects count; every row kind needs a content pin; an uncomputable view is BLIND |
| F4 | `docs/workable_items.db.bak-con678` has the bytes of `main` again |
| F5, F14 | the unfiled requirements are kept below; stale ids removed |
| F6 | tracker cells have `main`'s values; three evidence paths corrected through the engine |
| F7, F8 | every field the custody recorder writes is scrubbed; a test that fails on the old recorder |
| F9 | the exclusions file is read from the scanned tree |
| F10 to F13 | views added and the rest declared as limits; three files masked; citation corrected; trailer |

## Review round 2, and round 3 fixes

Verdict `NO-GO`, findings R2-1 to R2-8. What changed:

| Findings | Change |
| --- | --- |
| R2-1 | operator decision: tracker values masked through the new engine verb `mask-account-paths`; tracker rows removed from the exclusions; a test runs add, update and export with no exclusions |
| R2-2, R2-3 | every valid zlib header and every container signature is tried at every offset; a stream cut short is BLIND (a cut embedded zlib stream only from 1024 decoded bytes, shorter output is searched) |
| R2-4 | database views are counted once per stored value; an excess in the raw file is a hit |
| R2-5 | one scrub point for everything the custody recorder writes or prints |
| R2-6 | cases generated per class; the two surviving review mutants are killed |
| R2-7, R2-8 | counts corrected; owed files documented as they behave |

## Review rounds 4 and 5, and the v2 structural replacement (2026-12-18)

Round 4 and round 5 (verdict `NO-GO`) found the same class in the engine verb `mask-account-paths`: state
read outside the transaction that writes it. Round 5: F-A lost update between plan and write (blocking),
F-C a surviving mutant that dropped the re-plan after the migrations (blocking), F-B a pre-existing
violation under `--repo-root` counted as new, F-D the tracker schema injected into a database that is not
a tracker. Replacement (vehicle `vehicle/mask-local-paths-structural-v2`, fresh 5-round budget):

| Findings | Change |
| --- | --- |
| F-A, F-C | the plan that is written is read inside one `BEGIN IMMEDIATE` transaction; the report-only plan and the migrations run before it by design; tests with seams in the window before the plan, inside the plan and after it; a legacy rowid-gap test |
| F-B | both sides of the violation comparison go through the function the cell rewrite uses |
| F-D | `--apply` refuses a database without an `items` table holding `atm_id`, `type`, `status`, `title` |

Round 1 of v2 (verdict `NO-GO`): R1-1 the plan-window seam and test, R1-2 one test per required column,
R1-3 violation forms (sibling of the root, `file://`), R1-4 date-declared columns read as text, R1-10
relative `--db` without `PWD`; documents R1-5 to R1-9. The same lost-update class in `update` and `reopen`
is owed: [findings](workable_items_lost_update_state_read_outside_tx.md).

## Measured 2026-12-16

- This branch: 0 files with a hit of 14709 scanned, 225 excluded files, 0 owed, 0 stale rows.
- Paired test: 262 cases, 64 mutants, none surviving.
- `record_custody_pairs_evidence_class_test.sh`, run with a scratch copy that adds the missing
  `verdicts.evidence_sha256` column: 47 passed, 1 failed, identical with and without the recorder
  change (the failure compares pinned pre-change fingerprints).
- The tracked `workable-items` binary on `main` was older than its source (two engine commits after
  its last rebuild); the rebuilt one includes them.

## Measured 2026-12-16

- `main` at `a420d8c7`: 551 files with a hit of 14687 scanned.
- This branch: 0 files with a hit of 14706 scanned, 234 excluded files, 1 owed, 0 stale rows.
- Paired test: 95 cases, 52 mutants, none surviving.
- `run_full_suite.sh` refuses to run on `main` and on this branch: its manifest check reports the
  same 36 problems on both. It was not used.
- `cm_status_custody_sweep.sh`: `FAIL` on `main` and on this branch with the same finding lines.
- `progressive/evidence/PREFLIGHT_MANIFEST.json`: 837 of 2329 entries already differ from the files
  on `main`; masking adds one (`progressive/rules/11.4.251.md`). Not regenerated here.

This document states no GO.

## Open

- [Owed items](../security/local_path_mask_exclusions.md#4-owed).
- `record_custody_pairs_evidence_class_test.sh` reports 30 passed, 18 failed both with and without
  the change to `record_custody_pairs.sh` (first failure: a `verdicts` column missing from its
  fixture store). `record_custody_pairs_path_scrub_test.sh` covers the path removal instead.

## Owed, unfiled requirements

Seven requirements were recorded on the unmerged vehicle as tracker rows minted without the id
allocator. The rows are not on `main` and their numbers are not reserved. Their text is kept
here, verbatim except that the numbers are replaced by the letters below and the account name
is masked. None of them is filed: each needs an id from the allocator before work starts. Item H
was spotted later and never had a row.

### Owed item A: Rebuild the tracked workable-items Go binary with -trimpath so it carries no build-host home path

Type Task; severity Low; not filed.

~~~text
**Reported-Via:** §11.4.202 reporting directive `task` on 2026-12-09T11:03:01Z
**Reported-By:** Claude (fix round 2, vehicle/mask-local-paths)

**What (the report, verbatim):**
Parent: CON-584. The tracked engine binary embeds the build host's home path in its debug/source-path strings. Rebuild it reproducibly with -trimpath and remove its exclusion row.

**Affected scope / file-scope manifest:**
scripts/workable-items/bin/workable-items (tracked binary); its build recipe

**Reproduction / context:**
scripts/security/local_user_path_scan.py scan over the binary reports 33 exact-form hits: Go embeds absolute source paths of the build host (the build host's home directory) unless built with -trimpath. Excluded from the CON-584 masking pass in docs/security/local_path_mask_exclusions.tsv because a binary cannot be text-masked.

**Acceptance criteria:**
the binary is rebuilt with go build -trimpath through the repository's build recipe, the recipe itself carries -trimpath, the binary's behaviour tests pass, the exclusion row for it is removed, and scripts/gates/cm_no_local_user_paths.sh reports no hit for it.
~~~

### Owed item B: Decide how to remove local home paths kept in hash-recorded evidence files, custody verdicts and a frozen test fixture

Type Task; severity Low; not filed.

~~~text
**Reported-Via:** §11.4.202 reporting directive `task` on 2026-12-09T11:03:03Z
**Reported-By:** Claude (fix round 2, vehicle/mask-local-paths)

**What (the report, verbatim):**
Parent: CON-584. Evidence files whose hash is recorded, custody verdict rows and one frozen fixture still hold the local home path. They were declared as exclusions, not masked, to keep recorded hashes valid. An owner decision is needed on re-recording or accepting them.

**Affected scope / file-scope manifest:**
the hash-recorded docs/qa evidence files, docs/custody.db verdicts.target_identity, scripts/fastcycle/tests/fixtures/core_ondemand/baseline_lines_sorted.txt; all listed in docs/security/local_path_mask_exclusions.tsv

**Reproduction / context:**
scripts/gates/cm_no_local_user_paths.sh reports these files under excluded_files_with_hits. Their sha256 is recorded elsewhere in the repository (SHA256SUMS, review records, custody evidence_sha256), the custody rows are machine-written verdicts (section 11.4.115(F)), and the fixture is a frozen capture compared by multiset hash, so masking them would break the recorded integrity; the CON-584 pass left them untouched and declared them.

**Acceptance criteria:**
an operator decision (section 11.4.66) is recorded: either accept the exposure, or re-record each evidence set (new capture or a re-hashed masked copy with the old hash and the reason recorded) and re-capture the fixture; every resolved row is removed from the exclusions file and the gate stays PASS.
~~~

### Owed item C: Decide whether the cells of workable_items.db that round 2 of CON-584 rewrote with plain SQL stay masked or are restored through the engine

Type Task; severity Medium; not filed.

~~~text
**Reported-Via:** §11.4.202 reporting directive `task` on 2026-12-09T13:15:15Z
**Reported-By:** Claude (fix round 3, vehicle/mask-local-paths)

**What (the report, verbatim):**
Parent: CON-584. Round 2 masked the local account name in docs/workable_items.db and in docs/workable_items.db.bak-con678 with plain SQL (the scanner's mask-db), outside the workable-items engine. Round 3 restored the three broken closure evidence paths (CON-078, CON-104, CON-128) through the engine's correct-history-evidence and made mask-db refuse a workable-items database. The other cells that round 2 rewrote with plain SQL remain rewritten and need an owner decision: keep them masked, or restore them through the engine (and re-mask through an engine path, if one is added).

**Affected scope / file-scope manifest:**
docs/workable_items.db (items.body_md of the three closures CON-078, CON-104, CON-128 and of 44 other items; item_history rows 1275 and 1277; operator_block_details rows 4 and 5; items.reproduction_env rowid 2592) and docs/workable_items.db.bak-con678

**Reproduction / context:**
Round-2 record: docs/security/local_path_mask_exclusions.md section 5. The item_history table is append-only and only the engine writes it; round 2 wrote it with plain SQL. Verified in round 3: workable-items validate reports OK after correct-history-evidence; the remaining rewritten cells are listed in the scope above.

**Acceptance criteria:**
A recorded operator decision (keep masked, or restore through the engine); if restore: the cells are restored by an engine command that appends audit rows, workable-items validate and diff report OK, and the gate cm_no_local_user_paths.sh still reports PASS.
~~~

### Owed item D: docs/scripts/README.md area-count table disagrees with the guide rows of its own sections in 7 of 22 areas

Type Bug; severity Medium; not filed.

~~~text
Spotted during CON-584 round 3 (section 11.4.302). The 'Area | Guides' count table at the top of docs/scripts/README.md disagrees with the guide rows of its own sections in 7 of 22 areas. Measured 2026-12-09 on the committed tip d6217b77 by counting '| [' table rows and '- [' bullet links under each '## ' area heading (its '### ' subsections included), up to the generated complete-index block; control: Release and versioning stated 8, counted 8. Stated vs counted: Gates and pre-build checks 11 vs 30 (33 after CON-584 round 3 adds three); CodeGraph sanctioned entry points and MCP 12 vs 13; Documentation sync, exports and badges 14 vs 16; Multi-track binding, labels and guard hooks 7 vs 8; Token-efficiency and host-safety libraries 12 vs 9; Installation, update and setup 10 vs 7; Dependency-manifest verification 6 vs 5. No gate checks this table. (A first count, without bullets and without subsections, reported 10 of 21 and was wrong; this text replaces it.)

**Affected scope / file-scope manifest:**
docs/scripts/README.md (the Area | Guides table and the curated sections it counts)

**Reproduction / context:**
Count the '| [' rows and '- [' bullet links under each '## ' area heading of docs/scripts/README.md (its '### ' subsections included, up to the generated complete-index block) and compare with the Area | Guides table. Control: Release and versioning 8 = 8.

**Acceptance criteria:**
Every area count equals its section's rows, or the table is generated from the rows; a check fails when they disagree.

**Intake note:** filed by Claude (fix round 3, vehicle/mask-local-paths) with report_item.sh --kind bug --severity Low; its intake-match path (owed item E) stored severity Medium and an empty Created-By and dropped the two sections above. The two sections were restored with workable-items update. Severity and Created-By are left as stored: workable-items update --severity and --created-by leave the body's matching lines stale, and workable-items diff then reports the item (CON-583).
~~~

### Owed item E: report_item.sh drops severity, reporter, repro and acceptance of every Bug minted through intake-match, and logs the requested severity as if stored

Type Bug; severity Medium; not filed.

~~~text
Spotted during CON-584 round 3 (section 11.4.302). scripts/reporting/report_item.sh mints every Bug (--kind bug, or --kind issue --type Bug) through `workable-items intake-match --apply`, and the report JSON it hands to intake-match carries only title, scope, description (the raw report text) and intake_path. The requested --severity, the --reported-by value and the --repro and --acceptance sections never reach the database: the item is stored with severity Medium and an empty created_by, and its description holds only the report and the scope. The script still logs "CREATED <id> type=Bug severity=<requested>" and writes the requested severity into result.json, so its own record states a value the database does not hold (section 11.4.6). The Task path (direct `workable-items add`) stores both values: same run, same options, Task stored severity Low and the reporter.

**Affected scope / file-scope manifest:**
scripts/reporting/report_item.sh (the intake-match report JSON, around the IM_REPORT heredoc) and the intake-match minting path of the workable-items engine

**Reproduction / context:**
Reproduced 2026-12-09 on a scratch copy of docs/workable_items.db under bwrap --unshare-net: report_item.sh --kind bug --severity Low --reported-by ReproReporter stored (Bug, Medium, created_by empty) while logging severity=Low; the same call with --kind task stored (Task, Low, ReproReporter). Cause read from the source: the IM_REPORT heredoc in report_item.sh writes only title, scope, description and intake_path. Live instances: owed item D and this item.

**Acceptance criteria:**
A Bug minted through intake-match stores the requested severity, the reporter and the repro and acceptance sections, or report_item.sh refuses; the logged and result.json severity is read back from the database; a test drives report_item.sh --kind bug on a scratch database and asserts the stored row.

**Intake note:** filed by Claude (fix round 3, vehicle/mask-local-paths) through the defective path itself; the two sections above were restored with workable-items update. Created-By is left empty: workable-items update --created-by leaves the body without its Created-By line, and workable-items diff then reports the item (CON-583).
~~~

### Owed item F: CM-GATE-COVERAGE-CLASSIFIED fails on main: scripts/gates/print_compact_excerpts.sh is neither registered in the sweep nor declared unregistered

Type Bug; severity Medium; not filed.

~~~text
Spotted during CON-584 round 3 (section 11.4.302). The sweep check CM-GATE-COVERAGE-CLASSIFIED fails on main at 247e567b: scripts/gates/print_compact_excerpts.sh (added in e256d47c, the section 11.4.305 second structural round) is neither registered in config/constitution_rules_sweep.tsv nor declared in config/constitution_rules_sweep_unregistered.tsv with a reason. The script is a carrier-line generator for excerpt-mode anchors, not a pass/fail gate, so it needs a declaration row (or a home outside scripts/gates/), not a sweep row.

**Affected scope / file-scope manifest:**
config/constitution_rules_sweep_unregistered.tsv and scripts/gates/print_compact_excerpts.sh

**Reproduction / context:**
bash scripts/verify-all-constitution-rules.sh --only CM-GATE-COVERAGE-CLASSIFIED on a git-archive copy of 247e567b under bwrap --unshare-net: FAIL, 1 coverage defect over 374 gate scripts (285 registered, 88 declared-unregistered), naming scripts/gates/print_compact_excerpts.sh. The same check on the CON-584 round-3 working state: the same single defect over 375 gate scripts (286 registered).

**Acceptance criteria:**
The check passes on main; the script carries a declaration row with a reason, or is moved out of scripts/gates/.

**Intake note:** filed by Claude (fix round 3, vehicle/mask-local-paths) through report_item.sh --kind bug, whose intake-match path drops Created-By and these two sections (owed item E); the two sections were restored with workable-items update. Created-By is left empty: workable-items update --created-by leaves the body without its Created-By line, and workable-items diff then reports the item (CON-583).
~~~

### Owed item G: CM-NO-LOCAL-USER-PATHS exceeds the sweep's 900 s per-check budget when the host disk is saturated, so the sweep reports FAIL on a clean tree

Type Bug; severity Medium; not filed.

~~~text
Spotted during CON-584 round 3 (section 11.4.302). The sweep runner scripts/verify-all-constitution-rules.sh gives every check a 900 s budget (--timeout, default 900) and maps the timeout status 124 to FAIL. On 2026-12-09, on a git-archive copy of the CON-584 round-3 working state (tree 38ad5198), `verify-all-constitution-rules.sh --only CM-NO-LOCAL-USER-PATHS` was killed at 900 s and reported FAIL in 2 of 2 runs, at load average 63 to 78 on a 16-CPU host. On the same tree content the gate itself passed: 193 s run directly at load average about 50, and the whole sweep took 58 s on the earlier round-3 tree cc50493f. A direct gate run at the time of the timeouts showed the scanner process in state D (waiting on IO) at 5 to 8 percent CPU after 460 s, with host PSI io "some" avg10 at 47 to 80 percent; in the same window a 304 MB copy on the same disk ran for more than 41 minutes and other checks took 698 to 957 s. The scan reads every tracked file (14649) and every byte layer and container of each, so its run time follows the disk's throughput. A FAIL for a tree that is clean is a false refusal (section 11.4.201(1)). Related class: CON-154 (a 900 s bound too tight on a loaded 16-CPU host) and CON-101 (a test that times out under load). The cause is not proven: the measurements point at IO starvation, no profile was taken.

**Affected scope / file-scope manifest:**
scripts/gates/cm_no_local_user_paths.sh and scripts/security/local_user_path_scan.py (run time of the full scan), scripts/verify-all-constitution-rules.sh (per-check budget and the 124-to-FAIL mapping), the CM-NO-LOCAL-USER-PATHS row of config/constitution_rules_sweep.tsv

**Reproduction / context:**
bash scripts/verify-all-constitution-rules.sh --only CM-NO-LOCAL-USER-PATHS on a git-archive copy of the round-3 working state under bwrap --unshare-net, at load average 63 to 78 with host PSI io some above 45 percent: SWEEP|CM-NO-LOCAL-USER-PATHS|FAIL|124 after 901 s, 2 of 2 runs (2026-12-09). The scanner was in state D at 5 to 8 percent CPU during a direct gate run in the same window.

**Acceptance criteria:**
The verdict of this check does not depend on host load: the scan finishes inside its budget on a saturated disk (measured), or the row declares a budget derived from the measured run time, or a timeout is reported as not determined instead of FAIL; a test drives the sweep with a slow scan and asserts the reported verdict.

**Intake note:** filed by Claude (fix round 3, vehicle/mask-local-paths) through report_item.sh --kind bug, whose intake-match path drops Created-By and these two sections (owed item E); the two sections were restored with workable-items update. Created-By is left empty: workable-items update --created-by leaves the body without its Created-By line, and workable-items diff then reports the item (CON-583).
~~~

### Owed item H: the custody schema file lacks a column the recorder writes

Type Bug; severity not set; not filed. Spotted in fix round 2 (§11.4.302).

`custody_schema.sql` creates `verdicts` without the `evidence_sha256` column; `docs/custody.db`
has it. A store created from the schema file rejects the recorder's writes. UNCONFIRMED: that
this is the cause of the 18 failures of `record_custody_pairs_evidence_class_test.sh`.

## v2 review round 2 (structural round): write back exactly what was planned, into exactly the row read

Class named: "the rewrite writes back exactly the value it planned, into exactly the row it read". Members and what
replaced them:

| Member | Replaced by |
| --- | --- |
| plan and writes in two transactions (reviewer mutant P1 survived a seam-based guard) | `applyMask` receives only the `*sql.Tx` (no `*sql.DB` in scope), so a second transaction cannot be opened there; a test counts commits on the write handle (driver with a commit hook) and requires 0 before the final commit; mutants M1 (commit inside) and M1b (commit and re-begin before) are killed. `PRAGMA data_version` was measured and does not move inside an open snapshot, so it is not used as a witness |
| a column named `rowid`, `oid` or `_rowid_` hides the row identity | the first of `rowid`, `_rowid_`, `oid` no declared column uses is the row id for both read and write; a table with all three taken is refused; every cell update must touch exactly 1 row (`expectOneRow`) |
| masked text converted by a numeric column affinity (`007` to 7, `1e3` to 1000.0) | each cell is read back after its write and must be TEXT equal to the masked value; otherwise the whole run is refused and rolled back (INT, INTEGER, REAL, NUMERIC, DATE, DATETIME, TIMESTAMP, DECIMAL tested). Decision: refuse, not convert, because a silent type or value change is data loss |
| rival-writer tests accepted any error | they require the SQLite busy/locked error |

What `expectOneRow` guarantees: the statement's own change count (`sqlite3_changes()`) is 1. It does NOT count rows
that conflict resolution (`ON CONFLICT REPLACE`) or a foreign-key action deleted, so it is not a statement about the
rest of the database. Round 2's text said "every cell update must touch exactly 1 row" for the whole class; that was
too strong, round 3 found the gap (below).

## v2 review round 3 (structural round 4): the same class, every member enumerated

Verdict of round 3 `NO-GO` (R3-1, R3-2 blocking; R3-3 proof-of-batch; R3-4, R3-5 minor). The class stays "the
rewrite writes back exactly the value it planned, into exactly the row it read, and changes nothing else". Members
enumerated from SQLite's write paths for one `UPDATE`, with what closes each and which test pins it on its own:

| Member | Closed by | Pinned by |
| --- | --- | --- |
| `ON CONFLICT REPLACE` (column `UNIQUE`, table `UNIQUE`, `TEXT PRIMARY KEY`) deletes an unplanned row; `expectOneRow` cannot see it (R3-1) | cell writes use `UPDATE OR ABORT` (the statement's clause overrides the table's); a collision refuses the run | `WriteCellRefusesAConflictInsteadOfReplacing` (writeCell alone), the three REPLACE probes, the two-named-rows case |
| foreign-key action deleting or changing a row (`ON DELETE CASCADE` after a REPLACE; `ON UPDATE` actions) | the same `OR ABORT`; and the independent whole-database invariant below (measured round 3: `ON UPDATE CASCADE`/`SET NULL` stay consistent, `RESTRICT` refuses) | `ReplaceCascadesDelete`, `ForeignKeyOnUpdateActions` |
| any other write outside the plan | independent invariant: before and after the cell writes, every ordinary table gets a hash per row over every stored column except the planned cells of that row (row identity: row id, or the scan ordinal for `WITHOUT ROWID`); any row deleted, added or changed outside the plan refuses the run, naming table and row id, never a value | `SnapshotSeesWhatTheCellWritesMayNotChange` (unit, 7 kinds of change, controls), `UnplannedChangeAfterTheCellWritesRefusesTheRun` (wired into the run, through a test seam) |
| triggers write outside the plan (R3-2): a stale plan overwrites a trigger's write; a trigger copying `OLD` commits a new copy of the name | decision: a database that holds any trigger is refused before anything is written (the tracker has 0; measured on the copy of `main`); the invariant would also catch the copy case | `TriggerWritesAnotherPlannedCell`, `TriggerCopiesOldValue`, `AnyTriggerRefusesTheRun` (harmless trigger, named in the refusal) |
| a stored value that differs from the planned one (case change, restore of the old value, suffix) | read-back after each write compares the exact text and the storage class | `WriteCellReadBackComparesTheValue` (calls `writeCell` on a transaction that holds a trigger, so the refusal above does not hide the read-back), `TriggerRestoresOldValue`, `TriggerChangesCase` |
| row id shadowed by a column; meta stamp | alias chosen past shadowing columns, also for the meta stamp | `ColumnNamedLikeRowid`, `MetaStampShadowedRowid` |
| generated columns (R3-4b) | planning skips generated columns (they follow their base column); after the writes every STORED generated column is read and a name in one refuses | `GeneratedColumns` (STORED and VIRTUAL masked, the generated value follows), `GeneratedColumnHoldsNameOnItsOwn` |
| `WITHOUT ROWID` (R3-4a) | read from `pragma table_list` (`wr`), not from the schema text: a comment mentioning the phrase no longer refuses; a real `WITHOUT ROWID` table is refused only when it holds the name, with the message "has no rowid" | `WithoutRowid` (four forms, message checked), `WithoutRowidPhraseInComment`, `WithoutRowidTableWithoutTheName`, `ListTablesReadsTheSchemaNotTheText` |
| virtual tables and their shadow tables | left out of the invariant (the module owns what it stores there; shadow tables change when the virtual table is updated); their planned cells are still written and read back. FTS3/FTS4 probes unchanged from round 3; FTS5 is not compiled into the driver, not probed | `VirtualTableFTS` |
| views | a view stores nothing and reads the masked base tables; nothing to close | none needed |
| pre-existing violations compared by message text (R2-4) | a closure-evidence violation is named by item id and history id, so a long path or a tab in the quoted text does not make it new; a new history id or item still counts | `PreexistingViolationLongAndTab`, `NewViolationsAreNamedByItemAndHistoryID` |

Mutants of round 4: each is built on its own copy of the module by a helper that fails when the replacement text does
not occur exactly once or the mutant equals the original, and is run against `^TestMask` (all killed):

| Mutant | Killed by |
| --- | --- |
| plain `UPDATE` in `writeCell` (no `OR ABORT`) | `WriteCellRefusesAConflictInsteadOfReplacing` |
| invariant computed but not enforced | `UnplannedChangeAfterTheCellWritesRefusesTheRun` |
| trigger refusal off | `AnyTriggerRefusesTheRun`, `TriggerWritesAnotherPlannedCell` |
| reviewer X5: read-back compares case-insensitively | `WriteCellReadBackComparesTheValue` |
| reviewer X6: read-back checks only the storage class | `WriteCellReadBackComparesTheValue` |
| reviewer X12: meta stamp with the literal `rowid` | `MetaStampShadowedRowid` |
| reviewer X10 sibling: `WITHOUT ROWID` flag ignored | `WithoutRowid`, `WithoutRowidTableWithoutTheName`, `ListTablesReadsTheSchemaNotTheText`, snapshot unit |
| generated columns planned | `GeneratedColumns` |
| stored-generated check off | `GeneratedColumnHoldsNameOnItsOwn` |
| snapshot skips `WITHOUT ROWID` tables | `SnapshotSeesWhatTheCellWritesMayNotChange` |
| violation key ignores the history id | `NewViolationsAreNamedByItemAndHistoryID` |
| planned cells not excluded from the hash | the whole apply suite |

Not closed, stated: virtual-table shadow tables are outside the invariant; a trigger is refused outright instead of
analysed; the lost-update class in `update` and `reopen` stays owed
([findings](workable_items_lost_update_state_read_outside_tx.md)).

## v2 review round 4 (structural round 5, the last of the budget): every write of the verb inside the invariant

Verdict of round 4 `NO-GO` (R4-1 blocking, R4-2 and R4-3 data-safety and proof-of-batch, R4-5 gate red, R4-4,
R4-6, R4-7 smaller). The class is "every write the verb performs, and every row any table could lose or change,
is inside the invariant". Members, and what closes each:

| Member | Closed by | Pinned by |
| --- | --- | --- |
| the stamps and the audit INSERT ran after the invariant (R4-1); a table-level `ON CONFLICT REPLACE` on `item_history` deleted an unplanned row and its cascade child; an FK `ON UPDATE` action changed an unplanned row on the items stamp | the after-snapshot is taken after ALL writes; the allowed set is enumerated (planned cells, `items.last_modified` of stamped items, `meta.last_modified` of masked meta rows, one new `Updated` history row per affected item above the previous maximum, `sqlite_sequence` of `item_history` rising by that count); the audit row is `INSERT OR ABORT`; the stamp's RowsAffected must equal the rows found | `HistoryInsertReplaceDeletesUnplannedRow`, `ItemStampFKActionChangesUnplannedRow`, `ExtraHistoryRowRefused`, `InvariantSeesSqliteSequence`, `AllowedSetAcceptsTheVerbsOwnWrites` |
| a cell whose `atm_id` names no item got an audit row for a non-item (R4-4) | refused before any write (`stampTargets`) | `OrphanAtmIDStamp`, `StampTargetsRefuseAnUnknownItem` |
| `quote()` stops at a NUL byte, so a change after it was invisible (R4-2) | each column is fingerprinted as `typeof()` plus `hex()` (a REAL through `quote()`, which round-trips) | `InvariantSeesChangeAfterNul`, `FingerprintDistinguishesEverything`, `QuoteStopsAtNul` |
| foreign keys off or deferred on the handle | refused before any write | `ForeignKeyPragmaState`, `ApplyMaskRefusesWithoutForeignKeys` |
| survivors of the author suite (R4-3) | tests adopted from the probes and unit tests for each | see the mutant table |

The SQLite features that can make a write reach an unplanned row, enumerated, each with a test
(`SQLiteFeatureEnumeration` unless noted): REPLACE conflict clause on a named column, on the history table
(`HistoryInsertReplaceDeletesUnplannedRow`); unique index with a NOCASE collation; CHECK constraint; FK
`ON UPDATE CASCADE`, `ON DELETE CASCADE` after a REPLACE, dangling and deferred keys (child first); triggers and
`INSTEAD OF` triggers on views (refused); stored and virtual generated columns; `WITHOUT ROWID` with and
without the name; `AUTOINCREMENT` and `sqlite_sequence`; a column named `rowid`; INTEGER affinity (read-back
refuses); virtual tables (FTS3/FTS4; a term holding the whole name as a blob in `ftab_segdir.root` refuses, a
shared-prefix term masks). Refused by decision, not by analysis: triggers. Not applicable because the verb never
issues such a statement: UPSERT (`ON CONFLICT DO`), `INSERT ... SELECT`, `DELETE`, `REPLACE INTO`. FTS5 is not
compiled into the driver (the case skips).

Mutants of this round, each an exact-once replacement on a copy of the module (`go vet`, then `^TestMask`; the run
counts a mutant as killed when the suite fails). Reviewer mutants RM1 to RM5 were each killed (RM1: `InvariantSeesChangeAfterNul`,
`...StorageClassChange`, `...TextToBlob`; RM2, RM3: `StoredGeneratedCheckReadsEveryRowAndColumn` and the two verb-level
probes; RM4: the FTS cases and `SnapshotCoversSequenceAndSkipsShadowTables`; RM5: `InvariantSeesSqliteSequence` and the same
unit test). The author's twelve of round 3 (plain UPDATE, trigger refusal off, read-back case-insensitive, read-back
class only, meta stamp literal rowid, `WITHOUT ROWID` ignored, generated columns planned, stored-generated check off,
snapshot skips `WITHOUT ROWID`, violation key without history id, planned cells not excluded; plus the invariant not
enforced) were each killed. New on this round's code, each killed: audit INSERT without `OR ABORT`
(`AuditInsertDoesNotReplace`), stamp row count unchecked (`StampMustTouchTheRowsFound`), unknown-item refusal off,
foreign-key check off (`ApplyMaskRefusesWithoutForeignKeys`), fingerprint without `typeof()`, fingerprint text via
`quote()`, final diff check not enforced, sequence rise unchecked, any added row accepted. Two mutants survive and are
EQUIVALENT: the sequence-row key condition and the sequence-row name check each duplicate the other, and the seq-value
check; any single one removed leaves the others refusing a change to another table's sequence (a test uses a
non-coinciding value, `OtherTablesSequenceRefused`; removing the two conditions together was run once and survived
because the seq-value check still refuses it).

R4-5: `docs/qa/multitrack/lane_2026-12-06/README.md` is the intended tracked copy of closure evidence (added in
round 3, finding R2-1); it was not accidental, so it is linked from `docs/qa/README.md`.
R4-6: README states that `meta.last_modified` moves only for a masked meta row and that `VACUUM` may renumber
implicit rowids. R4-7: the committed `docs/workable_items.db` was written by the round-1 verb (history rows dated
2026-12-16); its masked values equal the current verb's, `items.last_modified` did not move for that run.

## v2 review round 5 (structural round 6, fresh budget): fail closed, compare the final state

Verdict of round 5 `NO-GO` (R5-1 blocking). Round 3, round 4 and round 5 each found a member of the same class:
the post-write safety check reasoned about things it had enumerated (an allowed set, a type from
`pragma_table_list`, a column list), and the next review found a thing that was not on the list. The earlier
statement in this file that the class was "closed" for every write is withdrawn: an enumerated allowed set cannot
be closed, and no claim of that kind is made for the replacement either. What changed is the shape of the check.

| Part | Before | Now |
| --- | --- | --- |
| what the verb accepts | everything not on a list of refused features, then an invariant over what it had enumerated | it REFUSES (exit 1, file untouched, also on a dry run) any database feature it cannot fully analyse: encoding other than UTF-8, trigger, view the tracker schema does not declare, virtual table (decided by `sqlite_master`, not by a pragma type), table SQLite classes as shadow, `WITHOUT ROWID` table, any foreign key, an `item_history` with other columns |
| what is verified after the writes | the cells outside an allowed set were compared; allowed cells were excluded (R5-1: a stamp's foreign-key action could reset a planned cell after its read-back) | the expected final value of EVERY cell of every table is computed from the snapshot before the first write and the plan alone, and the snapshot after the last write (stamps and audit rows included) must equal it cell by cell; schema hash and table list too |
| stamp time and audit row | `datetime('now')` inside the statements; id left to AUTOINCREMENT | one time read from SQLite and written as a value; the audit row id decided in Go (`max(id, sequence) + 1`), all ten columns written; the expected `sqlite_sequence` value computed in Go |
| residue | raw UTF-8 bytes only; a UTF-16 database or a name split across pages gave "raw file holds no occurrence" (R5-3) | decoded check (every column of `sqlite_master`, every cell, blobs also as UTF-16 at both byte offsets) AND raw bytes (UTF-8, UTF-16LE, UTF-16BE, both byte offsets, Unicode simple case folding) of the file, `-wal` and `-journal`, after an unconditional `VACUUM`; the success line only when both are clean; a name a b-tree splits across non-adjacent pages is found by the decoded check only (S1: expression and partial indexes are refused because their keys are read by neither check) |
| `-0.0` (R5-4) | `quote()` prints it as `0.0` | the snapshot also keeps the IEEE bits of every REAL |

Deviation from "refuse any view": the real tracker schema declares one view (`test_diary_summary`), so refusing all
views would refuse the real tracker. The views declared in the embedded schema are allowed by name; any other view is
refused. `WITHOUT ROWID` tables are refused outright, so the ordinal-key code for them was removed.

Probes of the round adopted as tests: Q1, Q1b, Q2, Q2b, Q3, Q3b, Q4, Q5 (refusals or exit 4, with messages), Q6 to
Q13 and Q9b (seams between the cell writes and the commit), plus seams after the stamps and the audit rows
(`TestMaskR6AfterStamps*`) that change a planned cell, a stamp, the audit row, the sequence, the schema text.

Mutants of this round, each an exact-once replacement on a copy of the module, the whole `^TestMask` suite as the
detector (killed = the suite fails). Reviewer mutants NM1, NM3, NM4, NM5, NM8 and the earlier M18, M21 were mutants
of the removed enumeration code, so they no longer exist as such; their equivalents in the replacement are the
mutants E2, E2b (stamp expectation), V3, V4, V5 (cell comparison), E4, E4b, E4c, E4d, H1 (sequence expectation) and
the seam tests Q6 to Q13, all killed. The earlier claim that M18 and M21 were EQUIVALENT is withdrawn: the reviewer's
Q6 and Q7 showed they were not. NM6 (ordinal key of a `WITHOUT ROWID` table) is gone with the code; its equivalent
is "disable the refusal", G6, killed.

67 mutants of the new code (60 killed, 7 survivors, all judged below); the table shows the first failing test:

| Mutant | Result | First test that fails |
| --- | --- | --- |
| C1-zero-logical-off | KILLED | TestMaskR6ZeroCellSchemaTextAcrossOverflowSplit |
| C12-snapshot-accepts-noRowid | KILLED | TestMaskR5SnapshotCoversSequenceAndRefusesVirtualTables |
| C13-generated-check-off | KILLED | TestMaskR3GeneratedColumnHoldsNameOnItsOwn |
| C17-audit-replace | KILLED | TestMaskR5AuditInsertDoesNotReplace |
| C18-views-regex-empty | KILLED | TestMaskAccountPaths |
| C19-success-line-unconditional | KILLED | TestMaskR6RawBytesSeeWhatTheDecodedCheckCannot |
| C2-post-vacuum-logical-off | KILLED | TestMaskR6SchemaTextAcrossOverflowSplit |
| C3-raw-off | KILLED | TestMaskR6RawBytesSeeWhatTheDecodedCheckCannot |
| C5-zero-raw-clean-returns | KILLED | TestMaskAccountPathsZeroCellsStillCleansFreedPages |
| C6-stamp-count | KILLED | TestMaskR5StampMustTouchTheRowsFound |
| E1-meta-stamp | KILLED | TestMaskAccountPaths |
| E2-items-stamp | KILLED | TestMaskAccountPathsBumpsModificationStamps |
| E2b-stamp-value | KILLED | TestMaskAccountPathsBumpsModificationStamps |
| E3-audit-reason | KILLED | TestMaskAccountPaths |
| E3b-audit-by | KILLED | TestMaskAccountPaths |
| E3c-audit-created | KILLED | TestMaskAccountPaths |
| E3d-audit-evidence | KILLED | TestMaskAccountPaths |
| E3e-audit-source | KILLED | TestMaskAccountPaths |
| E3f-audit-ondate | KILLED | TestMaskAccountPaths |
| E3g-audit-eventtype | KILLED | TestMaskAccountPaths |
| E3h-audit-atm | KILLED | TestMaskAccountPaths |
| E3i-audit-id | KILLED | TestMaskAccountPaths |
| E4-seq-existing | KILLED | TestMaskAccountPaths |
| E4b-seq-new-row | KILLED | TestMaskAccountPathsLegacyRowidGap |
| E4c-seq-new-name | KILLED | TestMaskAccountPathsLegacyRowidGap |
| E4d-seq-last | KILLED | TestMaskAccountPathsKeepsValidateClean |
| E5-mustexist | KILLED | TestMaskR6ExpectedFinalStateRefusesWhatItCannotAccountFor |
| E6-planned-value | KILLED | TestMaskAccountPaths |
| G1-enc | KILLED | TestMaskR6Utf16DatabaseIsRefused |
| G2-trigger | KILLED | TestMaskR3AnyTriggerRefusesTheRun |
| G3-view | KILLED | TestMaskR5SQLiteFeatureEnumeration |
| G3b-view-allow-all-known | KILLED | TestMaskAccountPaths |
| G4-virtual-rootpage | SURVIVED |  |
| G4b-virtual-regex | SURVIVED |  |
| G4c-virtual-off | KILLED | TestMaskR3VirtualTableFTS |
| G5-shadow | SURVIVED |  |
| G6-norowid | KILLED | TestMaskR3WithoutRowid |
| G7-fk | KILLED | TestMaskR3ForeignKeyOnUpdateActions |
| G8-gate-not-called | KILLED | TestMaskR3AnyTriggerRefusesTheRun |
| G9-problems-ignored | KILLED | TestMaskR3AnyTriggerRefusesTheRun |
| H1-seq-gt-max | KILLED | TestMaskR6AuditIDFollowsTheSequenceAboveTheMaximum |
| H2-columns | KILLED | TestMaskR6HistoryTableWithAnotherColumnIsRefused |
| H3-two-seq-rows | KILLED | TestMaskR6TwoSequenceRowsAreRefused |
| H4-autoinc | KILLED | TestMaskAccountPaths |
| H5-nextid | KILLED | TestMaskAccountPaths |
| R1-be | KILLED | TestMaskR6RawResidueEncodings |
| R1b-upper | SURVIVED |  |
| R1c-fold | KILLED | TestMaskR6RawResidueEncodings |
| R1d-wal | KILLED | TestMaskR6RawResidueEncodings |
| R1e-journal | KILLED | TestMaskR6RawResidueEncodings |
| R2-utf16 | KILLED | TestMaskR6LogicalResidue |
| R2b-schema-scan | KILLED | TestMaskR6LogicalResidue |
| R2c-validutf8 | SURVIVED |  |
| R2d-table-scan-off | KILLED | TestMaskR6LogicalResidue |
| S1-negzero | KILLED | TestMaskR6SnapshotSeesNegativeZero |
| S2-fp-real-quote | KILLED | TestMaskAccountPaths |
| S3-schema-sql | KILLED | TestMaskR6AfterStampsSchemaTextOnlyChanged |
| S3b-schema-rootpage | SURVIVED |  |
| S4-gen-cols-not-skipped | KILLED | TestMaskR3GeneratedColumns |
| S5-fp-typeof | KILLED | TestMaskAccountPaths |
| V1-schema | KILLED | TestMaskR6AfterStampsSchemaTextOnlyChanged |
| V2-tables | SURVIVED |  |
| V3-deleted | KILLED | TestMaskR3SnapshotSeesWhatTheCellWritesMayNotChange |
| V4-differs | KILLED | TestMaskR3SnapshotSeesWhatTheCellWritesMayNotChange |
| V5-added | KILLED | TestMaskR3SnapshotSeesWhatTheCellWritesMayNotChange |
| V6-verify-not-called | KILLED | TestMaskR3UnplannedChangeAfterTheCellWritesRefusesTheRun |
| V7-after-before-stamps | KILLED | TestMaskR6AfterStampsAuditRowChanged |

Survivors, judged:

- G4 (rootpage test), G4b (regex test): a virtual table always has root page 0 and a `CREATE VIRTUAL TABLE` text;
  each test duplicates the other. Removing both together (G4c) is killed. EQUIVALENT in effect, kept as defence.
- G5 (shadow test by `pragma_table_list`): a shadow table is classed so only while its virtual table exists, and
  that table is refused first. EQUIVALENT in effect.
- V2 (table list compare): the table list is derived from `sqlite_master`, whose hash is compared separately.
- S3b (`rootpage` in the schema hash): a changed root page with an equal schema text, names and cells needs
  `writable_schema` and is corruption; no test builds it. Not claimed covered.
- R1b (upper-case raw pattern): was judged equivalent in round 5 and is NOT equivalent for a non-ASCII name (S1-5, killed by the K4 test). The patterns are gone: one Unicode-folding expression now serves every check, and the mutant that makes it case-sensitive is killed.
- R2c (`ToValidUTF8` before the name match): the regular expression matches the name in invalid UTF-8 too.

Not covered, stated: a raw-file search cannot find a name split over two non-adjacent pages (the decoded check
does, for text cells, schema text and blobs in UTF-8 and in UTF-16 at either byte offset, and it does not read
index keys, which is why expression and partial indexes are refused); case folding is simple folding, not the
multi-character folds; a leftover `-wal` is deleted by SQLite
when the file is opened, so no test reaches a raw hit from a sidecar through the verb (the helper is tested on its
own); the lost-update class in `update` and `reopen` stays owed
([findings](workable_items_lost_update_state_read_outside_tx.md)).

## v2 review round S1 (fresh budget, round 1): the residue class, fixed at the class level

The reviewer found that every residue check searches bytes or cells in particular encodings and at particular
offsets, and loses to a layout nobody enumerated: S1-1 (a UTF-16 name at an odd byte offset inside a blob that the
rebuild splits over two pages), S1-2 (an expression index whose keys hold the name while no cell and no schema text
does), S1-5 (a non-ASCII name: a case variant in a freed page, and the zero-cell path that skipped the rebuild),
S1-3 and S1-4 (three mutants of the verification code that no test of the suite killed), S1-6 and S1-7 (claims
beyond the tests, a trailer layout).

| Class member | Replacement |
| --- | --- |
| UTF-16 read at offset 0 only | one function, `maskBytesHold`, serves the raw file AND every decoded cell: UTF-8, then UTF-16LE and UTF-16BE read from byte offset 0 and from byte offset 1, each time matched with one Unicode-folding expression (`maskNameRE`) |
| separate ASCII-folded byte patterns for the raw file | gone; the raw file goes through the same function, so the two checks cannot disagree on encoding or case |
| index keys unread | an index with an expression column (`pragma_index_xinfo` cid -2) or a `WHERE` clause (`pragma_index_list` partial) is refused with the table list; the tracker's 25 indexes are plain column indexes, which the gate accepts only in a database whose `PRAGMA integrity_check` reports exactly `ok` (round S2 added that refusal: a plain index inconsistent with its table can keep a key no cell holds; the 25 indexes of the committed tracker were checked and the check reports ok) |
| rebuild only when a cell was rewritten | `--apply` always runs `VACUUM`, then the decoded check, then the raw check |
| success line claimed "UTF-8 and UTF-16" | "no occurrence found in the schema text, in any decoded cell, or in the raw bytes (UTF-8 and UTF-16 either order at any offset, Unicode case folded)"; the README states what a split name needs |

Adopted tests (`mask_account_paths_s1_test.go`): the reviewer's K1 to K4 and the split-layout probes (S1-1 with
both byte orders, S1-2 with expression and partial indexes, on a dry run too, S1-5 with four case forms), plus the
class tests: `maskBytesHold` at every offset, both orders, the shortest name in an exact buffer, negative controls;
a quoted name; the raw search as the last gate (a seam appends the name after the rebuild: exit 4); a zero-cell run
leaves `freelist_count` 0.

Mutants of the residue and verification code (each an exact-once replacement, detector: the whole `^TestMask`
suite with `-failfast`): 34 distinct mutants, 32 killed, 2 not killed and judged:

- RV10 (decoded schema scan reads `sql` only): EQUIVALENT for a database SQLite can open without
  `writable_schema`: every named `sqlite_master` row whose `sql` is NULL is an `sqlite_autoindex_<table>_N` whose name
  derives from its table's name, which that table's `sql` holds; `type` is a fixed word; `tbl_name` of an index is in
  its `sql`; triggers and virtual tables are refused. A test would have to corrupt the schema table by hand.
- N16 (schema scan, the first draft): the mutant kept the original scan reachable, so it changed nothing (a bad
  mutant); its replacement N16b (the scan query returns no row) is killed.

Reviewer mutants RV1, RV5, RV12 and R1b are killed by the suite itself; RV1 by `TestMaskS1K1BlobSameLengthSeam`,
RV5 and RV12 by the `maskBytesHold` test, R1b by the generated-columns suite and the non-ASCII freed-page tests.
New mutants derived (N1 to N21 in the evidence list): one byte order only, UTF-8 skipped, minimum length, `-wal` or
`-journal` skipped, no rebuild, either verdict ignored, expression or partial index not seen, index gate narrowed,
UTF-16 last unit dropped, name not quoted: N9 (raw verdict ignored) first SURVIVED and led to the
`maskAfterRebuild` seam and its test; N18 (name not quoted) first SURVIVED and led to the quoted-name test; both are
then killed.

Not covered, stated: the decoded check does not read index keys (expression and partial indexes are refused, and a database whose integrity check does not report ok is refused, round S2); simple case folding
only (no multi-character folds); a name split over pages is found by the decoded check, which reads cells, not pages,
so a copy of the name in a structure that is neither a cell, the schema text nor an index key is seen only if the raw
bytes hold it contiguously. (Round S3 REFUTED the earlier sentence "none is known for a database SQLite opens without
`writable_schema`": a record field no declared column reads is such a structure, S3-1; see the round 4 section.)

## v2 review round S2 (fresh budget, round 2): integrity first, every decoded scan pinned

The reviewer (`mask_s2`, NO-GO at `0d188049`) found one more member of the residue class and four missing guards:
S2-1 (an index inconsistent with its table keeps a key that holds the name; `VACUUM` copies it, the decoded check does
not read index keys; the gate had accepted every plain column index on the unchecked assumption that the index is
consistent), S2-2 to S2-4 (eight reviewer mutants of the residue, verification and refusal code survived the whole
`^TestMask` suite), and the minor S2-5 (claims refuted by S2-1), S2-6 (a UTF-16 blob not refused up front) and S2-7
(suite runtime).

| Finding | Replacement |
| --- | --- |
| S2-1 | `requireAnalysableDatabase` refuses unless `PRAGMA integrity_check` returns exactly one row `ok` (`quick_check` does not compare index keys with rows), on the dry run too and before anything is written. Probe P1 adopted as `TestMaskS2IntegrityCheckRefusesAnInconsistentIndex` (pads 472 and 476 split the key over two pages, 490 keeps it contiguous; each ends exit 1, file unchanged, the refusal names the integrity check). The gate no longer rests on "plain index = cell values"; the README and the code comments say what the refusal pins |
| S2-2, S2-3, S2-4 | killers K-M2, K-M3, K-M5, K-M11, K-M13, K-M14, K-M15 and K-M41 adopted in `mask_account_paths_s2_test.go` (`TestMaskS2K...`, inside the `^TestMask` suite); K-M4 adapted, see S2-6 |
| S2-5 | claims corrected in the code comments, the README and this document |
| S2-6 | the plan's blob refusal uses `maskBytesHold` (UTF-8 and UTF-16, both orders, both offsets): a UTF-16 blob is refused on the dry run too, nothing written (`TestMaskS2UTF16BlobRefusedUpFront`); the header comment says what is refused |
| S2-7 | the split-layout sweeps were replaced by the layouts the payload arithmetic names (below); the measured suite time is in the changelog entry |

Consequence of S2-6, stated because it changes what reaches the decoded check: every cell of every table is planned,
so a contiguous UTF-16 blob in a table is now refused before any write, and the user-table blob tests
(`TestMaskS1OddOffsetUTF16BlobAcrossSplit`, `...K2...`, `...K3...`, `...ShortOddOffsetBlob`,
`TestMaskR6RawBytesSeeWhatTheDecodedCheckCannot`) now assert the refusal (exit 1, file unchanged, the table named)
instead of exit 4. The decoded check's own job (a name split over a page boundary that the raw search cannot see) is
pinned where it is still reachable: by calling `maskLogicalResidue` on a VACUUMed file (reviewer K-M4 and K-M5 as
adapted: the same split layouts, the stat blob of `sqlite_stat1`, called directly), and through the verb for a TEXT
cell whose bytes are UTF-16 (the plan reads it as UTF-8 and does not match), the schema text and a `sqlite_*` table.

### Decoded scans enumerated (§11.4.276(C)): source, size points, test

| Scan (what `maskLogicalResidue` reads) | Size points that matter | Split-layout test (layouts from the payload arithmetic) |
| --- | --- | --- |
| schema text, columns `type`, `name`, `tbl_name`, `sql` of `sqlite_master` | the whole `sql` column (a 4000-character prefix is the reviewer's M41); the leaf/overflow cut at 480 bytes local (`M = (4096-12)*32/255-23`) | `TestMaskS2KM41SchemaTextPastChar4000Split` (tails 4080 to 4086: the name at character 4001), `TestMaskR6SchemaTextAcrossOverflowSplit` and the zero-cell twin (pads 409 to 418 cut the name, 408 and 419 are the contiguous neighbours) |
| cells of a user table, TEXT whose bytes are UTF-16 | below one overflow period (tails 4077 to 4085, pad 501) and 64 KiB and more (tails 65455 to 65467) | `TestMaskS2TextCellHoldingUTF16Decoded`, through the verb: exit 4, no success line, every layout split in the rebuilt file |
| cells of a `sqlite_*` table (`sqlite_stat1` accepts any value) | below one overflow period (tails 4073 to 4085), 64 KiB and more (65453 to 65465), big-endian and an even offset | `TestMaskS2KM5StatTableUTF16Split`, `TestMaskS2KM4LargeStatBlobUTF16Split`, `TestMaskS2DecodedCheckBigEndianAndEvenOffset`, each on a VACUUMed file with the raw search shown blind |
| cells of a user table, BLOB with the name | any: refused up front, not decoded | `TestMaskS2UTF16BlobRefusedUpFront` and the S1 tests above |
| index keys | not read: expression and partial indexes are refused, an inconsistent index is refused by the integrity check | `TestMaskS1ExpressionAndPartialIndexRefused`, `TestMaskS2KM15...`, `TestMaskS2IntegrityCheckRefusesAnInconsistentIndex` |

Mutants (each an exact-once replacement of `mask_account_paths.go`, detector: the `^TestMaskS2` tests only, `-failfast`):
the reviewer's M2, M3, M4, M5, M11, M13, M15 and M41 (all KILLED; M4 is also killed by `TestMaskS2TextCellHoldingUTF16Decoded`
alone), plus M43 (integrity gate off), M45 (`quick_check` instead of `integrity_check`) and M46 (the blob refusal reads
UTF-8 only): KILLED. M44 (the integrity gate tests the first line only) SURVIVES and is judged EQUIVALENT: SQLite
returns either the single row `ok` or only error rows, never `ok` followed by more rows, so no database can tell the two
conditions apart.

Not covered, stated: a consistent database with a structure nobody listed (unchanged); the integrity check proves the
database is consistent, not that no other structure holds the name; the costs are one full integrity pass per run.

## Round 4 (structural), answering round S3

Round S3 refuted the claim of round 3 that the checks cover what the file holds. It found six things; the table gives
what was done. The class is "the checks read what somebody listed, the file holds what SQLite stores", so the fix is a
rebuild plus a reader of the stored structure instead of one more listed place.

| Finding | Class | Replacement |
| --- | --- | --- |
| S3-1 a record field no declared column reads survives VACUUM (PX1 narrowed declaration, PX2 stored column re-declared VIRTUAL) | the check reads declared columns only | before the final-state check every record of every table is rewritten from its declared columns (`UPDATE OR ABORT t SET firstcol=firstcol`) and `REINDEX` runs, inside the masking transaction; a database with triggers, a WITHOUT ROWID table or a view/virtual table is refused (exit 1, nothing written) |
| S3-2 in WAL mode with another connection open the rewrite stays in the `-wal`; the main file, the only file git stores, keeps the old pages | the check read the logical database, not the file | after VACUUM, `PRAGMA wal_checkpoint(TRUNCATE)`; busy or frames left means exit 4 naming the other connection |
| S3-3 post-commit errors (residue read, VACUUM, decoded check, close) ended exit 1 (mutants N1 to N4) | many error sites | one stage loop (vacuum, checkpoint, decoded-check, close, raw-search, btree-gate) with ONE error site returning exit 4; a seam per stage |
| S3-4 a TEXT cell holding the name in UTF-16 was accepted on the dry run | decoded only after the commit | refused up front (exit 1, nothing written) on the dry run and on `--apply` |
| S3-5 header, success line, README and this document claimed more than was checked | claims not tied to checks | rewritten: the success line names exactly what was searched and the header says no check proves the file free of structures nobody listed |
| S3-6 older commits (97c286ba, 577c78a6, d750c836, 669d9ff7) have broken trailers | history | not changed (no history rewrite); named in the pull request description |

The new independent gate (`mask_btree_gate.go`) reads the rebuilt main file and not the database: it parses the b-tree
pages from page 1 and from every root in the schema table, reassembles each table and index payload across overflow
chains (local sizes from the page size and the reserved bytes), searches every payload, the unused bytes of every page
(including the tail of overflow pages) and fails on a free page, on a page no tree reaches, on a page reached twice and
on anything it cannot parse (exit 4). It searches with the same name rule as the other stages (UTF-8 and UTF-16 either
order at any offset, Unicode case folded).

Tests: `mask_account_paths_s3_test.go`. Mutants (each one exact-once replacement, detector the named S3 tests, `-failfast`,
results in `mutants.txt` of the round): KILLED A1 (record rebuild off in the cells-to-mask path), A2 (off in the zero-cell
path), A4 (trigger refusal), B1 (checkpoint off), B2 (PASSIVE instead of TRUNCATE; needed a test that the `-wal` is empty
after the run), B3 (`if false {`: the whole checkpoint verdict off; it is NOT "busy ignored", a label this document had wrong), C1 (b-tree stage off), C2 and C3 (error or finding mapped to exit 1), C4 (hook
ignored), C5 (VACUUM error ignored; needed the seam `maskVacuumFault` and its test), D1 and D2 (UTF-16 text refusal off),
E1 to E3, E5 to E13 (page-level properties of the reader, including E6 overflow-page tail and E8 interior index cells,
each needing a test written after the first run showed the mutant alive), F1 to F3 (WITHOUT ROWID refusal, first-column
choice, raw-search stage). SURVIVORS of the round-4 suite, judged equivalent or not coverable: B4 (frames-left check ignored; since round 5 killed
by `TestMaskS4CheckpointVerdictTable`), E14 and E15 (zeroing the pointer array or the cell regions before the unused-byte
search: only removes duplicates of searches that already happen), E16 (early return after the first finding). The
round-4 claim that A3 (`REINDEX` removed) is equivalent was FALSE: `VACUUM` copies index records as they are, so an index
narrowed after its records were written keeps an undeclared field (reviewer finding R4-2); round 5 kills it with
`TestMaskS4IndexRecordExtraField`. E4 (the lock-byte page of a file over 1 GiB) is covered since round 5 only by the unit
test of the pointer-map arithmetic (`TestMaskS4PtrmapPagesArithmetic`), not by a file over 1 GiB.

Round 5 (review round S4, findings R4-1 to R4-12; reviewer mutants killed by the new `mask_account_paths_s4_test.go`):
M1 REINDEX removed (`TestMaskS4IndexRecordExtraField`), M2 final-state check of the zero-cell path removed
(`TestMaskS4AffinityLosslessReal`), M3 checkpoint `busy` ignored (`TestMaskS4BusyOnlyCheckpoint`,
`TestMaskS4CheckpointVerdictTable`), M6 pointer-map spacing from the page size (`TestMaskS4PtrmapWithReservedBytes`,
`TestMaskS4PtrmapPagesArithmetic`), M7 decoded-check finding dropped
(`TestMaskS4DryRunAndApplyAgreeOnNamesNoRewriteRemoves`). The mutant list of round 5 is tracked in
`docs/findings/con584_round5_mutants.json` (run by `docs/findings/con584_round5_run_mutants.py`). The earlier `mutants.txt` and `mut.py` of the author were never tracked; the
counts of the earlier tally (28 killed, 5 survivors, E4 = 34 distinct mutants) cannot be audited from the branch and are not
repeated here.

Not covered, stated: a consistent database whose structure nobody listed AND the reader does not parse (the reader
parses b-tree pages, free-list and overflow; pointer-map pages and the lock-byte page are skipped by number, following
SQLite's `ptrmapPageno` including its lock-byte shift); auto_vacuum and page sizes 512 and 1024 are exercised
through the verb (`TestMaskS4PtrmapWithReservedBytes`); 512, 4096 and 65536 only through the gate
(`TestMaskS3GateCleanFilesAreNotFlagged`); a run of the verb on a 65536-byte-page file is not in the suite (it rested on a round-4
reviewer probe that was not adopted, so it is no claim of this document); a first column that is a hidden or
generated column is not rewritten (the rewrite uses the first ordinary column); the gate proves the main file holds no
occurrence in the structures it walks, not that no other structure exists; a file over 1 GiB was not run.

Trailer note (review S4, R4-12; S3-6 continued): git parses no `Roadmap-Item` trailer in `97c286ba`, `d750c836`, `577c78a6`
and `669d9ff7`, and the commits `433f0677` and `793b3646` carry `Roadmap-Item: UNFILED - owed ...`, which is not an item
id. History is not rewritten (§11.4.113). No pull request exists for this vehicle yet; the description of the pull request opened for it will have to name all six.
Landing needs either `--placeholder-re` handling of `UNFILED` in the trailer check or a restatement naming item CON-584 for them.

## Round 6 (structural), answering round S5 (R5-1 to R5-8)

Class diagnosis. The round-5 dry run was a simulation on the real file: the whole write ran in a transaction that was
rolled back. Any SQLite behaviour is then a write channel to the real file: a cache spill writes dirty pages to the
main file of a rollback-journal database, a hot journal and a lock appear beside it, a migration or a lock failure
changes the verdict, and an interrupt (SIGINT, SIGKILL) skips the rollback. A second member of the same family:
`expectedFinalState` freed every STORED generated column of a written row, so a stale stored value there was
recomputed without a word. The round removes the channel instead of closing members.

| Id | Class member | Closure |
| --- | --- | --- |
| R5-1 | the dry run writes the real file (cache spill, journal) | the dry run never opens the real file through SQLite. `maskDryCopy` copies the file and its `-wal` into a private `0700` `mask-dry-*` directory (after a free-space check of three times the size plus 64 MiB on the scratch volume), plans on the copy, and `maskExecute` (the same function `--apply` runs on the file) runs the whole apply path on it; the copy is then deleted by `maskRemoveScratch` (absolute, clean, a direct child of the scratch base, `mask-dry-` prefix, else refused). Reading the file with a read-only SQLite handle was rejected: it creates `-wal` and `-shm` beside a WAL database (measured by `TestMaskS5CouldNotSimulateIsItsOwnExit` before the change). Tests: `TestMaskS5DryRunLeavesOriginalIdentical` (rollback-journal and WAL, 4 MB+ databases that exceed the 2000 KiB default page cache; sha256, size, mtime and the directory listing compared), `TestMaskS5InterruptedDryRun` (SIGINT and SIGKILL to the tool's own child in the middle of the simulation; the original byte-identical, no `-journal`, SIGINT removes the copy). |
| R5-2 | a stale STORED generated value in a written row changes silently | before any write, in the same transaction, the records are rebuilt once without masking and every cell is compared with its value before (`verifyFinalState(preSnap, preAfter)`); a stored generated value that moves is stale and refused, in every row. `TestMaskS5StaleStoredGeneratedInWrittenRowRefused` (the column follows a masked cell, and the column's inputs are not written; both refused, nothing written, dry run and `--apply` agree; golden-FALSE: a fresh value passes). |
| R5-3 | "could not simulate" printed the same as "nothing to report" | exit 5 "dry run NOT simulated": no room, free space unreadable, no scratch directory, a copy error, the file or its `-wal` changed while copied, the copy not deletable. `TestMaskS5CouldNotSimulateIsItsOwnExit`, `TestMaskS5FileChangedWhileCopiedIsNotSimulated`, `TestMaskS5ScratchNotDeletableIsNotSimulated`. Not covered, stated: a lock another process holds on the real file is not seen by the dry run (taking it would open the file for writing). |
| R5-4 | dry run exit 1, `--apply` exit 0 on a tracker missing a migrated column | chosen: both migrate (the dry run on its copy, `--apply` on the file); one function, so they cannot differ. `TestMaskS5UnmigratedTrackerDryRunAndApplyAgree` (the real file stays unmigrated and byte-identical after the dry run). |
| R5-5 | README and findings overclaims | README paragraph rewritten to what is tested; the 65536 page-size claim removed (the verb is tested at 512 and 1024; 512, 4096 and 65536 only through the gate). |
| R5-6 | the `.html`, `.pdf` and `.docx` siblings of the two summaries lacked the revision header | `Issues_Summary` and `Fixed_Summary` regenerated from their `.md` (`scripts/testing/export_docs_formats.sh` for `.html` and `.pdf`, run in a scratch root with only these two documents; `pandoc` for `.docx`); the revision lines of the `.md` (10 and 6) are in the `.html` and `.pdf`; in the `.docx` the string "Revision:" is present. |
| R5-7 | the landing note described a pull request that does not exist | reworded above (round 4 trailer note). |
| R5-8 | two error branches of the simulation untested; no large-database dry-run test | `TestMaskS5SimulationErrorBranches` (a write transaction that cannot begin, a decoded-check error), the large-database tests above. |

Mutants. The round-5 list (`con584_round5_mutants.json`, M1 to M11; the `old` text of M11 was moved to the new place of the same
line, since the dry-run call moved) and the round-6 list (`con584_round6_mutants.json`, S5a to S5m, 12 mutants; run by
`con584_round6_run_mutants.py`, `MUT_IDS=S5c,S5f` runs a subset). Every one was KILLED on this tree. Three of the first
runs were not: S5c (a not-simulated result read as success; needed the test for a copy that cannot be deleted), S5f (the
first form of the mutant did not compile, so its kill was not a kill; rewritten and killed by the stale-value test) and S5j (the hot-journal refusal
of the dry run was only checked for `--apply`; `TestMaskS4HotJournalIsNamed` now checks the dry run's message).
Honest limits: SIGKILL leaves the 0700 scratch copy of the data (documented in the README); the
free-space check is a point measurement; the dry run copies the file while a writer may be active (the size and time
comparison catches most, not every, such change).

Ran on this tree (one sequential run, `go test ./cmd/workable-items -run '^TestMask' -p 1 -count=1`): 199 PASS, 0 FAIL, 1 SKIP
(`TestMaskS5Child`, the helper process of the interrupt test), 227 s. Not run: the other test sets of the package, the
repository's gate sweep, a real tracker (the tool never ran on one), a database over 1 GiB.
