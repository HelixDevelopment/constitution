# test_reopen_rate_red.sh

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

T091 (SpecKit-004, User Story 3) is the RED baseline for `closure/reopen_rate.py` under plan.md T-D06 and
contract `cycle-time-report-cli.md` CT-006 ("reopen denominator"). At authoring time
`constitution/scripts/fastcycle/closure/` held only a bare `.gitkeep` — created by concurrent sibling US3
work — so the tool does not exist, and a bare directory-existence check would be the §11.4.201
false-positive refusal this suite's sibling `test_cycle_report_red.sh` already documents. The load-bearing
check is therefore **content**: no real `*.py` file, and specifically no `reopen_rate.py`.

What the four fixtures pin is the thing CT-006 exists to prevent: a reopen rate computed over a
**mismatched population**. A ratio of "reopened in window" over "closed in window" is meaningless when a
reopened item was never a member of the closed population.

## Prerequisites

- `bash`, `python3`.
- The embedded derived oracle (`derive_reopen_rate`) is a from-scratch re-implementation of the CT-006
  rule text, written from plan.md T-D06 plus the two already-reviewed sibling rules it reuses verbatim
  (`flag_retroactive_registration`, `detect_retroactive_registration`). It is a DERIVED oracle per
  §11.4.245 and is never imported by, or shared with, the eventual `reopen_rate.py` (§11.4.240).

## Usage examples

```bash
bash scripts/fastcycle/tests/test_reopen_rate_red.sh
```

```bash
# the run_all.sh member view
bash scripts/fastcycle/tests/run_all.sh
```

No flags and no environment overrides: each fixture's `expected_report` block is embedded, and the
oracle is recomputed in-process.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every fixture and the self-validation of the oracle held. |
| `1` | Any check FAILed (including "the tool exists but contradicts the hand-computed expectation"). |

The suite ends with `exit $fail`, where `fail` is `0` or `1` — so it emits no `2`, `3`, `4`, and no `77`.
Unlike most suites in this directory it has no SKIP path at all: a missing `python3` surfaces as a FAIL,
not a SKIP.

## Internal behaviour

- **(1) golden window.** A matched population — every reopened item genuinely IS a member of the same
  window's closed-item population — yields a real computed rate.
- **(2) golden-bad.** A fixture reproduces R1's own live "18 of 31" mismatched-population finding
  (`research/R1_baseline_cycle_time.md:64`, cited verbatim by CT-006 as "(R1 Table D caveat)"): an item
  reopened in the window with **no closure event anywhere in its history**. This must force
  `RATE_NOT_COMPUTABLE`, never a naive ratio of two mismatched counts.
- **(3) empty window.** Yields the literal message `no data in window [from, to]` — never a zero-valued
  statistic presented as a measurement.
- **(4) negative control (CT-5 addition).** A window containing a genuine retroactive registration — the
  exact `Opened → closure` `db_write` gap `< 60s` rule — must be EXCLUDED from both numerator and
  denominator, LISTED by id and reason, and the tool must still PASS (exit `0`) with the correctly
  adjusted rate. Fixtures (2) and (4) superficially look the same shape ("one item out of a small set
  needs special handling") but demand the OPPOSITE verdict.
- Every `expected_report` is hand-computed first in the fixture's own `_hand_computation` block, then
  independently re-derived, then asserted (§11.4.245).

## Edge cases

- The `60s` boundary is exactly the rule the two sibling implementations already encode; a fixture sitting
  exactly on `60.0s` is not exercised, so the inclusive-vs-exclusive reading is UNCONFIRMED here.
- Because `closure/` is a live co-edited directory, a sibling landing during a run can flip the absence
  check mid-flight; the suite's content check (any `*.py` present) is deliberately broader than
  "`reopen_rate.py` absent" for that reason.
- Once T100 lands, this file flips to a real contract check with no edit — it never branches on "does the
  tool exist yet" (§11.4.115: one source, two roles).

## Related scripts

- `test_reopen_rate_state_red.sh` — the round-1 review remediation that pins the `NO_DATA_IN_WINDOW`
  state decision and window-bound comparison of the same tool.
- `test_unparseable_timestamp_regression.sh` — the later fix for corrupt `created_at` values in the same
  retroactivity rule.
- `test_cycle_report_red.sh` — the sibling RED suite whose documented lesson about directory-existence
  checks this file applies.
