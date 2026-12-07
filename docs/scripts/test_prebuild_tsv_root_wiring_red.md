# test_prebuild_tsv_root_wiring_red.sh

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

T048 Round 8 independent review finding **R8-I1** regression guard. It is the sharpest example of the
"stand-in ≠ real" divergence class in this repository, quoted verbatim in the header (2026-10-02):

> `CAPTURE_TRIPLET_TSV_ROOT` is documented by the harness but ignored by the real pre_build. …
> `capture_fc_timer_triplet.sh:62/97/172` documents the variable and passes it to the member. The real
> `pre_build_verification.sh:135` hard-codes `export FC_TIMER_TSV=…`. `grep CAPTURE_TRIPLET_TSV_ROOT` in
> pre_build and `fc_timer.sh` returns **0 hits**. So any real capture with a non-default TSV root records
> `FC1.tsv_rows=0` and is rejected. … **The stand-in fixture *does* honor the variable, so all 15 harness
> tests pass while the real producer violates the contract they exercise** (the stand-in != real divergence
> class, §11.4.27).

That is the §11.4.27(A) no-fakes rule earning its keep: a fixture that models the contract correctly can
certify a real producer that does not implement it.

## Prerequisites

- `bash`, `python3`, `awk`.
- The real producer `device/rockchip/rk3588/tests/pre_build_verification.sh`.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_prebuild_tsv_root_wiring_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Zero failures. |
| `N` | **The status is the failure count** — the file ends `exit "$fail"`. |
| `1` | `mktemp -d` failed (early exit). |

**Flagged as a contract deviation.** `exit "$fail"` makes two failures exit `2` (C-001: usage/config), three
exit `3` (C-001: self-test failed), four exit `4` (C-001: `BLIND`). Only `0` is unambiguous.

## Internal behaviour

- **Extraction discipline (§11.4.6 / §11.4.115(F)).** The test exercises the **real, unmodified**
  `fc_timer`-wiring block of the real producer via a **content-anchored `awk` line-range extraction**. It does
  not copy the file and it does not build a stand-in — the very failure mode being guarded against forbids
  that.
- The fix under test is one line: `pre_build_verification.sh`'s `FC_TIMER_TSV` export now reads
  `${CAPTURE_TRIPLET_TSV_ROOT:-${ANDROID_ROOT}/qa-results/fastcycle}` instead of the hard-coded root. The
  default expansion preserves **every existing caller's behaviour exactly** while finally honouring the
  variable `capture_fc_timer_triplet.sh` has always documented and passed through.
- Guard viability is proved by a **reviewer-style revert mutation**: the assertion is shown to be
  load-bearing-distinguishable, i.e. reverting the wiring makes it fail. Without that half, a test of an
  `awk` extraction can pass because the extraction matched nothing.

## Edge cases

- **Content-anchored extraction can rot.** If the producer's wiring block is reworded, the `awk` range may
  no longer match, and a zero-match extraction is a silent pass unless the file's own needle check catches
  it — which is why the mutation half matters so much here.
- **Non-default TSV root is the whole point.** The default path keeps working either way; only a
  `CAPTURE_TRIPLET_TSV_ROOT` override exposes the missing wiring.
- **`FC1.tsv_rows=0` and rejection.** The observable symptom of the defect is a *rejected* capture, so a
  harness that only checks "the file was written" sees nothing wrong.
- **Exit status.** See the Exit-codes warning.

## Related scripts

- `docs/scripts/capture_fc_timer_triplet.md` — the harness that documents and passes the variable.
- `test_feature_capture_triplet_red.sh` — the harness tests that all passed while the producer violated the
  contract (no companion guide exists for it).
- `docs/scripts/fc_common.md` — the C-001 vocabulary this file's exit shape departs from.
