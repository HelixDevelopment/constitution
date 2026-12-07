# reopen_rate.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T06:16:00Z |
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

`reopen_rate.py` is the **single owner of the SC-004 metric**: reopened ÷ closed, per item type, per window,
with **matched denominators**.

It exists because the naive ratio everyone quotes is wrong. "18 of 31 bugs" draws its numerator from one
population (items with a `Reopened` event in the window) and its denominator from another (items closed in
the window); those are different sets, so the result is an upper-bound-shaped number with mismatched
populations and must not be quoted as a rate. The tool therefore **refuses to emit a ratio** when the two
counts come from different populations (contract CT-006, citing `research/R1_baseline_cycle_time.md:64`).

Contract: `cycle-time-report-cli.md` CT-006. Plan task T-D06.

## Prerequisites

- `python3` and a readable tracker SQLite database.
- A window (`--as-of` plus a window length) — both bounds are reported with the result, never implied.

## Usage examples

```bash
python3 scripts/fastcycle/closure/reopen_rate.py \
  --config fastcycle.yaml --as-of 2026-12-04 --window-days 30 \
  --out reopen.json
```

See `tests/test_reopen_rate_red.sh` (T091) for the exact flag spelling: until a `reopen-rate-cli.md`
contract is written, that RED test **is** the fixed interface (the `contracts/common-conventions.md`
open-gap convention).

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | A rate (or a correctly-adjusted rate) was produced; the window's own caveats are in the document. |
| `1` | The population-mismatch refusal, or a determinism mismatch — a finding, not a tool fault. |
| `2` | Usage error: missing/unparseable config, a window that cannot be bounded, or a missing required flag. |
| `4` | The database was unreadable; no honest verdict is possible (C-001 row 4). |

## Internal behaviour

Three rules a reader could not guess from the name:

1. **Both counts come from the same closure-event population.** An item enters the denominator only if it
   has a genuine terminal closure (`Fixed` / `Implemented` / `Completed`) inside the window.
2. **Linked recurrences count as reopens, and need no special case.** A linked recurrence is a
   `Reopened`-event row on the *original* item's own history, so it lands in the numerator through the
   ordinary query. Special-casing it would create a second counting mechanism that could disagree with the
   first.
3. **Retroactive registrations are excluded from both sides and listed separately.** The rule — an
   `Opened` → terminal-closure `created_at` (db-write) gap in `[0, 60)` seconds — is the *identical* rule
   `cycle_report.py`'s `flag_retroactive_registration` and `select_sample.py`'s
   `detect_retroactive_registration` already implement. A window containing one still **PASSES** (`0`) with
   the correctly-adjusted rate — the opposite verdict from the population-mismatch case, deliberately, and
   T091 ships it as the CT-5 negative control precisely so the two cannot be confused.

## Edge cases

- **Zero closures in the window** — the rate is undefined, not zero. Reporting `0` would read as "nothing
  reopened".
- **Every closure in the window retroactive** — the adjusted denominator is zero, so again undefined.
- **A single item** produces a rate whose denominator is one; the document carries the denominator so a
  reader can see that.
- **`--as-of` missing** is a usage error; the tool never reads the current clock into the body (C-003).

## Related scripts

- `escape_classify.py` — classifies *why* each reopen escaped; this tool only counts them.
- `churn_rank.py` — the other closure-side metric, also `--as-of`-bounded.
- `scripts/fastcycle/cycle/cycle_report.py` — shares the retroactive-registration rule and the window
  convention.
