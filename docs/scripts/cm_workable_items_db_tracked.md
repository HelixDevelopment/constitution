# cm_workable_items_db_tracked.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T18:30:30Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)

## Overview
The `CM-WORKABLE-ITEMS-DB-TRACKED` gate for **§11.4.95**. The anchor states both the assertion and its
paired §1.1 mutation: *"`git ls-files docs/workable_items.db` returns non-empty if DB exists on disk +
`.gitignore` does NOT exclude it"* and *"paired §1.1 meta-test mutation adds the DB to `.gitignore` →
gate FAILs"*. §11.4.93 makes that database the single source of truth for workable items; §11.4.30
forbids versioning build artifacts — this database is the deliberate carve-out, so the carve-out is
gate-checked rather than assumed.

| Id | Class | Asserts |
| --- | --- | --- |
| `C0` | instrument | control needle: `git check-ignore` is shown to see a needle path the gate itself declares ignored |
| `C1` | structural | the database exists on disk; **absent → exit 3 SKIP**, never a PASS (nothing was verified) |
| `C2` | structural | the root IS the top of a git work tree (a nested path would judge the wrong repository) |
| `C3` | structural | the DB path is in the index (`git ls-files --error-unmatch`) |
| `C4` | structural | no ignore rule excludes it — evaluated with `git check-ignore --no-index` |

`--no-index` is load-bearing, not decoration: `git check-ignore` deliberately declines to report an
**already-tracked** path as ignored, so a default-mode check would return "not ignored" on exactly the
tree §11.4.95's mutation describes. The rules are what the anchor forbids, so the rules are what the
gate evaluates (§11.4.201(7)(c) — the path is part of the instrument).

## Prerequisites
- `bash`, `git` 2.x, `mktemp`.
- A project root that is the top of a git work tree and holds `docs/workable_items.db`
  (overridable with `--db`).

## Usage examples
```bash
# the pre-build check
bash scripts/gates/cm_workable_items_db_tracked.sh

# another root / another database path
bash scripts/gates/cm_workable_items_db_tracked.sh --root /path/to/project --db docs/other.db

# quiet
bash scripts/gates/cm_workable_items_db_tracked.sh --quiet
```

## Edge cases
- **No database on disk** → exit 3 (SKIP), message `⏭ SKIP`. A project that does not keep the §11.4.93
  database is out of this gate's scope; reporting PASS would claim a verification that never happened.
- **Database present but never `git add`ed** → `C3` FAILs. `git ls-files` is index truth, so a
  working-tree-only database (the state that loses the SSoT on a fresh clone) is caught.
- **Database tracked AND matched by a `.gitignore` rule** → `C4` FAILs. This is the anchor's own
  mutation; git keeps serving the tracked copy, so `C3` alone cannot see it.
- **Root inside a work tree but not its top** → exit 2 (BLIND), never a verdict: `git ls-files` would
  answer for the outer repository and the answer would be about a different tree.
- **`git check-ignore` erroring** (unknown revision of behaviour, permission problem) → exit 2, never
  an assumed "not ignored".

## Internal behaviour
1. Clears the caller's repository-locating `GIT_*` variables (the house hermeticity prelude) so the
   verdict cannot be steered by the invoking shell.
2. Certifies the ignore instrument against a scratch needle + scratch excludes-file.
3. Evaluates `C1`, `C2`, `C3`, `C4` in order; `FAILN` drives the exit code. Read-only: no `git add`,
   no checkout, no worktree write.

## Related scripts
- `scripts/gates/cm_workable_items_db_tracked_mutation_test.sh` — the paired §1.1 meta-test (5 golden
  cases against real scratch git repositories, 4 mutants, all caught).
- `scripts/gates/cm_workable_items_db_present.sh` — the sibling §11.4.93 gate (present + intact +
  schema-current).
- `tests/gates/test_workable_items_db_sidecars_ignored.sh` — the complementary test that the WAL/SHM
  sidecars ARE ignored while the database itself is not.

**Last verified:** 2026-12-06 — gate exit 0 on this repository; mutation test `SUMMARY pass=10 fail=0`,
`MUTATION PAIR VALID`.
