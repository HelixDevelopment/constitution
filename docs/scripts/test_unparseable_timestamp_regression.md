# test_unparseable_timestamp_regression.sh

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

Regression for canon self-scan item 1 (`docs/design/canon_self_scan_triage_2026_10_31.md`):
`closure/reopen_rate.py`'s `is_retroactive_registration()` and `cycle/select_sample.py`'s
`detect_retroactive_registration()` wrapped a timestamp subtraction in `except Exception: return False`, so an
item whose `Opened`/closure `created_at` was missing or malformed was silently treated as an ordinary closure:
the reopen rate moved (measured RED: Bug closed `3`, rate `0.333333` instead of `2` / `0.0` with the retroactive
item excluded) with **no trace**, exit `0`.

That is the canonical silent-`except` defect: the number changes, nothing is logged, and the run reports
success. The suite is small (~90 lines) but covers six test types at once.

## Prerequisites

- `bash`, `python3`, `closure/reopen_rate.py`, `cycle/select_sample.py`, and the fixture
  `tests/fixtures/reopen_rate/negative_control_retroactive/tracker_export.json`.
- `CONSTITUTION_JEV_HOOK=off` is exported by the suite itself so the decision-layer hook cannot perturb a
  measurement run.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_unparseable_timestamp_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All checks held (`ALL OK`). |
| `1` | Any check failed (`FAILED`; ends with `exit $fail`). |

Only two codes: no `2`, no `77`. A missing fixture or tool surfaces as a check failure rather than a setup
error, which makes the first failure's message the only signal.

## Internal behaviour

The contract after the fix is hand-derived (§11.4.245 SPECIFIED oracle):

| Surface | Required behaviour |
| --- | --- |
| `reopen_rate.py` | still **COUNTS** such an item (retroactivity cannot be proven) but LISTS it under `unparseable_timestamps` (per type and overall) and warns on stderr, exit `0` |
| `select_sample.classify_exclusions()` | **EXCLUDES** it with an explicit `"unparseable-timestamp"` reason — a duration sample cannot rest on a corrupt timestamp — never silently keeps it |
| a well-formed export | byte-identical behaviour (no new key appears) |

`mkbad out EXPR` builds hostile exports by rewriting the fixture's values with a Python expression, so missing,
non-string, `null`, and malformed-string shapes are all derived from one real export rather than hand-copied.

The **paired §1.1 mutation** reverts the bare `except Exception: return False` and asserts the
`unparseable_timestamps` listing disappears — i.e. the check genuinely fails when the fix is removed. Without
that mutation the suite would only prove the listing exists, not that it is the fix.

## Edge cases

- The three surfaces disagree deliberately: `reopen_rate.py` counts-and-lists while `select_sample.py`
  excludes. A reader who assumes one shared rule will "fix" one of them into the other's behaviour and fail
  this suite.
- The mutation reverts a specific exception handler; a different regression that also loses the listing (for
  example a schema change) is caught only by the positive assertions, not by the mutation.
- The suite asserts on stderr warnings for `reopen_rate.py` but the exact wording is checked loosely
  (`grep`-style); a reworded warning still passes. UNCONFIRMED: whether the wording is pinned anywhere else.

## Related scripts

- `test_reopen_rate_state_red.sh` — the state-decision suite for the same tool.
- `test_select_sample_r5_regression.sh` — the sampling suite whose `detect_retroactive_registration` shares this
  rule and cross-checks the drift (its S7/S7b cases).
- `test_reopen_rate_red.sh` — the CT-006 contract that made the retroactive rule a first-class concern.
