# nested_fence_detector.py — the promoted, merged CommonMark nested-fence audit, with its two-instrument provenance

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:50:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Provenance (§11.4.124 investigate-before-remove / promote, not reinvent)](#provenance-114124-investigate-before-remove-promote-not-reinvent)
- [Consumed by](#consumed-by)
- [What a wrong result means](#what-a-wrong-result-means)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

A Python instrument that detects nested-fence defects in Markdown, carrying one of the most careful
provenance records in the tree.

## Provenance (§11.4.124 investigate-before-remove / promote, not reinvent)

This is the **promoted, merged** form of two independently-authored HXC-159 `T-P9.01` review instruments:

- round-1 `docs/qa/hxc159_t_p9_01_review_20260923/captures/fence_audit.py`
- round-3 `docs/qa/hxc159_t_p9_01_review3_20260923/captures/fence_scan2.py`

Both were **control-needle-validated** (golden-bad → exit `1`, golden-good → exit `0`, per §11.4.273) and,
run independently over the **same 18-file corpus**, **agreed on 0 findings**
(`docs/qa/hxc159_t_p9_01_review3_20260923/captures/15_fence_two_instruments.txt`).

That agreement is the point of the provenance note: two independent instruments converging on the same
zero is evidence the zero is a measurement, not a blind instrument. Merging them then promotes the
**signatures** (round-1's `S1`/`S2`/`S3`, plus round-3's additions) into one maintained detector rather than
leaving two review scripts to rot in a captures directory.

## Consumed by

- `scripts/gates/cm_no_nested_markdown_fence_leak.sh` (`CM-NO-NESTED-MARKDOWN-FENCE-LEAK`) — whose four
  signatures `S1`–`S4` its mutation test pins individually. That test's `GOLDEN-BAD-3` case (a `~~~`-opened
  fence closed with a backtick-shaped line) exists because a run-length-only check (`S1`) cannot see a
  **character** mismatch — the merged detector's `S4` can.

## What a wrong result means

1. **`S1` alone** — a same-run-length nesting is caught, but a fence opened and closed with **different
   characters** is not. That is the class the merge added.
2. **A detector that agrees with itself because it is the same code twice** — the provenance note guards
   against this by recording that the two inputs were independent files that agreed on a shared corpus, not
   one instrument run twice.
3. **An unvalidated golden-bad path** — an instrument whose golden-bad fixture passes is itself the bluff
   (§11.4.107(10)); the two source instruments were needle-validated for exactly this reason.

## Related scripts

- `scripts/gates/cm_no_nested_markdown_fence_leak.sh`, `cm_no_nested_markdown_fence_leak_mutation_test.sh` — the gate and its `S1`/`S2`/`S3`/`S4` proofs.
- `scripts/gates/cm_mermaid_renders_mutation_test.sh` — the renderability half of the same document-integrity surface.
- `Constitution.md` §11.4.273, §11.4.107(10), §11.4.124, §11.4.258.

## Last verified

2026-12-05T05:50:00Z — read directly from `scripts/gates/lib/nested_fence_detector.py` (module docstring,
lines 1–16). Not executed here.
