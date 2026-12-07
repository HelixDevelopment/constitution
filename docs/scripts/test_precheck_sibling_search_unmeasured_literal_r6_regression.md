# test_precheck_sibling_search_unmeasured_literal_r6_regression.sh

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

T085 US2 Round 6 remediation regression (**R5-I2 IMPORTANT**, 2026-10-02) for
`review/lib/precheck_pack_run.py`'s `check_sibling_search()`.

The finding is the third round in one defect's life, and it is the one that names the real mechanism. Verbatim:

> sibling-search still passes while nothing was measured. The new check fails only when the field is
> **MISSING**. The production slicer fills it with the literal value `'UNMEASURED'`. **All 11 slices of THIS
> ROUND'S OWN `all_pass: true` pack carry `'UNMEASURED'`, and the check still reports PASS.** Round 4's
> recommendation (4), "fail while unmeasured", was not implemented. This is the mechanism Round 4 said let
> the R4-I2 siblings recur.

Root cause: `check_sibling_search()` treated a **present** field — even one whose real value is the literal
string `"UNMEASURED"` — as equivalent to genuine, measured data. That literal is not a test artefact: it is
`review/slicer.py`'s own honest, documented placeholder. Its module docstring says *"`sibling_search_ref` is
the honest literal `'UNMEASURED'` — this revision integrates no sibling-search tool"*.

So the tool was doing exactly what it documented: no sibling-search integration, an honest placeholder. The
**check** was the liar, by treating present-with-placeholder as measured.

## Prerequisites

- `sh`, `python3`.
- `review/lib/precheck_pack_run.py` and `review/slicer.py`.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_precheck_sibling_search_unmeasured_literal_r6_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check held — explicit `if [ "$FAIL" -gt 0 ]; then exit 1; fi` then `exit 0`. |
| `1` | Any FAIL. |

Clean `0`/`1`; no `2`/`3`/`4`.

## Internal behaviour

- The discriminating input is a **real slicer-shaped batch whose sibling-search field carries the literal
  `"UNMEASURED"`** — matching the round's own 11-slice pack rather than a synthetic "empty string" case. An
  empty-string case would have been satisfied by a truthiness check; the literal defeats that.
- Asserts the check's verdict for that batch, so presence-only tracking fails here.
- The file-final verdict uses the `if … exit 1; fi; exit 0` shape, not the family's trailing
  `[ "$FAIL" -eq 0 ]`.

## Edge cases

- **Presence is not measurement.** The one-sentence lesson: a field that exists with a documented placeholder
  value is unmeasured, and a check that cannot tell the difference is a false-pass generator.
- **Three-round life of one defect.** Round 3 fixed "hardcoded PASS"; round 5 fixed "first-slice-only
  sampling"; round 6 fixed "present-with-placeholder". Each fix closed the mechanism that had been
  *demonstrated*, which is why the defect needed three rounds — the cautionary tale for any check keyed on
  field presence.
- **The slicer is honest; the check was not.** `slicer.py` docs describe the placeholder accurately. Do not
  "fix" this by removing `UNMEASURED` from the slicer; that would hide the absence of sibling-search rather
  than reporting it.
- **Not covered.** Whether `"UNMEASURED"` is the only placeholder value the slicer can emit.

## Related scripts

- `docs/scripts/precheck_pack_run.md` — the runner and `check_sibling_search()`.
- `docs/scripts/slicer.md` — the producer of the `"UNMEASURED"` literal (if a guide exists).
- `docs/scripts/test_precheck_sibling_blast_radius_honest_verdict_red.md` — Round 3, the hardcoded-PASS
  origin of this chain.
- `docs/scripts/test_precheck_pack_multi_slice_sibling_search_r5_regression.md` — Round 5, first-slice-only
  sampling.
