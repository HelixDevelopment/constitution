# check_upstream_fork_register.py — Companion Guide

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08T06:52:58Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [What is checked](#what-is-checked)
- [Exit codes](#exit-codes)
- [Edge cases and limits](#edge-cases-and-limits)
- [Related files](#related-files)

Source: `scripts/upstream_forks/check_upstream_fork_register.py`.

## Overview

Checks the third-party candidate register (`docs/third_party/upstream_fork_register.md`) and the machine
fork register (`docs/dependencies/upstream_forks.tsv`) so that neither can claim what the repository does
not hold. The fork-register schema is read from the §11.4.305 anchor at run time: the script carries no
copy of the clause (F) vocabularies or row-field list. When the anchor text takes a shape the parser does
not know, that part is BLIND, never a guess.

## Prerequisites

- `python3` (standard library only) and `git`.
- The register, its citation manifest (`docs/third_party/upstream_fork_register.sha256`), the item
  database `docs/workable_items.db`, and a `Constitution.md`. Until §11.4.305 lands on `main` the anchor
  part is BLIND; pass `--anchor` with a copy that has it to check that part too.
- Network access to github.com for the upstream probes, or `--offline`.

## Usage examples

```bash
# full check, anchor taken from this repository (BLIND while §11.4.305 is not on main)
python3 -I scripts/upstream_forks/check_upstream_fork_register.py

# anchor from another checkout (read-only), offline
python3 -I scripts/upstream_forks/check_upstream_fork_register.py --anchor /path/to/Constitution.md --offline

# after a deliberate evidence change: print the manifest the cited content needs (writes nothing)
python3 -I scripts/upstream_forks/check_upstream_fork_register.py --offline --print-manifest
```

Paths given relative are taken from `--repo` (default: the git top level of the current directory).

## What is checked

1. Controls first: the register's own path with a line range resolves; a fabricated path does not; the
   database has items and lacks a fabricated id; with network, `git/git` answers and a fabricated
   repository does not. A failed control gives BLIND. The anchor is reported too; when it is absent or
   unparseable, every other check still runs (any failure there gives FAIL, otherwise BLIND).
2. Evidence tokens: a normalised repository-relative path (no bare name, no `.` or `..` segment, no
   absolute path, no `~` range) to a tracked file, or a glob that matches at least one tracked file; a
   line range satisfies `1 <= start <= end <=` the file's line count.
3. Citation manifest: one `<sha256>  <token>` line per cited file or cited line range (globs expanded,
   the declared licence sources included). A cited token without an entry, a changed hash, a duplicate
   entry and an entry no row cites all fail. Every `SHA256SUMS` between a cited file and the repository
   root that lists the file must agree with it.
4. Rows: one table header; unique row ids; the same cell count as the header; exactly one item per row,
   in the database, not shared; the item's description binds it to the row (`Register row: TP-NN in
   <register path>`), and every item bound to a row of this register has that row (a deleted or swapped
   row fails); the Reproduction cell equals `<reproduction_state>` or `<reproduction_state> (surface
   <reproduction_surface>)` and the Investigation cell equals `investigation_state`, in full.
5. Licences: each Licence cell starts with the licence the declared "Licence sources" give for the row's
   first upstream (an SPDX id; a `NOASSERTION` answer is classified from the recorded first lines of the
   LICENSE file); sources that disagree on one repository fail.
6. TSV: the register's "Fork pins" count equals the TSV row count; each `# field <column> = <phrase>`
   line names a header column; header columns are unique; each data row's item is in the database and is
   an item of a register row; its evidence file's sha256 matches. With the anchor: every column maps to
   a phrase of the clause (F) row-field list and nothing of the list is left unmapped; each vocabulary
   value is in the anchor's set (`-` allowed except for the lifecycle state); no row is `security-private`.
7. Upstream repositories named `github.com/<owner>/<repo>` are probed with an anonymous, read-only
   `git ls-remote --heads` (timeout `--timeout`, default 30 s).

## Exit codes

| Code | Verdict | Meaning |
| --- | --- | --- |
| 0 | PASS | every check passed, upstream probes included |
| 1 | FAIL | at least one unresolved or inconsistent token |
| 2 | BLIND | a control failed, a source is unreadable, the anchor is absent or unparseable (every other check passing), or a probe timed out |
| 3 | PASS-OFFLINE | every local check passed; upstream reachability was not checked (`--offline`) |
| 64 | usage | bad arguments |

`--print-manifest` exits 0 after printing (or 2 when a control fails); it is not a check.

## Edge cases and limits

- It proves that cited content has not changed since the manifest was recorded and that states match
  the database; it does not prove that a cited line says what the row claims. That stays a review task.
- The manifest is written by a person after review (`--print-manifest` output); the checker never writes
  it. A manifest updated together with a tampered file passes: the diff review is the guard there.
- A path under a `third_party/` segment is skipped by some gates of this repository; this script lives
  in `scripts/upstream_forks/` for that reason.
- The database is opened read-only (SQLite URI `mode=ro`). Messages show repository-relative paths.

## Related files

- Test: `scripts/upstream_forks/tests/test_check_upstream_fork_register.sh` ([guide](test_check_upstream_fork_register.md))
- Real-register test: `scripts/upstream_forks/tests/test_real_upstream_fork_register.sh` ([guide](test_real_upstream_fork_register.md))
- Citation manifest: `docs/third_party/upstream_fork_register.sha256`
- Paired mutation evidence: `docs/qa/third_party_register_2026_12_07/checker_test_mutations.txt`
- Register: `docs/third_party/upstream_fork_register.md`; TSV: `docs/dependencies/upstream_forks.tsv`
