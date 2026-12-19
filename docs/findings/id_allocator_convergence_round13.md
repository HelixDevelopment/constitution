# id_allocator convergence, round 13 (answer to review r8 of revision 12; round 5 of the budget)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-16 |
| Last modified | 2026-12-19 |
| Status | active |
| Roadmap item | CON-2001 |

## The class (§11.4.276(C), (E), structural round)

Anything the allocator ASKS OF, or EXECUTES from inside, the database under inspection can be forged,
shadowed or made state-dependent, so an id reads as free. Revision 12 closed side effects. Review r8
found two more members: a NAME the database can supply (F1) and SQL stored in the database whose
OUTPUT depends on connection state (F2).

## Decisions

1. Never resolve a name the database can supply: the catalogue is the STATEMENT `PRAGMA main.table_list`
   (`_catalogue`), used by `read_tables` and by the `items` kind check.
2. Never read through SQL stored in the database: `_make_inert` switches views off
   (`SQLITE_DBCONFIG_ENABLE_VIEW`) and untrusted schema functions off (`TRUSTED_SCHEMA`); `_views_off`
   reads the first back. Where that cannot be read back and the file holds a view, every full-text table
   is CANNOT READ (fail closed).
3. Every executed statement names only `main.sqlite_schema`, `main.items` or a quoted catalogue name
   qualified `main.` (the INSERT of the integrity check and the SELECT of `virtual_table_rows` were
   qualified in this revision); a test harvests the SQL from the syntax tree and asserts it.

## Enumeration of shadowable names (control-needled, `census_names.txt`)

`FROM|JOIN pragma_*|json_each|json_tree|generate_series|dbstat|sqlite_dbpage|fts5vocab|fts4aux|sqlite_stmt`
over the code: the OLD tool hit 2 (positive needle), a fabricated name hit 0 (negative needle), the NEW
tool hits only docstrings. Closed members: `pragma_table_list` (F1), and every other `pragma_*` as table and
view in `r13_shadow_*` (kept as a contract: the tool uses none of them). `sqlite_schema` is a reserved name
and is read as `main.sqlite_schema`.

## Enumeration of state-dependent SQL reachable from a schema (measured, `test_r13_state_dependent_schema_constructs`)

| Construct | `changes()` / `total_changes()` / `last_insert_rowid()` | Reachable by the reader |
| --- | --- | --- |
| generated column, expression index, partial index | refused at CREATE (non-deterministic) | not constructible |
| CHECK, DEFAULT | accepted | run only by a write; the only writes are the rolled-back proof, whose rows `_rows_changed` compares |
| trigger body | accepted | triggers are off (`_make_inert`), `_shadow_triggers` and `_rows_changed` as layers |
| view | accepted | reads through a view are refused (views off); fails closed where they cannot be switched off |
| virtual-table module | built-in modules only | non-full-text modules are CANNOT READ |

`last_insert_rowid() = 0` and `total_changes() < 2` are not attacks (measured); `changes() = 0`,
`total_changes() = 0` and `changes() <> 1` are, on sqlite 3.46.1 and 3.53.1, for fts5 and fts4.

## Findings

F1 closed (catalogue statement, items kind check, table and view forms of seven pragma names).
F2 closed (views off, fail closed). F3 closed (X8 killed by the `contentless_unindexed` layouts, sqlite
3.48 or later only: the named mutation run is run on 3.53.1). F4 closed (`_rows_changed` direct). F5
closed (malformed reservation refs). F6: X2 killed (`r13_trigger_on_longer_table_name`). F7 closed
(`r13_forged_index_right_counts`: quick_check ok, integrity_check fails). F8 closed (round 12 text
corrected: the catalogue is no longer trusted from the database; side-effect AND state-dependent functions).
F9 closed (every `:memory:` connection and the tool source file are closed; ResourceWarnings are counted
in the evidence).

## Over-block, stated

A full-text table whose external content is a view is CANNOT READ (it was read in revision 12). The two
rules that expected it to be read now expect CANNOT READ.

## Residual

Python before 3.12 (no `setconfig`): a database that holds a view has every full-text table CANNOT READ.
The same holds for a view that reads nothing hostile: a view over an ordinary table is not read either.

## RED and GREEN

`-k r13_` against the tool before revision 13: failures=74, errors=4 (20 skips on 3.46.1); against
revision 13: OK. Logs under `/mnt/DATA7TB/claude-tmp/reviews/ida_r9/red/`.

## Final runs on the committed head c342bc4d

Evidence: `/mnt/DATA7TB/claude-tmp/reviews/ida_r9/final3/` (`SHA256SUMS`), TMPDIR on tmpfs.

| Run | Result |
| --- | --- |
| full suite, sqlite 3.46.1, twice | 817 tests, OK, 24 skipped |
| full suite, sqlite 3.53.1, twice (the second with `-W always`) | 817 tests, OK, 0 skipped |
| ResourceWarning lines in the `-W always` run | 0 |
| named mutation run, sqlite 3.53.1, twice | killed=299 survived=0 no-run=0 |
| mutation selftest | cases failed=0 |
| `live_db_check.py`, both builds (on copies) | PASS |
| tree hashes and head after the runs | unchanged |

## Disclosures (mistakes of this round)

1. The first full run (f36ae6d5) failed 18 tests: a duplicate rule key and one external-view rule not
   updated. Only subsets had been run before that commit.
2. A run with `-X tracemalloc` failed `test_r6_views_are_lazy` (the flag makes the test's own
   measurement cover the whole session). The flag was a mistake of the run script and is dropped.
3. A mutation run then had 2 survivors (`R11-stored-null-rows-keyed-by-rowid`,
   `R12-items-name-case`): switching views off had made two fixtures stop before the mutated line. Both
   rules were restored (c342bc4d). A passing rule does not show that it still reaches its line.
4. A driver was stopped by the wrong pid, so two drivers ran at once for about a minute; the old one was
   then stopped by its own process tree.
5. Earlier in the round: a `pkill -f` pattern killed the fixer's own shell; one `find /` ran too wide and
   was stopped; two first F2 fixtures were not RED for the intended reason; the first SQL census missed
   statements held in variables.
