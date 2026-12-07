# catalog-engine/lib/gitmeta.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T09:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Outputs](#outputs)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Derives `created` and `updated` dates per file from git history in **one pass** over the whole repository. It is the
iteration-speedup decision (§11.4.82): a single `git log --name-status` builds a `path → [dates]` index in memory,
instead of running `git log --follow` once per file, which on a large tree is the difference between seconds and many
minutes.

It is a **library**: `build_date_index(repo)` returns a `DateIndex` whose `.dates(path)` yields
`(created, updated)` for a repository-relative path.

## Prerequisites
- `python3` (stdlib only).
- `git` on `PATH`. When git is absent or the command fails, the module returns an honest `UNCONFIRMED` rather than
  inventing a date.

## Usage examples
```python
from lib.gitmeta import build_date_index

idx = build_date_index("/path/to/repo")
created, updated = idx.dates("scripts/tests/test_stream_playback.sh")
```

## Outputs
A `DateIndex`. `.dates(repo_relative_path)` returns a `(created, updated)` tuple; a path the index has never seen — a
newly added, untracked or ignored file — yields no dates rather than a fabricated one.

## Exit codes
None — no entry point. `git` failure surfaces as `UNCONFIRMED` values on the affected records, never as a crash that
would abort the whole catalog run.

## Edge cases
- **One pass, not per-file.** That is the entire reason the module exists. Do not "simplify" it into a per-file
  `git log --follow`: measured intent from the design note is a single `git log --name-status` over the repo, and the
  per-file form is the slow shape §11.4.82 exists to remove.
- **A repo that is not a git checkout yields no dates.** The run still completes; every record simply has
  `UNCONFIRMED` dates. A catalog with no dates is a visible gap, not a false claim — but it is also not a failure the
  tool will raise, so check the dates on a spot sample after a first run on a new tree.
- **Renames are not followed.** `--name-status` records the rename's target path; a file's history therefore starts at
  its rename rather than at its original creation. `created` can therefore be later than the true first appearance —
  the trade-off taken deliberately in exchange for the single-pass cost.
- **Dates come from commit metadata**, so a rebased or squashed history changes them. They describe the repository's
  recorded history, not the authorship of the content.
- **`UNCONFIRMED` is the honest word, not a placeholder for zero.** It means "not derived"; do not sort or filter on it
  as if it were a date.

## Internal behaviour
1. Run one `git log --name-status` over the repository.
2. For each commit, for each changed path, append the commit date to that path's list.
3. `DateIndex.dates(path)` returns the earliest (created) and latest (updated) recorded date.
4. Any git failure is reported as `UNCONFIRMED`; nothing is guessed.

## Related scripts
- `scripts/catalog-engine/lib/scan.py` — the caller that stamps dates onto every record.
- `scripts/catalog-engine/generate_catalog.py` — builds the shared index once per run.
- `Constitution.md` §11.4.82, §11.4.6.

## Last verified
2026-12-05T09:00:00Z — not invoked directly in this pass (it needs a full generation run). **UNCONFIRMED** for a
direct `build_date_index` call; the catalog-engine derivation path it feeds was verified green via
`validators/validate_catalog.py` → `VERDICT: GREEN`.
