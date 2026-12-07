# test_custody_sweep_r15_regression.sh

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

T140 Round 15 regression guard for `orchestration/custody_sweep.py` — the round-14 independent review findings, all
of which ask one question: **what does `git worktree remove --force` delete OUTSIDE the files?** The answer governs
whether a `retire` verdict can be `ALLOWED` at all.

| Finding | What it pins |
| --- | --- |
| BLOCKING-1 | a **deinit'd submodule's** git dir (holding an unpushed commit) inside the per-worktree admin dir |
| BLOCKING-2 | a commit reachable **only via the worktree's own reflog** / a per-worktree ref |
| MINOR-3 | **in-progress operation state** in the admin dir (same check class as BLOCKING-1/2) |
| IMPORTANT-1 | a stash whose **base history only the stash keeps alive** |
| IMPORTANT-2 | ambient `GIT_INDEX_FILE` / `GIT_DIR` **redirecting** the checks |
| gap 5 | the stash-oracle **apply exit code** check, which had no coverage |
| MINOR-1 | `hash-object --stdin-paths` **C-unquoting** a `"q"` path |
| MINOR-2 | a backup **hashed once, then re-read from disk** by `git apply` (a TOCTOU window) |
| MINOR-4 | **no subprocess timeout** — a hanging filter hung the whole tool |

The set is coherent rather than a grab-bag: BLOCKING-1, BLOCKING-2 and MINOR-3 are explicitly described as "one check
class", and the rest are single-leg weaknesses in the same trust chain.

## Prerequisites

- `bash`, real `git`, `python3`, `mktemp`.
- Ability to **deinit a submodule** and to leave an unpushed commit in its git dir, and to create a hanging clean
  filter for MINOR-4 — i.e. a host whose `git` supports submodules and filter drivers.
- The tool at `orchestration/custody_sweep.py`. Every case builds real throwaway repositories; this project's own
  repo, worktrees and stashes are never touched.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_custody_sweep_r15_regression.sh
```

No flags, no documented environment variables.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | `=== R15 REGRESSION GUARD (custody_sweep.py): … ===` with all checks green |
| `1` | `=== R15 REGRESSION GUARD (custody_sweep.py): FAILURES ABOVE -- see 'NOT ok' lines. ===` |

Caller notes:

- Only `0`/`1`. As in every round of this family, the meaningful contract is the tool's `ALLOWED`/`REFUSED` verdict
  plus a detail string naming the check; a status-only reading cannot tell which of nine findings fired.
- The header's method line states that each bypass case is **first shown to be a real bypass** before the tool is
  asked about it — so a `1` cannot be produced by a fixture that never had a risk to begin with.
- **MINOR-4's own case is a timeout case.** A pre-fix hang would make a naive harness hang too; the round's
  existence implies the harness bounds the run rather than waiting indefinitely. The exact bound is
  `UNCONFIRMED:` from the header alone.

## Internal behaviour

- Each case builds a throwaway repository, creates the hazardous state by hand (deinit'd submodule with an unpushed
  commit; a commit reachable only from the worktree reflog; in-progress operation files; a stash that is the sole
  keeper of its base history; an ambient `GIT_INDEX_FILE`/`GIT_DIR`; a `"q"`-named path; a mutation between hash
  and apply; a hanging clean filter), then runs the real `verify-proposal`.
- The **independent backup** is created with plain `git` using the documented canonical option set, so the oracle
  is not the tool grading itself.
- Guard viability is a mutation in a throwaway copy of the tool, re-run on the same case: the mutant must answer
  wrongly where the real tool answers correctly.
- MINOR-2 is the subtlest: hashing a backup and then letting `git apply` re-read it from disk opens a window in
  which the bytes change. The case asserts the tool closes that window rather than merely noticing it.
- MINOR-1 targets `git hash-object --stdin-paths`, which **C-unquotes** its input lines — a path literally named
  `"q"` is therefore not the path the tool intended to hash, a class of bug invisible without that exact filename.

## Edge cases

- **The cases need real git features** (submodule deinit, filter drivers, reflog manipulation). A minimal `git`
  build makes several cases unbuildable, and the header claims no skip path for that.
- **Ambient `GIT_*` is both a fixture and a hazard (IMPORTANT-2).** The suite deliberately sets some to prove the
  tool resists redirection; a caller that also exports `GIT_DIR` may inadvertently change other cases — this file,
  unlike its siblings, does **not** carry the `git-env-hermetic` unset prelude at the top.
- **Not covered:** the reflog "old oid" pairing (r17 — that branch is correct but was untested), `os.walk`'s
  `followlinks` default (r19), and top-level pseudo-ref FIFOs (r21). Those three rounds exist precisely because
  this one did not reach them.
- A hanging-filter case is inherently slow; run it understanding that a timeout is a possible legitimate outcome of
  the fixture, not only of the product.

## Related scripts

- `test_custody_sweep_r13_regression.sh` — the positive restorability oracle this round's submodule/reflog cases
  extend.
- `test_custody_sweep_r17_regression.sh` — closes the untested `_oids_in_file` reflog "old oid" branch.
- `test_custody_sweep_stash_patch_r22_regression.sh` — name-checks r15's G3 as one of the RED hosts for the
  `git stash show -p` header-mangling bug, i.e. this file's stash cases were red on that host for a reason the
  round could not see.
