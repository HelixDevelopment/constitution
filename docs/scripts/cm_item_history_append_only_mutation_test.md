# cm_item_history_append_only_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-15 |
| Last modified | 2026-12-15T22:45:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Cases](#cases)
- [Paired mutations](#paired-mutations)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)

## Overview
The paired **§1.1** meta-test for [`cm_item_history_append_only.sh`](cm_item_history_append_only.md) —
the `CM-ITEM-HISTORY-APPEND-ONLY` gate. It builds real git repositories holding real SQLite databases
(§11.4.289: no doubles), runs the real gate on each, then re-runs every case against one-place mutant
copies of the gate. A mutant must change the verdict of the case named as its killer; mutants that make
the gate stricter than the rules are killed by the golden-FALSE cases (the §11.4.201(1) guard).

## Cases
| Case | Shape | Expected exit |
| --- | --- | --- |
| H1 | vehicle appends two rows in two commits | 0 |
| H2 | vehicle edits a Reopened row's `on_date`, then appends | 1 |
| H3 | an edit only in the working tree | 1 |
| H4 | vehicle deletes a row | 1 |
| H5 | the genuine `correct-history-evidence` pair | 0 |
| H6 | the same pair with the audit row naming the wrong old value | 1 |
| H7 | the same shape on a Reopened (non-closure) row | 1 |
| H8 | an edit and its restore in two commits, a row appended (review r2 F3 shape) | 0 |
| H9 | a row inserted into a gap below the base high-water mark | 1 |
| H10 | the table rebuilt without its `reason` column | 1 |
| H11 | no database in the repository | 3 |
| H12 | a database in a directory that is not a git work tree | 2 |
| H13 | the base blob at the database path is not an SQLite file | 2 |
| H14 | on the trunk, the last commit edits a row | 1 |
| H15 | on the trunk, the edit two commits back, `--base` names the commit before it | 1 |
| H16 | a column added (schema migration) and a row appended | 0 |
| H17 | review r2's HR1 on a copy of the REAL tracked database (row 1310 `on_date`) | 1 |
| H17b | the same real database with one row appended | 0 |
| H18 | `--base` names no commit | 2 |
| H20 | the database tracked at HEAD and gone from the working tree | 1 |
| H21 | the `.db` file byte-identical to HEAD, the edit only in its `-wal` file | 1 |
| H22 | vehicle removes the database from the repository | 1 |
| H23 | vehicle rebuilds `item_history` with a duplicated id | 2 |
| H24 | HEAD shares no history with the trunk; no database anywhere | 3 |
| H25 | HEAD shares no history with the trunk; only the trunk tip holds the database | 2 |
| H26 | HEAD shares no history with the trunk; HEAD holds the database | 2 |

H17/H17b read the real `docs/workable_items.db` at HEAD of the repository two levels up with
`git cat-file`; when it is not tracked there they are reported `SKIPPED` by name, never passed.
There is no H19 (the number was not used).

## Paired mutations
GM0 (identity) and GMN (control needle switched off alone) are recorded equivalent and asserted to
change no case. A name ending in `N` also switches the control needle off, so the fixture case, not the
needle, has to catch the mutant.

| Mutant | Change | Killed by |
| --- | --- | --- |
| GM1 / GM1N | in-place edit check off | H2 (needle on: BLIND) / H2 H3 H14 H15 H17 |
| GM2N | deletion check off | H4 |
| GM3N | high-water-mark check off | H9 |
| GM4N | dropped-column check off | H10 |
| GM5N | correction: old value not checked | H6 |
| GM6N | correction: closure event not required | H7 |
| GM7N | correction never accepted | H5 |
| GM8N | added columns compared too | H16 |
| GM9 | working tree never compared | H3 H20 H21 |
| GM10 | `-wal` file ignored | H21 |
| GM11 | trunk merge-base ignored | H2 |
| GM12 | first-parent fallback removed | H14 |
| GM13 | absent database reported as PASS | H11 |
| GM14 | `--base` ignored | H15 H18 |
| GM15 | database removed at HEAD is only a note | H22 |
| GM16 | working-tree database removal not failed | H20 |
| GM17 | comparator error mapped to PASS | H23 |
| GM18 | SQLite-header check on the base blob removed | EQUIVALENT (the comparator's own "file is not a database" error makes H13 BLIND anyway) |
| GM19 | base not consulted before the SKIP decision | H22 |
| GM20 | trunk tip not consulted when there is no merge-base | H25 |
| GM21 | SKIP never taken when there is no merge-base | H24 |
| GM22 | a missing merge-base not reported | H25 H26 |

## Prerequisites
- `bash`, `git` 2.x, `python3` with the `sqlite3` module, `mktemp`, `cmp`.

## Usage examples
```bash
bash scripts/gates/cm_item_history_append_only_mutation_test.sh
```

## Edge cases
- **Fixture setup failure** → the harness exits 2 naming the step; it never skips a case silently.
- **Mutant target text not found exactly once** → the harness exits 2, rather than counting an unapplied
  mutation as caught.
- **Exit 0 requires both halves**: every case at its expected exit code and every mutant killed by its
  named killer (or, for an equivalent mutant, no case changed).

## Internal behaviour
git runs with the system and global configuration switched off (`GIT_CONFIG_NOSYSTEM=1`,
`GIT_CONFIG_GLOBAL=/dev/null`), with hooks and signing disabled, and `GIT_CEILING_DIRECTORIES` stops
repository discovery above the scratch directory. Every fixture and mutant copy lives in a private
`mktemp -d` that is removed on exit; the real repository is only read.

## Related scripts
- [`cm_item_history_append_only.sh`](cm_item_history_append_only.md) — the gate under test.
- `config/constitution_rules_sweep.tsv` — the sweep row that names this pair.
- `scripts/gates/gate_mutation_class_coverage.tsv` — the pair is declared `condition`.

**Last verified:** 2026-12-15 — see the round-3 evidence in
`docs/qa/gates_main_7d2677ed_2026-12-09/README.md`.
