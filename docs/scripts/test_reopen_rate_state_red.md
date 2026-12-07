# test_reopen_rate_state_red.sh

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

This is the T103 round-1 review remediation suite for `closure/reopen_rate.py`'s `NO_DATA_IN_WINDOW`
state decision and its window-bound comparison (finding R1-I1 IMPORTANT, R1-M2 MINOR). Unlike the T091
RED baseline, the tool exists here and every case drives its real CLI.

**R1-I1** was a §11.4.201(6) false-null: `derive_report()` declared `NO_DATA_IN_WINDOW` whenever no item
was closed in the window, even when the window *did* contain Reopened activity — including the
population-mismatch case, whose `mismatched_items` listing (the CT-006 "18 of 31" refusal) was silently
discarded behind the "no data in window" message. Its converse used a non-window-scoped
`is_retroactive_registration()` check, so a window with zero in-window events reported state `OK` — a
zero-valued statistic presented as a measurement — merely because some item had been retroactively
registered long before the window. **R1-M2**: window membership compared raw `on_date` strings, so an
export carrying a full timestamp on the window's last day sorted after `YYYY-MM-DD` and fell out of the
window.

## Prerequisites

- `bash`, `python3`, and the real `closure/reopen_rate.py` (resolved three levels up from this test's own
  location per CON-097, never as `<consumer root>/constitution`).
- Expected values are hand-derived from CT-006/CT-008's own wording (§11.4.245 SPECIFIED oracle), never
  read back from `reopen_rate.py`.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_reopen_rate_state_red.sh
```

Each case is driven through the real CLI with a fixed window:

```bash
python3 "$TOOL" --as-of 2026-03-31 --window-days 30 \
  --tracker-export "$TMP/A.in.json" --out "$TMP/A.out.json"
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All five cases (A–E) held. |
| `1` | Any case FAILed, or `reopen_rate.py` was missing at the resolved path. |

No `2`/`3`/`4`/`77` are emitted by this suite, even though the `2` (argparse rejected a flag) and `4`
(no honest verdict) codes appear in its comments describing the tool's own past behaviour.

## Internal behaviour

| Case | Fixture shape | Expected |
| --- | --- | --- |
| A | MB-1 reopened in-window, never closed, nothing closed in-window | state `OK`, `Bug.rate` = `RATE_NOT_COMPUTABLE`, `Bug.mismatched_items == ["MB-1"]` (was: `NO_DATA_IN_WINDOW`) |
| B | MB-2 closed BEFORE the window, reopened in-window | state `OK` (activity exists), `closed 0`, rate refused |
| C | retroactive long ago, nothing in-window | `NO_DATA_IN_WINDOW` (was: `OK`) |
| D | timestamp `on_date` on the window's last day | counted `closed=1` |
| E | genuinely empty window (negative control) | stays `NO_DATA_IN_WINDOW` |

Reads are done by a `q()` helper that runs fixed, test-authored Python expression literals over the
produced JSON — never over data — so each assertion reads the tool's own output document rather than
recomputing the metric.

## Edge cases

- Case D is the only coverage of R1-M2's string-comparison defect; a timestamp carrying a timezone offset
  (`Z`, `+03:00`) rather than a bare `YYYY-MM-DDTHH:MM:SS` is not exercised here. Whether it is handled is
  UNCONFIRMED by this suite.
- The retroactive gap rule's exact boundary (a gap of exactly 60s) is not pinned by these fixtures; see
  `test_reopen_rate_red.sh` for the rule's origin.
- `q()` uses `eval()` over literals authored in this file only. A future edit that forwards a value read
  from the export would turn it into an injection surface.

## Related scripts

- `test_reopen_rate_red.sh` — the T091 RED baseline defining the CT-006 contract these cases refine.
- `test_unparseable_timestamp_regression.sh` — the sibling regression for malformed `created_at` values.
- `test_select_sample_r5_regression.sh` — cross-checks the same retroactive rule against `select_sample.py`.
