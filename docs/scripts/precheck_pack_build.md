# precheck_pack_build.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`precheck_pack_build.sh` is the **one-shot wrapper** that turns a single git commit or range into a
completed review pack.

Without it, every review round repeats the same manual sequence: write a `config.yaml`, hand-construct
one descriptor JSON per change containing real sha256-verified sibling diffs, run `slicer.py`, create a
`git worktree`, run `precheck_pack.sh` inside it, then clean the worktree up. That sequence is long
enough that a step gets skipped under time pressure — and a silently skipped step produces a pack that
looks complete.

This script automates the **whole** sequence from one commit/range, **idempotently**: a second
invocation for the same commit reuses the cached pack instead of rebuilding it. That idempotency is what
makes it safe to re-run after a transient failure.

It is a **thin `sh` dispatcher** (the house pattern: `gate_runner.sh` → `lib/gate_runner_order.py`).
It owns git plumbing and the worktree lifecycle; the per-change diff/hash/`config.yaml` construction and
the pack validation/marker emission live in `review/lib/precheck_pack_build_run.py`.

## Prerequisites

- `sh`, `python3`, `git`, `shellcheck` (inherited from `precheck_pack.sh`).
- `review/lib/precheck_pack_build_run.py`, `review/slicer.py` and `review/precheck_pack.sh` beside it.
- `--repo-root` must be the **absolute** toplevel of the repository the batch lives in, and a real git
  worktree.
- Enough free disk for the pack and its worktree — enforced by `--min-free-kb`.

No environment variables are read. Like `precheck_pack.sh` it is git-env-hermetic and unsets the
caller's `GIT_*` repository-locating variables first.

## Usage examples

```bash
# one commit
sh scripts/fastcycle/review/precheck_pack_build.sh \
  --commit 1a2b3c4d --repo-root /abs/path/to/repo --out-dir .review-packs

# a range
sh scripts/fastcycle/review/precheck_pack_build.sh \
  --commit origin/main..HEAD --repo-root /abs/path/to/repo --logic-group track-a

# a snapshot of explicit paths instead of a commit range
sh scripts/fastcycle/review/precheck_pack_build.sh \
  --snapshot-paths paths.txt --repo-root /abs/path/to/repo

# bound slicing and require scratch headroom
sh scripts/fastcycle/review/precheck_pack_build.sh \
  --commit HEAD --repo-root /abs/path/to/repo \
  --slice-limit 800 --min-free-kb 5242880
```

The script prints human-readable output above a set of machine markers, including
`BATCH-ID: <batch_id>` — that id is what `review_record.py` later binds a verdict to.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | `all_pass=true` — the pack is dispatch-ready. |
| `1` | `all_pass=false` — a real pack was produced, but at least one check FAILed. The failures are printed **above** the markers and return to the producer per RB-002. |
| `2` | Usage or configuration error: bad arguments, `--commit` does not resolve, `--repo-root` is not a git worktree, or the disk-safety floor (`--min-free-kb`) is not met. |
| `4` | An internal step (`slicer.py` or `precheck_pack.sh`) could not produce an honest verdict at all. |

Exit `1` is a *useful* result, not a failure of the tool: the pack exists and the failing checks are
listed. Exit `4` is the different case — the pack could not be built or judged, so there is nothing to
hand onward.

## Edge cases

- **`--commit` and `--snapshot-paths` together.** Mutually exclusive → exit `2`.
- **`--commit` that does not resolve.** Exit `2`; no pack is attempted.
- **`--repo-root` is not a git worktree.** Exit `2`.
- **Insufficient free disk.** Exit `2` before building, so a partially-written pack never looks complete.
- **Re-running the same commit.** Idempotent — the cached pack is reused, so a retry costs nothing and
  produces the same batch id.
- **An oversized change.** `--slice-limit` bounds how many lines go into one review slice; `slicer.py`
  splits accordingly rather than producing one unreviewable slice.
- **An unstaged edit.** Only committed content is packable; use `--snapshot-paths` for an explicit file
  list when the work is not yet committed.

## Internal behaviour

1. Uns   ets the git-locating `GIT_*` variables.
2. Validates arguments and the repo root; `exit 2` on any problem, including the disk floor.
3. Checks for a cached pack for this commit; if present and valid, reuses it (idempotency).
4. Otherwise: writes `config.yaml`, builds one descriptor JSON per change with sha256-verified sibling
   diffs, and runs `slicer.py` to produce ordered slices.
5. Creates a `git worktree` at the reviewed commit and runs `precheck_pack.sh` inside it.
6. Removes the worktree, validates the finished pack, and emits the markers including
   `BATCH-ID: <batch_id>`.
7. Exits `0` / `1` / `4` per the table.

## Related scripts

**Calls** `scripts/fastcycle/review/lib/precheck_pack_build_run.py`,
`scripts/fastcycle/review/slicer.py` and `scripts/fastcycle/review/precheck_pack.sh`.

See also `docs/scripts/precheck_pack.sh.md` (the check pack itself),
`docs/scripts/review_record.py.md` (records a reviewer verdict against the emitted `BATCH-ID`) and
`docs/scripts/tower_detector.sh.md`.

Contract: `specs/004-fast-dev-cycles/contracts/review-batch-and-precheck.md` (RB-001, RB-002).

## Last verified

2026-12-04 — `bash -n scripts/fastcycle/review/precheck_pack_build.sh` → exit `0`. `sh
scripts/fastcycle/review/precheck_pack_build.sh` with no arguments exits `2` with a usage message
(neither `--commit` nor `--snapshot-paths` supplied).
