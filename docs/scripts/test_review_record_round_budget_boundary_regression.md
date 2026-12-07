# test_review_record_round_budget_boundary_regression.sh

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

CON-033 round 2 (review I6, reviewer mutant RM1, §11.4.276(D)): **the LAST legal round of the review-round
budget is a legal round.** The gate's guard `G-Q-ROUND-BUDGET` refuses `rec["round"] > ctx["round_budget"]`;
the reviewer's mutant `>=` (which refuses the last legal round) survived every suite, because no case
recorded a round EQUAL to the budget. The record side's guard `G-R-ROUND-BUDGET` has the same boundary and is
pinned here too.

This is a classic off-by-one coverage hole: every existing test used round 1..3 under a budget of 5, so the
boundary was never touched. Three cases are enough to pin it because they sit exactly on and either side of
the edge.

## Prerequisites

- `bash`, `python3`, the real `review/review_record.py`, and `lib/review_record_genuine.sh`.
- No special host facilities: the suite is deliberately dependency-free, and the file notes that it is **not**
  one of the suites the sub-clause kill ledger hashes, so adding it does not make that ledger stale.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_review_record_round_budget_boundary_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All three cases held (`[ "$FAIL" -eq 0 ]` as the final command). |
| `1` | Any case failed. |
| `2` | Scratch dir unusable (`mktemp -d` failed; message on stderr). |

There is **no explicit `exit 0`** in this file: the last statement is the test `[ "$FAIL" -eq 0 ]`, so the
suite's status is that expression's status. Nothing else — no `3`, `4`, or `77` — can be emitted, even
though a review_record suite elsewhere would SKIP a leg it cannot run.

## Internal behaviour

| Case | Setup | Assertion |
| --- | --- | --- |
| **B1** | round 5 under the default budget 5 | recorded, and COVERED by gate |
| **B2** | round 7 under `--round-budget 7` | recorded; COVERED with `--round-budget 7`; UNCOVERED (naming the budget) under the default 5 — the control proving the boundary is the budget, not "always covered" |
| **B3** | round 8 under `--round-budget 7` | refused by `record` (one past the end), with `grep -q "review-round budget 7"` on stderr and **no** `r8.json` written |

B3's three-part assertion is the discriminating one: a refusal that still wrote the file, or refused with a
different message, fails the case. `fresh_case` gives each scenario its own `records/` dir and a truncated
`ledger.jsonl`, so no case inherits another's evidence.

## Edge cases

- Only budgets 5 and 7 are exercised; a budget of 0 or a negative budget is not tested here. The tool's
  behaviour for a nonsensical budget is UNCONFIRMED by this suite.
- The record-side guard `G-R-ROUND-BUDGET` boundary is asserted through `record`'s refusal at round 8, but a
  round of exactly 0 is not covered — whether round numbering is 1-based is pinned only implicitly.
- B2 depends on the default budget being 5; if the project default ever changes, B2's second and third
  assertions change meaning together, which is why the file spells the default out in prose.

## Related scripts

- `test_review_record_gate_authority_mutations.sh` — the runner that adopts the round's mutants; this file
  supplies the boundary case that kills the `>=` mutant.
- `test_review_record_guard_table.sh` — binds `G-Q-ROUND-BUDGET` and `G-R-ROUND-BUDGET` to their isolating
  cases.
- `lib/review_record_genuine.sh` — builds the genuine records each case gates.
