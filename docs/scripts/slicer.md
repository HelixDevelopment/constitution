# slicer.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:25:00Z |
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

`slicer.py` batches a change set into **ordered review slices** of at most `--slice-limit` lines each, and
attaches a context pack to every slice.

The ordering is what makes it useful: slices follow the component grouping in the config's `components:
{<changed path>: <logic group>}` map, so a reviewer gets one group at a time instead of a hash-ordered diff.
Slicing is also the mechanism that keeps a review inside a workable size, which is why the limit is a required
argument rather than a default.

Contract: `review-batch-and-precheck.md` RB-001; data-model.md §10.2 `ReviewBatch`. Plan.md T-C11; tasks.md
T078; FR-023, SC-009, SC-002. Guard: `tests/test_precheck_slicer_red.sh` (T061).

## Prerequisites

- `python3`, `--config` (YAML whose top level is a mapping with a `components` table), `--changes`,
  `--slice-limit`, `--out`.

## Usage examples

```bash
python3 scripts/fastcycle/review/slicer.py \
  --config components.yaml --changes HEAD~3..HEAD \
  --slice-limit 400 --out batch.json
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Batch(es) written. |
| `2` | Usage/config error: bad args, `--config` missing/malformed/not-a-mapping, a `--changes` entry missing, malformed, unreadable or content-address-mismatched, or `--slice-limit <= 0`. |

**The contract reserves exit `1` for "change lost", and this tool cannot produce it.** A genuine change-loss
defect trips an internal assertion in `_partition_into_groups` before any `--out` is written, so the failure is
loud and leaves no silently-incomplete batch. That is the honest handling: neither invent a `1` nobody can
reach nor write a partial batch that looks complete.

## Internal behaviour

- **`sibling_search_ref` is the literal `"UNMEASURED"`.** The context pack's `intent` and `blast_radius` are real
  sentences derived from the batch's own change paths (never fabricated causal claims), but no sibling-search
  tool is integrated in this revision, so the field states that rather than guessing — a documented HONEST GAP
  matching `precheck_pack_run.py`'s own gaps.
- **`--determinism-check` re-invokes the process out-of-process** into distinct scratch outputs and compares the
  ordered list of per-line `body_hash` values, **never raw file bytes**: each document's `run_meta.written_at`
  legitimately differs between runs, so a byte comparison would fail every time for a correct tool.
- Slice membership is decided by the **logic group**, so a slice never splits one group across two reviews.

## Edge cases

- **A changed path with no `components` entry** cannot be grouped; that is a config error rather than a
  catch-all bucket, because a silent bucket would hide unmapped areas.
- **`--slice-limit` smaller than a single hunk** forces a slice per hunk, which is legal but produces many
  slices.
- **A `--changes` entry that is content-address-mismatched** (the recorded hash no longer matches the diff) is
  refused: the batch would otherwise cite a change that is not the one reviewed.
- **`--slice-limit 0`** is a usage error, not "unlimited".

## Related scripts

- `precheck_pack_run.py` — consumes the batch this produces.
- `precheck_pack_build_run.py` — verifies the pack built from it.
- `scripts/fastcycle/gates/batch_bisect.py` — the other batching tool, for validation rather than review.
