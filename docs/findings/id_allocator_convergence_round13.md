# id_allocator convergence, round 13 (answer to review r8 of revision 12; round 5 of the budget)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-16 |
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
