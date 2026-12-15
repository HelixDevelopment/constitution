# cm_item_history_append_only.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-15 |
| Last modified | 2026-12-15T22:45:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)

## Overview
The `CM-ITEM-HISTORY-APPEND-ONLY` gate. The `item_history` table of the workable-items database
(`docs/workable_items.db`, the single source of truth of §11.4.93) holds the audit trail of every item:
opened, updated, reopened (§11.4.34, the rows §11.4.55's reopen counts are taken from) and closed. An
audit trail is only worth something if it is append-only, the same principle §11.4.113 applies to git
history.

Review round 2 of the `vehicle/gates-main` branch (finding F3, mutant HR1) showed that nothing enforced
this: row 1310 of the real database had its `on_date` changed in place, and every existing gate and
`workable-items validate` still passed. This gate closes that gap.

| Id | Class | Asserts |
| --- | --- | --- |
| `C0` | instrument | control needle: the SAME comparator is run on synthetic databases and must report an in-place edit, a deletion, an insert below the high-water mark and a forged evidence correction, and must accept a clean append and a genuine correction; otherwise BLIND |
| `C1` | structural | the root is a git work tree, and the database exists at HEAD, in the working tree or at the base; absent from all three → exit 3 SKIP, never PASS |
| `C2` | condition | every comparison (BASE → HEAD, HEAD → working tree) holds rules R1–R4 |

Rules, checked on the rows that exist at the older side of each comparison:

- **R1** no such row is deleted;
- **R2** no such row is edited in place (every column that exists on both sides is compared with
  SQLite's own typing), except the sanctioned evidence correction;
- **R3** no new row has an id at or below the older side's highest id;
- **R4** no column of the table is dropped.

The one sanctioned in-place edit is the pair written by `workable-items correct-history-evidence`: the
`evidence_path` of a closure row (Fixed, Implemented, Completed or Obsolete) changes, and the newer side
holds an appended `Updated` row by `AI` whose reason is exactly
`evidence-corrected history_id=<id> event=<event> old=<Go %q of the old value's snippet>` (optionally
followed by ` reason=<text>`) and whose `evidence_path` is the new value.

**Base.** In order: `--base REV`; else the merge-base of HEAD and the trunk ref (`--trunk`, default
`main`) when it differs from HEAD (a vehicle branch is judged on its whole net change since it left the
trunk); else HEAD's first parent (on the trunk: the net change of the last commit or merge); else none.

**Why net comparison and no allowlist.** The legal correction on the branch that introduced this gate is
a restore: row 1310 is back to its base value and row 1361 is appended, so comparing only the rows that
exist at the base sees no change and needs no exception. An allowlist keyed by history id would be a
standing licence for that id to differ, which is the bypass this gate removes. The cost: an edit made in
one commit and undone in a later commit of the same range is not seen.

## Prerequisites
- `bash`, `git` 2.x, `python3` with the `sqlite3` module, `mktemp`, `cmp`, `od`, `head`, `tr`.
- A project root that is a git work tree. A project with no workable-items database is out of scope
  (SKIP).

## Usage examples
```bash
# the pre-build / sweep check (base = merge-base of HEAD and main, else HEAD^1)
bash scripts/gates/cm_item_history_append_only.sh

# judge a longer range on the trunk
bash scripts/gates/cm_item_history_append_only.sh --base v73.4

# another project, committed state only
bash scripts/gates/cm_item_history_append_only.sh --root /path/to/project --no-worktree --quiet
```

## Edge cases
- **No database at HEAD, in the working tree or at the base** → exit 3 SKIP.
- **A vehicle that removes the database** (tracked at the base, absent at HEAD and in the working tree)
  → FAIL. The base is resolved before the SKIP decision; the first version of this gate decided SKIP
  first and reported this case as SKIP. The paired test found it (case H22, mutant GM15) before the gate
  was committed.
- **Database tracked at HEAD and gone from the working tree** → FAIL.
- **An edit that lives only in the working tree's `-wal` file** (the `.db` file itself byte-identical
  to HEAD) → FAIL: the working-tree copy is judged together with its `-wal` file.
- **HEAD shares no history with the trunk** → BLIND, unless the database is absent at HEAD, in the
  working tree and at the trunk tip, in which case SKIP. Name the base with `--base`.
- **`--base` names no commit** → BLIND.
- **The blob at the database path is not an SQLite file** (an LFS pointer, a corrupt blob) → BLIND.
- **A duplicated id or an unreadable table** → the comparator errors and the gate is BLIND, never PASS.
- **A schema migration that adds a column** → allowed; values of a new column for old rows are not
  judged (honest boundary 5 in the script header).

## Internal behaviour
1. Clears the caller's repository-locating `GIT_*` variables (the house hermeticity prelude).
2. Writes the Python comparator to a private `mktemp -d` and runs its self-test (`C0`).
3. Resolves HEAD and the base, decides SKIP or continue (`C1`).
4. Extracts the base and HEAD blobs with `git cat-file blob` (checking the SQLite header) and compares
   them; copies the working-tree database with its `-wal` file and compares it with HEAD. Byte-identical
   blobs are reported and not opened.
5. Read-only over the project: the project's own database is never opened, only copies of it.

Exit codes: 0 PASS, 1 FAIL, 2 BLIND, 3 SKIP, 64 usage.

## Related scripts
- [`cm_item_history_append_only_mutation_test.sh`](cm_item_history_append_only_mutation_test.md) — the
  paired §1.1 meta-test.
- `config/constitution_rules_sweep.tsv` — the §11.4.32 sweep row that runs the gate.
- `scripts/workable-items/cmd/workable-items/correct_evidence.go` — the only sanctioned in-place edit
  of `item_history`; the gate rebuilds its audit-row text.
- `scripts/gates/cm_workable_items_db_present.sh`, `scripts/gates/cm_workable_items_db_tracked.sh` —
  the sibling §11.4.93 / §11.4.95 gates.

**Last verified:** 2026-12-15 — see the round-3 evidence in
`docs/qa/gates_main_7d2677ed_2026-12-09/README.md`.
