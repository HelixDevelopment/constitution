# cm_item_history_append_only_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-15 |
| Last modified | 2026-12-19T00:00:00Z |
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

Review round 4 cases. Each condition of the sanctioned correction has its own negative case (R2), and each trunk
source and landing shape of the base selection has its own case (R3). In H27 to H36 the vehicle changes row 2's
`evidence_path` to `docs/qa/new.txt` and appends one audit row; only the named field of that audit row is wrong.

| Case | Shape | Expected exit |
| --- | --- | --- |
| H27 | audit row of another item (`atm_id` differs) | 1 |
| H28 | audit row not written by `AI` | 1 |
| H29 | audit row's `evidence_path` is not the new value | 1 |
| H30 | the base already holds a matching audit row; the vehicle edits the row and appends none | 1 |
| H31 | a genuine correction pair that also changes the row's `reason` from NULL to `tampered` | 1 |
| H32 | audit row is not an `Updated` row | 1 |
| H33 | audit `reason` runs on past the prefix with no ` reason=` separator | 1 |
| H34 | audit `reason` names another event | 1 |
| H35a / H35b / H35c | a genuine correction on an `Implemented` / `Completed` / `Obsolete` row | 0 |
| H36 | audit `reason` names another row | 1 |
| H37 | two corrections of one row inside one judged range (a chain) | 0 |
| H38 | a correction, then a plain edit of the same row | 1 |
| H39 | a blank added to `evidence_path` with no audit row | 1 |
| H40 / H41 | no local trunk branch; only `origin/main` / `github/main`; an edit then an append | 1 |
| H42 | no trunk ref anywhere, HEAD on a vehicle | 2 |
| H43 | a fast-forward landing of an edit and an append onto the trunk | 1 |
| H44 | a fast-forward landing of an edit and its restore (net zero) | 0 |
| H45 | unpushed commits on the trunk, `origin/main` behind them: an edit, then an append | 1 |
| H46 | the same, the edit restored | 0 |
| H48 | detached HEAD at the vehicle tip | 1 |
| H49 | trunk tips disagree: `github/main` at the base, `main` and `origin/main` at the edit | 1 |
| H50 | the trunk reset back over an edit commit (the reflog's previous tip is not an ancestor of HEAD) | 0 |
| H51 | a BLOB `evidence_path` in the base, corrected to text | 1 |
| H52 | a BLOB audit `reason` | 1 |
| H53 | the base blob at the database path is an empty file | 2 |
| H54 | on the trunk with no reflog (expired); the last commit edits a row | 1 |
| H55 | the trunk reset back to an edit commit (the reflog's previous tip is a descendant) | 1 |
| H56 | no local trunk branch; HEAD detached at `origin/main`, whose last commit edits a row | 1 |
| H57 | the trunk reflog's previous entry is HEAD itself (built with `git reflog delete`) | 1 |
| H58 | HEAD detached in the middle of the trunk, the local trunk ahead of it: judged by its first parent, which only appended | 0 |
| H59 | HEAD shares no history with the trunk (an orphan branch) | 2 |
| H60 | one trunk ref (`x/main`) sits on an unrelated root, the local trunk does not: that ref is left out with a NOTE and the vehicle is judged | 1 |
| H61 | HEAD merges an unrelated history, with `main` in one history and `origin/main` in the other: the merge-bases have no common ancestor | 2 |
| H62 | `--trunk origin/main` (a path-like name names one commit); a remote `x` carries a branch named `origin/main` at the older base commit, which is not added | 0 |

H54 to H62 give every branch of the base selection that had no case its own case (review round 4, R3
class): every condition of the trunk branch (H54 to H58), no shared history (H59), one trunk ref with no shared
history (H60), merge-bases with no common ancestor (H61) and the path-like `--trunk` guard (H62). The first GREEN run of the round-4 test showed that H14 no longer reaches the first-parent
fallback: the reflog branch answers it first, so GM12 survived. git writes no reflog entry for a no-op
ref update (measured with git 2.53: `reset --hard HEAD`, `update-ref` to the same value, `checkout -B`
and `branch -f` each left the reflog unchanged), so H57 builds the state the way it can occur: the trunk
is reset back and forward again, and the middle reflog entry is deleted.

There is no H47 (the number was not used).

H17/H17b read the real `docs/workable_items.db` at HEAD of the repository two levels up with
`git cat-file`; when it is not tracked there they are reported `SKIPPED` by name, never passed.
There is no H19 (the number was not used).

Cases for the review of 91356a6a. The fixtures create the evidence files their corrections cite.

| Case | Shape | Expected exit |
| --- | --- | --- |
| H80 to H82 | a "correction" that erases the closure evidence (empty, NULL, blank value) | 1 |
| H83 to H85 | the new evidence path is absent, an empty file, an empty directory | 1 |
| H86 / H87 | the evidence is a non-empty directory / an absolute path | 0 |
| H88, H91 | a NUL byte in the evidence path / in the reason | 1 |
| H89 / H90 | an empty / an untrimmed reason tail | 1 |
| H92 to H94 | the audit row carries a time-stamped `on_date`, an `occurred_at`, a non-`UNKNOWN` source | 1 |
| H95 | `occurred_at_source` NULL (a row older than the column) | 0 |
| H96 / H98 | the item is not closed / not in `items` | 1 |
| H97, H99, H100 | the item is closed; reopened after the correction; has a `Fixed` and an `Issues` row | 0 |
| H101 | the `Fixed` row is open and only the `Issues` row is closed | 1 |
| H102 / H103 | a database outside `docs/`: evidence resolves against its own directory | 0 / 1 |
| H104 | control for H105 to H109: intact refs, a deletion | 1 |
| H105 to H109 | a remote-tracking trunk ref that is garbage, empty, unreadable, in an unreadable directory, or names a missing object | 2 |
| H110 | a dangling symbolic ref is not a partial read | 1 |
| H111 | a garbage local trunk ref | 2 |
| H112 / H113 | the trunk reflog is unreadable / holds a garbage line | 2 |
| H114 | HEAD's own ref is garbage: BLIND, never SKIP | 2 |
| ENG1 / ENG2 | the real engine is built, makes a padded correction on a real database; the same pair forged to erase the evidence | 0 / 1 |

ENG1 and ENG2 need a `go` toolchain; without one they are reported `SKIPPED` by name, never passed.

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
| GM12 | first-parent fallback removed | H54 H55 H56 H57 (H14 until round 4) |
| GM13 | absent database reported as PASS | H11 |
| GM14 | `--base` ignored | H15 H18 |
| GM15 | database removed at HEAD is only a note | H22 |
| GM16 | working-tree database removal not failed | H20 |
| GM17 | comparator error mapped to PASS | H23 |
| GM18 | SQLite-header check on the base blob removed | H53 (recorded equivalent until round 4, see below) |
| GM19 | base not consulted before the SKIP decision | H22 |
| GM20 | trunk tip not consulted when there is no merge-base | H25 |
| GM21 | SKIP never taken when there is no merge-base | H24 |
| GM22 | a missing merge-base not reported | H25 H26 |

Review round 4 mutants. AHR1N to AHR6N are the reviewer's round-3 mutants; the others were written for round 4.

| Mutant | Change | Killed by |
| --- | --- | --- |
| AHR1N | audit row's `atm_id` not compared | H27 |
| AHR2N | audit row's author not checked | H28 |
| AHR3N | chain end not compared with the new value | H29 H38 |
| AHR4N | an audit row may be used twice | EQUIVALENT (argued below) |
| AHR5N | audit rows looked for in the whole table, not only in the appended rows | H30 |
| AHR6N | other changed columns ignored when `evidence_path` is one of them | H31 |
| AHM1N | audit row's event type not checked | H32 |
| AHM2N | anything after the prefix accepted | H33 |
| AHM3N | expected reason always names `Fixed` | H35a H35b H35c |
| AHM7N | expected reason always names `Implemented` | H34 H5 |
| AHM4N | `Obsolete` dropped from the closure events | H35c |
| AHM5N | expected reason always names row 3 | H36 H5 |
| AHM6N | the type check on the audit `reason` removed | H52 |
| CW2N | the chain does not advance after a step | H5 H37 |
| CW3N | a chain with no step accepted | H39 |
| GM23 | the judge's crash guard removed | EQUIVALENT alone (the type checks catch every non-text value) |
| GM24N | the type check on `evidence_path` values removed | H51 |
| GM2324 / GM23AHM6 | GM23 together with GM24N / AHM6N | H51 / H52 |
| BM1 | remote-tracking trunk refs not read | H40 H41 H45 H46 |
| BM2 | the trunk's previous tip not used after a fast-forward landing | H43 H44 |
| BM3 | no trunk ref is not BLIND | H42 |
| BM4 | the first trunk merge-base used, not the oldest | H49 |
| BM5 | the previous tip used without the ancestor check | H50 |
| BM6 | a previous tip equal to HEAD not excluded | H57 |
| BM7 | the previous tip used when HEAD is not the local trunk tip | H58 |
| BM8 | the local trunk branch not collected | H2 (1 to 2: no trunk ref, BLIND) |
| BM9 | no shared history with the trunk not reported | H59 |
| BM10 | a vehicle judged by its first parent, not the merge-base | H2 (1 to 0) |
| BM11 | BLIND when any trunk ref shares no history | H60 (1 to 2) |
| BM12 | merge-bases with no common ancestor not reported (the first parent is used) | H61 (2 to 0) |
| BM13 | a path-like `--trunk` also collects remote-tracking refs | H62 (0 to 1) |
| BM14 | an empty line from `for-each-ref` not skipped | EQUIVALENT: `for-each-ref --format='%(refname)'` prints one non-empty refname per ref |

The `|| [ -z "$OLDEST" ]` half of the merge-base test has no mutant of its own: `git merge-base --octopus` that
exits 0 always prints a commit, so the guard only keeps an empty value from being used. BM4 is also changed by
H61 (2 to 0); its named killer stays H49.

**AHR4N is equivalent.** An audit row's expected reason contains `history_id=<rid> event=`, so one audit row can
match steps of one row only. Every row id is judged once (`sorted(prow)` has no duplicates). One chain walk is a
single forward pass over the appended rows, so it never meets the same audit row twice. The `used` set is a second
fence that no reachable input exercises.

**GM18 re-derived (round 4): it was not equivalent.** Rounds 1 to 3 recorded GM18 (SQLite-header check removed) as
equivalent, because the comparator's own error makes H13 BLIND anyway. That argument covered only a NON-EMPTY blob
that is not SQLite: `sqlite3` refuses it (`file is not a database`) and the gate maps the comparator error to BLIND.
It did not cover an EMPTY blob. SQLite opens an empty file as an empty database, the comparator finds no base history,
and the mutant gate PASSes. A hand-built fixture showed it on 2026-12-16: the real gate BLIND (exit 2), the GM18 copy
PASS (exit 0). H53 is that fixture, and it kills GM18.

Mutants for the review of 91356a6a: `EP1` to `EP14` each remove one engine precondition (killed by H80 to
H103 and H5), and `PR1` to `PR5` each remove one partial-ref check (killed by H105 to H114). The list of each
mutant's killers is in the test itself.

## Prerequisites
- `bash`, `git` 2.x, `python3` with the `sqlite3` module, `mktemp`, `cmp`; `go` for ENG1 and ENG2.
- The full run is long: every mutant re-runs every case.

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

**Last verified:** 2026-12-16 (revision 2) — see the round-4 evidence in
`docs/qa/gates_main_7d2677ed_2026-12-09/README.md`.

## Needle preflight (review gm_s4 F5-STALE)
Before any fixture is built the test reads its own mutant statements (`check_mutant`, `ct_mutant`, `ct_json_mutant`, `unit_mutant`,
`unit_equiv`, `seam_mut`; the shell's quoting rules decide where a statement ends) and checks every needle against its target: the
`old` text, the second replacement of `X_OLD2`, the `needle_rc=$?` marker of a needle-off mutant and the default-table line must each
occur exactly once in the gate, and a JSON snippet must change the shared table. Every stale needle is printed at once as
`FAIL: needle preflight: <mutant>: ...` and the run ends with exit 1 before a fixture exists. A needle that drifted from the code it
guards can therefore no longer abort the run half-way or hide as a mutant that tests nothing.

## `--effects` seam cases (GG6 to GG14)
`seam_mut` runs the real gate and a one-place mutant on the same root and the same changed table: the exits must differ. Cases:
GG6 (comparator reads the default table), GG7 (selftest reads the default table), GG8 (empty-reason check), GG9 (unknown-effect
check), GG11 (empty closure or terminal set); GG13 (`startswith(prefix)`, case H120) and GG14 (`ev not in CLOSURE`, case H121) are
case-based mutants. The PX prefix mutants assert the exact exit (1 or 2), not any non-zero exit.
