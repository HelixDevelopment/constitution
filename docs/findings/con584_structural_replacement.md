# Local account name masking — structural replacement

**Revision:** 7
**Last modified:** 2026-12-18T13:00:00Z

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
