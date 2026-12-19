# cm_item_history_append_only.sh

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-15 |
| Last modified | 2026-12-19T00:00:00Z |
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
| `C0` | instrument | control needle: the SAME comparator is run on synthetic databases and must report an in-place edit, a deletion, an insert below the high-water mark, a forged evidence correction and an audit row of another item, and must accept a clean append, a genuine correction and a double correction; otherwise BLIND |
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
the table's `correction_audit_prefix` (today `evidence-corrected history_id=<id> event=<event> old=`; the gate and the engine both read it from `history_effects.json`, the `updated_rows` pattern uses the token `{correction_audit_prefix}`) followed by `<Go %q of the old value's snippet>` (optionally
followed by ` reason=<text>`) and whose `evidence_path` is the new value. Every condition is checked on
its own: the audit row belongs to the corrected row's item, is an `Updated` row, is by `AI`, carries the
expected reason exactly, is appended (above the older side's highest id), and the pair changes
`evidence_path` and no other column. Each audit row is used at most once.

Several corrections of one row inside one judged range form a **chain** (review r4): each audit row names
the value before its step (`old=...`) and carries the value after it, and the chain must run from the older
side's value to the newer side's value. A correction followed by a plain edit of the same row breaks the
chain and is a violation. A non-text `evidence_path` or reason (a BLOB, a number) is never written by
`correct_evidence.go`; the comparator treats it as a violation and never crashes on it.

**Engine preconditions (review of 91356a6a, F1).** A correction is accepted only if the command could have
written it. Beside the audit-row text above, every step needs all of the following; each mirrors a check in
`correct_evidence.go` or `recordHistory`:

| Engine rule | What the gate requires |
| --- | --- |
| `TrimSpace(--evidence-path)` is not empty | the audit row's `evidence_path` is not empty and carries no surrounding blank |
| an argument cannot hold a NUL byte | no NUL in the evidence path, the row value or the reason |
| `--history-id` is above 0 | the corrected row's id is above 0 |
| `requireEvidencePath` | the value the row now cites names a non-empty regular file or a non-empty directory (symlinks followed); a relative path is joined to the directory of the database, or to its parent when that directory is `docs` |
| the item exists and is closed | the item is in `items` (a `Fixed` row wins over an `Issues` row) with a terminal status in the older or newer database, or a later appended `Reopened` row shows it was closed when corrected. With no `items` table in either database this rule cannot be judged |
| the reason tail | empty, or ` reason=<r>` where `r` is non-empty and already trimmed |
| `recordHistory` | `on_date` is a `YYYY-MM-DD` date, `occurred_at` is NULL, `occurred_at_source` is `UNKNOWN` or NULL |

Limits of the evidence check: only the final value of a chain is checked for existence; the engine's
`WORKABLE_ITEMS_EVIDENCE_ROOT` override is ignored; and evidence that is removed after a genuine correction
turns that correction into a violation while it is inside the judged range.

**Partial ref reads are BLIND (review of 91356a6a, F2).** git can drop or serve a stale ref and still exit 0.
Without `--base` the gate is BLIND when anything under `refs/` or `logs/` cannot be read, when `for-each-ref`
fails or prints a warning, when a listed trunk ref names no commit, when `git merge-base` fails other than
with "no common history", or when a line of the trunk reflog is not a reflog entry. A dangling symbolic ref
(normal after a prune) is not an error.

**Base.** In order:

1. `--base REV`.
2. Else the **oldest** merge-base of HEAD and the trunk tips, when it differs from HEAD (a vehicle branch is
   judged on its whole net change since it left the trunk). The trunk tips are the trunk ref as named
   (`--trunk`, default `main`) **and** every remote-tracking ref of that name (`refs/remotes/*/main`), so a
   clone with no local `main`, or with several upstreams, still finds the trunk (review r4 R3 (a)). A trunk
   ref that shares no history with HEAD is left out and named in a NOTE (H60), and the base description names
   only the refs that were used; when none of them shares history with HEAD (an orphan branch), the gate is
   **BLIND** (H59), and so it is when the merge-bases have no common ancestor (HEAD merges an unrelated
   history, H61). A path-like `--trunk` (`origin/main`, `main~1`) names one commit and no remote copies are
   added (H62).
3. When no trunk tip resolves at all, the gate is **BLIND**: it cannot tell where HEAD left the trunk, and it
   never falls back to HEAD's first parent, which would see only the last commit.
4. On the trunk itself (HEAD at or behind every tip), when HEAD is the tip of the local trunk branch: the
   previous tip of that branch from its reflog (`main@{1}`), when that is a strict ancestor of HEAD (not
   HEAD itself, H57; not a descendant left by a reset back, H50 H55). After a fast-forward landing of several
   commits that is the tip before the landing, so the whole landing is judged as one net change: an edit
   in one commit and its restore in a later commit of the same landing pass (review r4 R3 (b), (c)).
5. Else HEAD's first parent: no reflog (H54), a reset back (H55), no local trunk branch (H56), a previous
   reflog entry equal to HEAD (H57), or HEAD detached behind the local trunk tip (H58). Else none (a root
   commit).

**Which runs judge the trunk.** No landing seam runs this gate today. It is in the §11.4.32 sweep
(`scripts/verify-all-constitution-rules.sh`), which runs on a constitution pull
(`scripts/post_update_hook.sh` STEP 5e) and by hand, and no git hook is installed (§11.4.234). A trunk
commit made on its own, with no remote-tracking ref behind it and no reflog entry before it, is judged one
commit at a time, so an edit committed alone and followed by other commits is seen only by a run at that
commit. Wiring the gate into a landing seam is owed work (review r4 F4). `--base <rev>` judges any longer
range.

**Why net comparison and no allowlist.** The legal correction on the branch that introduced this gate is
a restore: row 1310 is back to its base value and row 1361 is appended, so comparing only the rows that
exist at the base sees no change and needs no exception. An allowlist keyed by history id would be a
standing licence for that id to differ, which is the bypass this gate removes. The cost: an edit made in
one commit and undone in a later commit of the same range is not seen.

## Prerequisites
- `bash`, `git` 2.x, `python3` with the `sqlite3` module, `mktemp`, `cmp`, `od`, `head`, `tr`, `dirname`.
- A project root that is a git work tree. A project with no workable-items database is out of scope
  (SKIP).

## Usage examples
```bash
# the pre-build / sweep check (base = oldest merge-base of HEAD and the main tips, else main@{1}, else HEAD^1)
bash scripts/gates/cm_item_history_append_only.sh

# judge a longer range on the trunk
bash scripts/gates/cm_item_history_append_only.sh --base v73.4

# another project, committed state only
bash scripts/gates/cm_item_history_append_only.sh --root /path/to/project --no-worktree --quiet
```

## Edge cases
- **The effects table is an argument, never the environment (review gm_s3 F1).** The table
  `scripts/workable-items/cmd/workable-items/history_effects.json` (the same file the engine embeds) is read from
  `--effects PATH`, default the tracked file. `CM_HISTORY_EFFECTS` in the environment is ignored, so a stray variable
  cannot soften a verdict. A caller-supplied table prints a `NOTE` line naming it; a missing file exits 2.
  The table also carries `correction_audit_prefix`, the audit grammar of `correct-history-evidence` (one `%d`, one `%s`),
  which the engine formats and this gate parses: renaming it in one place only turns the gate BLIND, never green.
- **No database at HEAD, in the working tree or at the base** → exit 3 SKIP.
- **A vehicle that removes the database** (tracked at the base, absent at HEAD and in the working tree)
  → FAIL. The base is resolved before the SKIP decision; the first version of this gate decided SKIP
  first and reported this case as SKIP. The paired test found it (case H22, mutant GM15) before the gate
  was committed.
- **Database tracked at HEAD and gone from the working tree** → FAIL.
- **An edit that lives only in the working tree's `-wal` file** (the `.db` file itself byte-identical
  to HEAD) → FAIL: the working-tree copy is judged together with its `-wal` file.
- **HEAD shares no history with any trunk tip** → BLIND, unless the database is absent at HEAD, in the
  working tree and at every trunk tip, in which case SKIP. Name the base with `--base`.
- **No trunk ref at all** (no local `main`, no `refs/remotes/*/main`) on a commit that is not a root →
  BLIND. Name the base with `--base` or the trunk with `--trunk`.
- **The trunk was reset back** (its reflog's previous tip is a descendant of HEAD, not an ancestor) → the
  reflog tip is not used; the base is HEAD's first parent.
- **A chain step whose intermediate value had surrounding blanks** → reported as a violation: the audit
  row stores the trimmed value and the next step's `old=...` quotes the untrimmed one (conservative, never a
  false PASS).
- **`--base` names no commit** → BLIND.
- **The blob at the database path is not an SQLite file** (an LFS pointer, a corrupt blob, an empty file) → BLIND.
  An empty file needs the header check: SQLite would open it as an empty database and the comparator would see no
  base history at all.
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

**Last verified:** 2026-12-16 — the base selection and the correction chain of review round 4, read from
`scripts/gates/cm_item_history_append_only.sh` in this worktree; see the round-4 evidence in
`docs/qa/gates_main_7d2677ed_2026-12-09/README.md`. 2026-12-15 — round 3.
