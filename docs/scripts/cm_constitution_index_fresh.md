# cm_constitution_index_fresh.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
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
`CM-CONSTITUTION-INDEX-FRESH` — the **build-path stage** of the constitution index-regeneration seam
(T048 round-4 review, R4-01).

`constitution_index.yaml` records `generated_from.source_sha256`, and `anchor_citations.py` refuses an index
whose checksum differs from `Constitution.md` (`E_INDEX_SHA_MISMATCH`, exit 4, BLIND). The measured problem:
**59 of the last 60 commits that touched `Constitution.md` left the index stale.** This gate is the pre-build
stage that stops that drift reaching a build.

It FAILs while the committed index — or any `groups/*.md` — differs from a fresh
`constitution_generate.py check` against `Constitution.md`. A stale checksum counts as drift too, because the
generated index records it.

**Honest boundary (§11.4.6).** This is the **only landed stage** of the regeneration seam. The commit-path
stage (an `index_commit_seam.sh` run by the commit wrapper) and a post-update freshness check are **not** in
this tree; they exist only in an unpublished held snapshot and are owed work under §11.4.197. Do not read a
PASS here as "the index can never go stale" — it means the index is fresh *at build time*.

## Prerequisites
- `python3` on `PATH`.
- `Constitution.md` at the constitution root.
- `scripts/anchors/constitution_generate.py`, which must support the `check` subcommand.
- No network, no writes.

## Usage examples
```bash
# the pre-build invocation; root = two levels above the gate
bash scripts/gates/cm_constitution_index_fresh.sh

# explicit constitution root
bash scripts/gates/cm_constitution_index_fresh.sh --root /path/to/constitution

# failure output only
bash scripts/gates/cm_constitution_index_fresh.sh --quiet
```
Flags: `--root <dir>` (default: two levels above this script), `--quiet`. Nothing else — there is no
`--force`, no `--fix`, and no `--allow-stale`. The gate never regenerates anything; it only measures.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | Index and every `groups/*.md` are fresh against `Constitution.md`. |
| `1` | **STALE / drift** — the generated output differs; the FAIL message names the regenerate command to run. |
| `2` | **BLIND** — `python3` unusable, `Constitution.md` missing, or the generator missing. |

The BLIND/FAIL split matters here because the two have opposite remedies. Exit **1** means you must regenerate
and commit the index. Exit **2** means the gate could not compare at all — a missing generator or a missing
`Constitution.md` — so **nothing about the index has been established**, and treating it as "stale" would send
someone regenerating against a tree that is itself broken. Fix the precondition, then re-run.

## Edge cases
- **A stale checksum alone is enough to FAIL.** Even if the anchor bodies look identical, the recorded
  `source_sha256` in the generated index is part of what is compared, so an index generated from an older
  `Constitution.md` fails.
- **`groups/*.md` are in scope.** Editing a grouped anchor file without regenerating fails the same way as
  editing `Constitution.md`.
- **This gate does not fix.** There is no `--write`. Run the command the FAIL message prints; committing the
  regenerated artefacts is the author's step in the same commit (§11.4.18 / §11.4.106).
- **Silent-checksum trap.** `anchor_citations.py` treats a checksum mismatch as BLIND, not as a citation
  failure. If citation checks look inexplicably blind, run this gate — a stale index is the usual cause.

## Internal behaviour
Argument parse → resolve `ROOT` → guard `python3` (BLIND 2) → guard `Constitution.md` (BLIND 2) → guard the
generator (BLIND 2) → run `constitution_generate.py check` against `Constitution.md` → on non-zero, print the
regeneration instruction and exit 1 → otherwise exit 0. Under `--quiet` only the verdict and failure detail
are printed.

## Related scripts
- `scripts/anchors/constitution_generate.py` — the generator and its `check` subcommand.
- `scripts/anchors/constitution_index.yaml` — the generated index carrying `generated_from.source_sha256`.
- `scripts/anchors/anchor_citations.py` — the consumer that refuses a mismatched checksum.
- `scripts/gates/cm_constitution_index_fresh_mutation_test.sh` — the paired §1.1 mutation test; it introduces
  drift and proves the gate flips to exit 1.

## Last verified
2026-12-04 — condition, honest boundary, flags and the three-value exit contract read from
`scripts/gates/cm_constitution_index_fresh.sh` (49 lines) in this worktree.
