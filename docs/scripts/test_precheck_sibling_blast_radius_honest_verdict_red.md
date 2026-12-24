# test_precheck_sibling_blast_radius_honest_verdict_red.sh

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

Regression guard for a T085 Round 3 independent-review finding on
`review/lib/precheck_pack_run.py`'s `check_sibling_search()` and `check_blast_radius()` (contract
`contracts/review-batch-and-precheck.md` **RB-002**, `data-model.md` §10.3 `PreCheckReport`).

The finding, verbatim: *"The pack reported its sibling-search check as PASS while unmeasured, which is how
this slipped through"* — an §11.4.201(6) false-null.

Both checks used to **hardcode `"verdict": "PASS"`** regardless of whether the `ReviewBatch`'s own
first-slice `context_pack` genuinely carried a `sibling_search_ref` / `blast_radius` field. A batch with
neither field present still reported `all_pass=true` — so a genuinely unmeasured sibling-search or
blast-radius silently satisfied the `all_pass == true` precondition that **every review-dispatch consumer of
this tool relies on to mean "genuinely checked", not "silently skipped"**.

## Prerequisites

- `sh`, `python3`.
- `review/lib/precheck_pack_run.py`.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_precheck_sibling_blast_radius_honest_verdict_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check held — `[ "$FAIL" -eq 0 ]`. |
| `1` | Any FAIL. |

Clean `0`/`1`; no `2`/`3`/`4` anywhere in the file.

## Internal behaviour

- The fix landed with *this test file* at T085 Round 3, and its shape is what the suite asserts: **the verdict
  tracks field presence** — `PASS` only when `context_pack` genuinely carried the field; `FAIL` only when the
  field was genuinely absent.
- The suite drives both checks together because they shared the hardcoded constant; a fix to only one leaves
  the other reporting a false pass.
- The assertion target is the `PreCheckReport`'s per-check verdict, not the aggregate `all_pass`, so a
  consumer reading the aggregate is protected only insofar as the aggregate is derived — the file's closing
  section explicitly checks that the guard is still testing what it thinks it is (the header warns against a
  guard that drifts into testing its own fixture).

## Edge cases

- **Field present but empty.** Presence-only tracking is exactly what Round 6 later showed to be
  insufficient: the production slicer fills the field with the literal `"UNMEASURED"`, which this round's
  rule treats as genuine data. See the sibling R6 guard.
- **Aggregate `all_pass`.** A correct per-check verdict can still be mis-aggregated elsewhere; this file does
  not assert the aggregation logic.
- **Two checks, one constant.** The historical defect was shared code, so the regression value depends on
  both checks being asserted — removing one half would silently re-open the other.
- **No mutant/mutation half.** Unlike the `test_limit_class_r*` files, this suite proves guard viability by
  construction (the field genuinely absent/present) rather than by a paired mutation.

## Related scripts

- `docs/scripts/precheck_pack_run.md` — the runner and the two checks.
- `docs/scripts/test_precheck_pack_multi_slice_sibling_search_r5_regression.md` — Round 5, where
  first-slice-only sampling re-opened the same class.
- `docs/scripts/test_precheck_sibling_search_unmeasured_literal_r6_regression.md` — Round 6, where the
  literal `"UNMEASURED"` value defeated presence-only tracking.
- `docs/scripts/test_precheck_pack_build_red.sh` — the pack builder's guards.

## Honest SKIP without a memory cap (triage B10)

When `systemd-run --user --scope` cannot give a hard memory cap (no user bus in a stripped unit environment), `precheck_pack.sh` is BLIND by design. The probe `fixtures/memory_cap_probe.sh` makes this test end in an honest SKIP (exit `77`, `reason=topology_unsupported`) for the legs that need the capped linter, instead of a FAIL; see [test_environment_skips_b10_red](test_environment_skips_b10_red.md).
