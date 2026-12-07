# check_provisional_verification_lines — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:19:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/validation/check_provisional_verification_lines.py` (5742 lines).
Tests: `scripts/validation/test_*` suites plus `pvl_reading_table.py` conformance.

## Overview

§11.4.290 enforcement: an item counts as **PROVISIONAL-DONE** while its Status is `Ready for testing`
or `In testing`, and that state requires a **scheduled verification job recorded on one line** in a
closed grammar. This checker reads the tracker database and refuses an item that claims
PROVISIONAL-DONE without a real job.

## Prerequisites

- `python3` (standard library).
- `docs/workable_items.db` (or the path given), and `config/verification_targets.tsv` under `--root`.

## Usage

```sh
python3 -I scripts/validation/check_provisional_verification_lines.py [--root DIR] [--targets FILE] \
    [--today YYYY-MM-DD] [--due-window-days N] [DB]
```

Defaults: DB `docs/workable_items.db`, `--root` the current directory, `--targets`
`config/verification_targets.tsv`, `--today` the UTC date, window 60 days.

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every PROVISIONAL-DONE item carries a valid, scheduled job |
| non-zero | at least one item's line is missing, malformed, names an unknown target, or is overdue |

The `--due-window-days` window is what turns "a job is named" into "a job is **scheduled**": a line
whose due date is in the past is a job that was promised and never ran, which is the state this check
exists to make visible rather than to accept.

## Edge cases

- **The grammar is closed.** Verification targets come from the declared `--targets` file; an item
  naming a target that is not declared is refused. Accepting any string lets "run the tests" satisfy a
  machine check while scheduling nothing.
- **Unicode confusables are a real bypass here.** The line is human-written, so it can be forged with
  look-alike characters. The checker carries a reading table built from **ICU** (UTS #39 confusable
  skeletons, NFKD, case folding, `Default_Ignorable_Code_Point`) rather than a hand-kept list, and
  [`pvl_reading_table`](pvl_reading_table.md) rebuilds it from ICU offline so the table can be
  verified rather than trusted.
- The checker does not use ICU at run time: it carries the built table between markers plus a
  `READING_TABLE_SHA256`, and refuses to run if the embedded table does not match its digest.
- `--today` exists so a decision (is this overdue?) is reproducible in a test; the real date makes the
  result change day to day by design.
- A non-defect item with `UNSET` states is not affected; the rule binds the PROVISIONAL-DONE statuses
  only.

## Internal behaviour

Open the DB read-only → select items in the PROVISIONAL-DONE statuses → parse each item's
verification line against the closed grammar → resolve the target against the declared targets →
compare the due date with `--today` → report per-item findings and exit.

## Related scripts

- [`pvl_reading_table`](pvl_reading_table.py.md) — the ICU-derived reading table and its digest.
- [`enumerate_decision_mutants`](enumerate_decision_mutants.md) — the decision-point census family
  this checker's own mutants are covered by.
- §11.4.290 — the optimistic-done mandate this enforces.

## Last verified date

2026-12-05 — docstring usage, defaults and the ICU-table contract read at this revision. Not
executed.
