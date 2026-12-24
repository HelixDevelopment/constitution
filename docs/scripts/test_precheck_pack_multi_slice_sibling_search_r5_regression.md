# test_precheck_pack_multi_slice_sibling_search_r5_regression.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-24T13:00:00Z |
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

T085 US2 Round 5 remediation regression (**Process finding #5**, 2026-10-02) for
`review/lib/precheck_pack_run.py`'s `check_sibling_search()` / `check_blast_radius()`.

The finding, verbatim: *"the pre-check pack's sibling-search check still reports PASS while unmeasured
(Round 3 recommendation (2) not done — this is how R4-I2's siblings recurred)."*

The mechanism is worth stating precisely, because it is a *different* bug with the *same* symptom. Round 3
(fixed in commit `9313143`) closed the single-slice "hardcoded PASS regardless of presence" bug. Round 5's
recurrence: the field-presence read went through `_first_slice_field()`, which samples **only the first slice
that happens to carry the field** and says *nothing* about every **other** slice. A multi-slice
`ReviewBatch` — the realistic shape for anything beyond a trivial one-file change — where slice 0 carries
`sibling_search_ref` / `blast_radius` and a **later slice does not**, still reported the whole batch's check
as PASS. The later slice was never measured, yet the batch-wide verdict claimed it was.

That is the identical "unmeasured but claims PASS" §11.4.201(6) false-null class, recurring through
first-slice-only sampling instead of a hardcoded constant. This is why the fix had to change the *sampling*
primitive, not add another guard.

## Prerequisites

- `sh`, `python3`.
- `review/lib/precheck_pack_run.py`.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_precheck_pack_multi_slice_sibling_search_r5_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check held — explicit `if [ "$FAIL" -gt 0 ]; then exit 1; fi` then `exit 0`. |
| `1` | Any FAIL. |

Clean `0`/`1`. No `2`/`3`/`4` from this suite.

## Internal behaviour

- Builds a **multi-slice** `ReviewBatch` where the discriminating property is not "is the field present at
  all" but "is it present **in every slice**". Slice 0 carries the field; a later slice does not.
- Asserts the batch-wide verdict for that shape, so the assertion fails if the sampler still returns slice
  0's answer for the whole batch.
- The two checks are exercised together (`check_sibling_search()` and `check_blast_radius()`), because they
  shared the `_first_slice_field()` read and one fix must cover both — a fix to only one would leave the
  other lying.
- The file-final verdict uses the `if … exit 1; fi; exit 0` shape rather than the family's usual trailing
  `[ "$FAIL" -eq 0 ]`; identical result, different authoring, so a grep for the usual pattern will miss it.

## Edge cases

- **Single-slice batch.** The Round 3 fix's own case; it passes here too, which is what makes this a
  regression guard rather than a replacement.
- **A slice that carries the field but with an empty value.** Presence is not measurement — the deeper point
  of the finding; a later slice with an empty `sibling_search_ref` is not "measured" either.
- **Fallback behaviour.** When the slice set cannot be resolved at all, the runner falls back to a full
  checkout scan; that path is a different file's subject.
- **Recurrence framing.** The file name records round 5 (the fixing round) while the finding is "Round 3
  recommendation (2) not done" — read both, or the numbering looks wrong.

## Related scripts

- `docs/scripts/precheck_pack_run.md` — the runner and `_first_slice_field()`.
- `docs/scripts/test_precheck_sibling_search_unmeasured_literal_r6_regression.md` — Round 6, where the
  *literal unmeasured* path is nailed down further.
- `docs/scripts/test_precheck_sibling_blast_radius_honest_verdict_red.md` — RED baseline for the honest
  verdict on both checks.
- `docs/scripts/test_precheck_pack_build_red.sh` — the pack builder's own guards.

## Honest SKIP without a memory cap (triage B10)

When `systemd-run --user --scope` cannot give a hard memory cap (no user bus in a stripped unit environment), `precheck_pack.sh` is BLIND by design. The probe `fixtures/memory_cap_probe.sh` makes this test end in an honest SKIP (exit `77`, `reason=topology_unsupported`) for the legs that need the capped linter, instead of a FAIL; see [test_environment_skips_b10_red](test_environment_skips_b10_red.md).
