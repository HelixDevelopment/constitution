# Step 2 — the tracker works in the consumer

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T15:29:59Z |
| Status | active |

## Table of contents

- [2a — the consumer has NO tracker state](#2a-the-consumer-has-no-tracker-state)
- [2a — BROKEN: `validate` anchors evidence paths to the process CWD, not to the DB](#2a-broken-validate-anchors-evidence-paths-to-the-process-cwd-not-to-the-db)
- [2b — `add` then `validate` works (scratch copy; the live DB is never mutated)](#2b-add-then-validate-works-scratch-copy-the-live-db-is-never-mutated)
- [Verdict](#verdict)

Raw captures: `raw/02*.log`.

## 2a — the consumer has NO tracker state

Measured in `/mnt/DATA1TB/projects/llm_catalog`:

```text
ABSENT:  docs/workable_items.db
ABSENT:  workable_items.db
ABSENT:  docs/Issues.md
ABSENT:  docs/Issues_Summary.md
ABSENT:  docs/Fixed.md
```

The only `workable_items.db` in the tree is the **constitution submodule's own**
(`submodules/constitution/docs/workable_items.db`). Setup seeds no tracker for the consumer, and
every `workable-items` verb requires an explicit `--db <path>` (there is no default and no
project-root discovery), so a consumer has no out-of-the-box tracking.

The CLI surface in the brief also does not match the shipped binary:

```text
ABSENT:  scripts/workable-items/workable-items   (no wrapper; the binary is scripts/workable-items/bin/workable-items)
top-level `list` subcommands: 0                  (report --db is the read verb; there is no `list`)
```

## 2a — BROKEN: `validate` anchors evidence paths to the process CWD, not to the DB

The same DB, the same binary, two working directories — opposite verdicts:

| cwd | verdict | exit |
| --- | --- | --- |
| `/home/milosvasic/Projects/constitution` (the DB's own tree) | `validate: OK — 616 items, all invariants satisfied` | 0 |
| `/mnt/DATA1TB/projects/llm_catalog` (the consumer) | `validate: 173 violation(s):` | 1 |

All 173 are the same class, and the message names the cause itself:

```text
- CON-636 [Fixed/section]: investigation_state root-cause-found-with-evidence: evidence
  "docs/qa/con-636/VERIFICATION.md" does not resolve (well-formed path, but nothing exists there;
  resolved to "/mnt/DATA1TB/projects/llm_catalog/docs/qa/con-636/VERIFICATION.md")
```

The item's evidence path is relative to the **constitution**, but the validator resolved it against
the **consumer**. 173 `does not resolve` hits from the consumer cwd, 0 from the constitution cwd
(`raw/02a_validate_full_consumer_cwd.log` vs `raw/02a_validate_control.log`).

This is a §11.4.201(1) **false-positive refusal / FAIL-bluff generator**: any wrapper, CI job or
consumer that runs the validator from anywhere but the DB's own root gets a wall of fabricated
"closure evidence does not resolve" failures that outrank the real ones. The control is decisive —
the identical DB validates clean from its own root.

## 2b — `add` then `validate` works (scratch copy; the live DB is never mutated)

Run against a `/tmp` copy, per the §11.4.6/§9.2 discipline the tool's own tests use:

```text
scratch: /tmp/lpv74/scratch.db  sha256 007921a1…
add: created CON-652 (Task, status=Queued) in Issues
add exit: 0
validate: OK — 617 items, all invariants satisfied
live sha256 now: 007921a1…   (unchanged — the live DB was never written)
```

`add` auto-allocated `CON-652`, i.e. the id prefix came from the constitution's own release prefix.
A consumer's prefix would come from the clone-directory name unless `--prefix` is passed (§11.4.54
EXTENSION) — relevant, and *unproven here* because the consumer has no DB to add to.

## Verdict

| Check | Command (from the consumer) | Exit | Verdict |
| --- | --- | --- | --- |
| Tracker DB exists in the consumer | `ls docs/workable_items.db` | n/a | **ABSENT** — tracker not initialised |
| `validate` of the only DB present | `bin/workable-items validate --db submodules/constitution/docs/workable_items.db` | 1 | **FAIL (instrument defect)** — 173 fabricated violations; the same DB is OK from its own root |
| Same validate, control cwd | (same command, cwd = constitution root) | 0 | PASS — 616 items |
| `add` + `validate` round-trip | `add Task normal --db /tmp/scratch.db …` then `validate` | 0 / 0 | PASS — 616 → 617 items |
