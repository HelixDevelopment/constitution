# cycle_report.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Key flags](#key-flags)
  - [Test-only input modes](#test-only-input-modes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`cycle_report.py` reconstructs the **per-stage elapsed-time and token-cost timeline** of workable items,
from recorded evidence only.

Its defining commitment is what it does *not* do. Where no recording instrument exists for a value, it
emits the first-class token `UNMEASURED` **plus the name of the missing instrument** — it never
estimates, interpolates, or averages a gap away (CT-004, V-CR-2). That is the difference between a
cycle-time report you can act on and one that manufactures a plausible number and hides a measurement
gap behind it.

Run it to answer "where does the time and the token budget actually go" — per stage, per type — without
being told a comforting fiction.

## Prerequisites

- `python3` (stdlib only).
- The tracker database, by default `<repo_root>/docs/workable_items.db`. Read-only.
- Sibling modules: `lib/fc_common.py`, `cycle/select_sample.py`, `closure/reopen_rate.py`. If any cannot
  be loaded the run is BLIND (`4`), not quietly partial.
- `git` — this tool *does* read `git log` (unlike `select_sample.py`).
- No environment variables are read.

## Usage examples

```bash
# production shape
python3 scripts/fastcycle/cycle/cycle_report.py \
  --config cycle.config.json \
  --as-of 2026-12-04 --window-days 14 \
  --out cycle-report.json

# include reopened items, and require a minimum sample per type
python3 scripts/fastcycle/cycle/cycle_report.py \
  --config cycle.config.json --as-of 2026-12-04 --window-days 30 \
  --include-reopened --min-per-type 5 --out cycle-report.json

# point review-round cost at recorded review verdicts
python3 scripts/fastcycle/cycle/cycle_report.py \
  --config cycle.config.json --as-of 2026-12-04 --window-days 14 \
  --review-records-dir review-records --out cycle-report.json

# supply human-verified timings to cross-check the reconstruction
python3 scripts/fastcycle/cycle/cycle_report.py \
  --config cycle.config.json --as-of 2026-12-04 --window-days 14 \
  --hand-verified hand-verified.json --out cycle-report.json
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Report written. |
| `1` | Hand-verification mismatch, a structural violation of the tool's own output, or a `--determinism-check` mismatch. |
| `2` | Usage/config error — including a `--window-json` window whose `to` is not `--as-of` (V3-7). |
| `3` | The control needle failed. |
| `4` | BLIND — the tracker DB is unreadable, a sibling module (`lib/fc_common.py`, `cycle/select_sample.py`, `closure/reopen_rate.py`) cannot be loaded (V3-4), an item vanished mid-run, or a `--determinism-check` run timed out. |

## Key flags

| Flag | Notes |
| --- | --- |
| `--as-of` | The report's cut date; every rule cuts at `window.to`. |
| `--window-days` | Window length ending at `--as-of`. |
| `--min-per-type` | Minimum sample per type before a per-type figure is reported. |
| `--include-reopened` | Adds items reopened in the window. |
| `--review-records-dir` | Where review verdict records live. **No default** — the contract names no canonical directory (reviewers write to their own `--out`), so it is never guessed (§11.4.6). Honoured in every invocation mode. |
| `--db-path` | Override the tracker DB (default `<repo_root>/docs/workable_items.db`). |
| `--repo-root` | Override repo-root auto-detection. |
| `--hand-verified` | A human-verified timing file; a mismatch is exit `1`. |
| `--needle-present-id` / `--needle-fixed-event` / `--needle-fixed-on-date` / `--needle-fabricated-id` | Override the CT-009 default control needle. |

### Test-only input modes

`--item <ItemId>`, `--tracker-export`, `--window-json` and full-sampling exist so the tool can be
exercised deterministically against one item or a fixed window. They are documented as **not part of the
contract's own Invocation grammar** — do not build production workflows on them.

## Edge cases

- **`--window-json` whose `to` ≠ `--as-of`.** Refused with exit `2` (V3-7). The report is labelled
  `as_of` and every rule cuts at `window.to`; a mismatch would label a report with a date it was not cut
  at.
- **An empty window.** The contract has a `NO_DATA_IN_WINDOW` state; the tool reports it rather than
  forcing sampling that would fabricate coverage.
- **A missing instrument for a stage.** That stage reports `UNMEASURED` plus the instrument's name — the
  intended output, not an error.
- **An item deleted between query and report.** BLIND (`4`); the reconstruction would otherwise silently
  lose a row.
- **The default needle postdating `--as-of`.** The default needle is derived at the as-of date so the
  control remains meaningful for historical reports.
- **A `--determinism-check` that times out.** `4`, never a pass.

## Internal behaviour

1. Loads config and resolves the repo root and tracker DB path.
2. Validates the window (`window.to` must equal `--as-of`).
3. Selects the sample (delegating to `cycle/select_sample.py` when sampling) and computes the reopen
   block via `closure/reopen_rate.py` in **every** mode (CT-006).
4. Reconstructs per-stage elapsed time and token cost from recorded evidence; emits `UNMEASURED` plus
   the missing instrument's name wherever no instrument exists.
5. Runs the CT-009 control needle (present id must be found; `ATM-99999-NEGATIVE-CONTROL` must not).
6. Cross-checks `--hand-verified` when supplied; a mismatch is exit `1`.
7. Writes `--out` and exits per the table.

## Related scripts

**Calls** `scripts/fastcycle/lib/fc_common.py`, `scripts/fastcycle/cycle/select_sample.py`,
`scripts/fastcycle/closure/reopen_rate.py`.

Contract: `specs/004-fast-dev-cycles/contracts/cycle-time-report-cli.md`; data-model V-CR-2; anchors
CT-004, CT-006, CT-009.

See also `docs/scripts/select_sample.py.md` (the sampler this consumes) and
`docs/scripts/baseline_replay.sh.md` (the "before" baseline these claims are measured against).

## Last verified

2026-12-04 — `python3 -c "import ast;ast.parse(open('scripts/fastcycle/cycle/cycle_report.py').read())"`
→ exit `0`. `python3 scripts/fastcycle/cycle/cycle_report.py` with no arguments exits `2` with a usage
message (required `--config`, `--as-of`, `--window-days`, `--out` absent).
