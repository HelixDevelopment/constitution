# test_custody_sweep_stash_index_unpatched_r23_regression.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

CON-160 regression guard for `stash_index_unpatched()` in `orchestration/custody_sweep.py` — review `fsfix6` m2,
reviewer mutants **Y12** and **Y14**.

Why it was needed: the r22 test's `EP2V` check only asserts that the refusal **message names the index content**. So
a mutant that reports a **DETERMINED** index difference as `None` (Y12), or a **git FAILURE** as `False` "no index
content" (Y14), survived r22 untouched. The function's return value is genuinely **three-valued**, and r22 was
testing the message rather than the value.

This file pins the value on real throwaway repositories:

| Case | Setup | Expected |
| --- | --- | --- |
| `IDX` | empty patch, index differs from the base | `True` |
| `WT` | non-empty patch (worktree-only stash) | `False` |
| `EQ` | empty patch passed for a stash whose index equals the base | `False` |
| `NONE` | patch bytes `None` (patch unmeasured) | `False` |
| `GITF` | `git diff` fails (PATH shim, rc 128), empty patch | `None` |

The distinction the pairs encode is the entire point: `False` means "the index is not the problem, look elsewhere"
and `None` means "this was not measurable". Collapsing `None` into `False` turns an instrument failure into a clean
answer — the §11.4.201(6) false-null shape, arriving here as a two-valued implementation of a three-valued contract.

## Prerequisites

- `bash`, real `git`, `python3`, `mktemp`.
- **The function imported from the real tool** — the suite imports `stash_index_unpatched` from
  `orchestration/custody_sweep.py` directly, rather than driving it only through the CLI. That is what lets `NONE`
  and `GITF` be reached deterministically.
- A PATH shim around `git` for the `GITF` case (`rc 128`), and a way to pass patch bytes as `None` for `NONE`.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_custody_sweep_stash_index_unpatched_r23_regression.sh
```

No flags, no documented environment variables. The `git-env-hermetic` unset prelude (14 `GIT_*` variables, list =
`CL_GIT_SCRUB_VARS`) runs at the top, so an enclosing hook's `GIT_DIR` cannot redirect the fixtures.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every case returned its expected value **and** the unmutated baseline copy passed first. |
| `1` | Any case wrong, any mutant survived, or the baseline copy failed. |

Notes:

- The tail is `[ "$fail" = 0 ]` after `=== custody stash_index_unpatched r23: pass=… fail=… ===` — the summary line
  is the only human-readable account, and success is that test's status rather than an explicit `exit 0`.
- Only `0`/`1` are emitted. The assertions are **on return values** (`True` / `False` / `None`), so an exit status
  alone cannot tell you which of the five cases failed — but it no longer has to, because the message-vs-value
  confusion that motivated this file is gone.
- **Control needle**: "the unmutated copy must pass every check first". A mutant matrix on top of a copy that
  already fails would report every mutant killed for the wrong reason, so the baseline is a hard precondition rather
  than a formality.

## Internal behaviour

- Real git repositories under a `mktemp` dir; the **real function imported from the tool**, not reimplemented and not
  text-extracted — the same discipline as the sourced-hash guard, and for the same reason (a text extract can agree
  with itself while the tool diverges).
- The four paired mutants run on a **copy** of the tool (the checked tree is never changed): `Y12` (determined
  difference reported as `None`), `Y14` (a git failure reported as `False`), plus `Y15` and `Y16`. `Y16` is the
  subtle one — `if patch_bytes is None or patch_bytes:` narrowed to `if patch_bytes is None:`, i.e. an empty patch
  no longer short-circuits, which is exactly the `EQ` case's boundary.
- `NONE` and `GITF` are the cases that make the suite worth its length: both are unreachable from a CLI-only fixture,
  and both are where the `None`-vs-`False` distinction lives.
- Every mutant is applied by editing the copy; an edit that does not apply fails the case rather than counting as a
  kill.

## Edge cases

- **Direct import couples this file to the function's name and module path.** A rename makes the import fail — a
  failure, not a skip, but it is a maintenance cost the CLI-only suites in this family do not carry.
- **`GITF` depends on a PATH shim producing `rc 128`**, so it models git failing rather than a real git failure. What
  a real world `diff` failure looks like (partial output? non-zero with a patch?) is `UNCONFIRMED:`.
- **Not covered:** the header-count / header-garbling matrix (CON-146, r22) and any custody path other than the
  stash index.
- The suite is 102 lines and touches nothing outside its temp root; unlike r22 it has no whole-run `TMPDIR` hygiene
  check, so a leaked temp directory would go unnoticed here.

## Related scripts

- `test_custody_sweep_stash_patch_r22_regression.sh` — the CON-146 guard whose `EP2V` message-only assertion this file
  supersedes with a value-level one.
- `orchestration/custody_sweep.py` — `stash_index_unpatched()`, imported directly.
- `scripts/lib/constitution_layout.sh` — `CL_GIT_SCRUB_VARS`, the variable list the hermetic prelude copies.
