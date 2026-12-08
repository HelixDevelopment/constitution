# check_upstream_fork_register.py — Companion Guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08T05:26:20Z |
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
not hold. It started as the round-1 independent reviewer's fabricated-row check and was extended so the
fork-register schema is read from the §11.4.305 anchor at run time: the script carries no copy of the
clause (F) vocabularies or row-field list. When the anchor changes, the check follows it; when the anchor
text takes a shape the parser does not know, the result is BLIND, never a guess.

## Prerequisites

- `python3` (standard library only) and `git`.
- The register files, the item database `docs/workable_items.db`, and a `Constitution.md` that contains
  the §11.4.305 block. Until §11.4.305 lands on `main`, pass `--anchor` with a copy that has it.
- Network access to github.com for the upstream probes, or `--offline`.

## Usage examples

```bash
# full check, anchor taken from this repository (BLIND while §11.4.305 is not on main)
python3 -I scripts/upstream_forks/check_upstream_fork_register.py

# anchor from another checkout (read-only), with upstream probes
python3 -I scripts/upstream_forks/check_upstream_fork_register.py --anchor /path/to/Constitution.md

# offline: every local check, no upstream probe; exits 3 at best, never 0
python3 -I scripts/upstream_forks/check_upstream_fork_register.py --anchor /path/to/Constitution.md --offline
```

Paths given relative are taken from `--repo` (default: the git top level of the current directory).

## What is checked

1. Controls first: the register's own path with a line range resolves; a fabricated path does not; the
   database has items and lacks a fabricated id; the anchor parses; with network, `git/git` answers and a
   fabricated repository does not. Any failed control gives BLIND.
2. Register rows (`| TP-NN |`): unique ids; exactly one item id per row, existing in the database and not
   shared by another row; the Reproduction and Investigation cells start with the item's
   `reproduction_state` and `investigation_state`; every evidence token is a repo-relative path (or glob)
   to a tracked file, its line range fits the file, and its hash matches a `SHA256SUMS` in its directory.
3. TSV: each `# field <column> = <phrase>` line maps a column to a phrase of the clause (F) row-field
   list; every column has one, every phrase is used, and nothing of the list is left unmapped. Each data
   row's vocabulary columns hold a value of the anchor's set (`-` allowed except for the lifecycle state),
   no row is `security-private`, the item exists, and the evidence file's sha256 matches.
4. Upstream repositories named `github.com/<owner>/<repo>` in the register are probed with an anonymous,
   read-only `git ls-remote --heads` (timeout `--timeout`, default 30 s).

## Exit codes

| Code | Verdict | Meaning |
| --- | --- | --- |
| 0 | PASS | every check passed, upstream probes included |
| 1 | FAIL | at least one unresolved or inconsistent token |
| 2 | BLIND | a control failed, a source is unreadable, the anchor is absent or unparseable, or a probe timed out |
| 3 | PASS-OFFLINE | every local check passed; upstream reachability was not checked (`--offline`) |
| 64 | usage | bad arguments |

## Edge cases and limits

- It proves that cited files exist and that states match the database; it does not prove that a cited
  line says what the row claims. That stays a review task.
- A path under a `third_party/` segment is skipped by some gates of this repository; this script lives
  in `scripts/upstream_forks/` for that reason.
- The database is opened read-only (SQLite URI `mode=ro`).

## Related files

- Test: `scripts/upstream_forks/tests/test_check_upstream_fork_register.sh` ([guide](test_check_upstream_fork_register.md))
- Paired mutation evidence: `docs/qa/third_party_register_2026_12_07/checker_test_mutations.txt`
- Register: `docs/third_party/upstream_fork_register.md`; TSV: `docs/dependencies/upstream_forks.tsv`
