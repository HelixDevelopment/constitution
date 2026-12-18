# scratch_root.sh / scratch_root.py — Companion Guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-18 |
| Last modified | 2026-12-18T12:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage examples](#usage-examples)
- [The location rule](#the-location-rule)
- [Arguments and environment](#arguments-and-environment)
- [Exit-code contract](#exit-code-contract)
- [Cleanup and the descendant stop](#cleanup-and-the-descendant-stop)
- [Edge cases](#edge-cases)
- [Tests](#tests)
- [Related scripts](#related-scripts)

## Overview

`scripts/lib/scratch_root.sh [--copy] [--skip-undeclared] PREFIX NEED_BYTES` prints a fresh private directory for a test and
`scripts/lib/scratch_root.py` is its Python front end (`make_base`, `make_copy_base`, `make_or_exit`). It is the ONE authority that
decides where a test puts its scratch data (§12.9: free-space floor, byte budget, no clone in scratch). Nothing is created while the
location is being chosen (no probing `mkdir`), and no host path is hard-coded: the work-data location and the floor are declared data.

## Usage examples

```bash
# scratch: small temp data; the operator's TMPDIR is kept when the location rule accepts it
d="$(HELIX_WORK_DIR=/data/work bash scripts/lib/scratch_root.sh mytest_ 268435456)" || exit $?
# copy: an isolated checkout copy (a shared clone, a worktree); goes only to <work>/copies, never to TMPDIR
c="$(HELIX_WORK_DIR=/data/work bash scripts/lib/scratch_root.sh --copy mycopy_ 1073741824)" || exit $?
```

```python
import scratch_root
base = scratch_root.make_or_exit("mytest_", 1 << 28, skip_undeclared=True)   # exit 1 refused, 2 BLIND, 77 SKIP
```

## The location rule

A candidate location is resolved with `realpath -m` (symlinks followed, relative paths anchored) and is REFUSED, without a fallback
to a different location of the same class, when it lies under `/tmp` (a sandbox puts a tmpfs there), under the PASSWD home (the
`getent` home of the effective uid, resolved the same way; never `$HOME`), or inside this repository checkout. The prefix test is by
path component: `/home/a2` is not under `/home/a`. A location the caller DECLARED as the work-data location (`HELIX_WORK_DIR`, the
first line of `HELIX_WORK_DIR_FILE`, the colon list `HELIX_WORK_VOLUMES`) is exempt from the home and checkout checks, with two limits:
`/tmp` stays refused, and a declared root inside the checkout is accepted only as the gitignored `.helix/work` area (R4-3). A relative
declared root is ignored. Scratch mode tries TMPDIR first (anchored, resolved, validated), then `<root>/tmp` of each declared root in
order; copy mode never uses TMPDIR and uses `<root>/copies`.

## Arguments and environment

| Name | Meaning |
| --- | --- |
| `--copy` | isolated checkout copy: only `<declared root>/copies` |
| `--skip-undeclared` | when no acceptable location exists, print `SKIP reason=work_dir_undeclared` and exit 77 instead of 2 (units judged by the full-suite runner) |
| `PREFIX` | non-empty, no slash |
| `NEED_BYTES` | non-negative integer byte budget that must fit above the floor |
| `HELIX_WORK_DIR`, `HELIX_WORK_DIR_FILE`, `HELIX_WORK_VOLUMES` | the declared work-data location(s), tried in that order |
| `STORAGE_FLOOR_MIN_BYTES`, `STORAGE_FLOOR_PCT` | the declared floor; the environment wins over `config/scratch_work.conf`; none declared means exit 2 (no invented default) |

## Exit-code contract

| Code | Meaning |
| --- | --- |
| 0 | a directory was printed |
| 1 | refused: the free-space floor is not met or the budget does not fit above it |
| 2 | BLIND: usage error, no acceptable location, no passwd home, no declared floor, a failing space measurement, or a declared root whose nearest existing ancestor is not a writable directory |
| 77 | only with `--skip-undeclared`: no work-data location is declared (SKIP, reason `work_dir_undeclared`) |

## Cleanup and the descendant stop

The caller owns removal. `scratch_root.py` removes every directory it made at normal exit and on SIGTERM, SIGINT and SIGHUP (exit
128+n). Before removing, it stops the process's descendants: it walks the parent chain recursively from `/proc` (zombies skipped, own
uid only), sends SIGTERM to each pid, waits up to 15 s for them to finish their own cleanup, then sends SIGKILL to what is left.
It signals single pids only, never a process group (§11.4.263). Limits: a process that was reparented earlier (a double fork)
cannot be reached, and SIGKILL of the process itself leaves its directories in the work-data area (never in the checkout).

## Edge cases

Symlinked passwd home, a symlink leading into `/tmp`, `TMPDIR` equal to the home, the checkout or `/tmp` itself, a missing passwd
entry, a failing `df`, an unwritable declared root (`/proc/1/x`) and a root inside the checkout are all covered by cases in
`tests/lib/test_scratch_root.sh`.

## Tests

`tests/lib/test_scratch_root.sh` (location rule, floor, budget, exit codes), `tests/lib/test_scratch_root_py.py` (cleanup, signals,
descendant stop: recursion, single pids, grace, SIGKILL pass) and `tests/lib/test_scratch_root_mutations.py` (hand-written reviewer
mutants plus mechanically derived single-point mutants of every exit code, return code and comparison; a survivor that is not listed as
equivalent with a reason fails the run).

## Related scripts

[`storage_budget.md`](storage_budget.md), [`helix_work_dir.md`](helix_work_dir.md),
[`../guides/work_data_and_storage_guide.md`](../guides/work_data_and_storage_guide.md), [`../faq/work_data_and_storage_faq.md`](../faq/work_data_and_storage_faq.md).
