# test_tier_route_failclosed.sh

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

T121 review finding regression test (SpecKit-004, US4). It proves `context/tier_route.py` **fails closed** on
the two input shapes the independent T121 review found routed silently:

- **F-TR2 (safety)** — a fixture with **no** `is_review_class` key (or a non-bool value) was routed to the
  default tier with exit `0`, so a review-class task could reach a cheap tier merely by omitting the flag
  (§11.4.252 fail-closed-on-dangerous-combination, §11.4.231(E) review pin). It must now be a usage error
  (exit `2`).
- **F-TR1** — a no-verifier fixture carrying `default_tier: "haiku"` routed to `haiku` (exit `0`), letting a
  fixture override the §11.4.231(A) default working tier the safety-net branch exists to guarantee — including
  to a tier §11.4.231(D.1) prohibits here. It must now be a usage error (exit `2`).

## Prerequisites

- `bash`, `python3`, `context/tier_route.py`, and `fixtures/tier_route/` (`tr_negctrl_no_verifier.json`,
  `tr_bad_review_routed_cheap.json`).
- `jq` is not required: the suite mutates fixtures with an embedded Python `json` load/dump.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_tier_route_failclosed.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Both fail-closed fixes hold AND both golden-FALSE controls still route as before. |
| `1` | A check failed. |
| `2` | The tool refused a mutated fixture as a usage error (the expected outcome for F-TR1/F-TR2 cases). |
| `4` | BLIND: the control needle found the tool or a fixture missing, so the zeros would be blind (`BLIND: tool or fixtures missing`). |

The `2` here is a *pass condition*, not a suite failure: the suite asserts that the tool exits `2`, so a reader
grepping logs for "exit 2" must not conclude the suite broke.

## Internal behaviour

- `run FIXTURE` invokes `python3 "$TR" route --fixture … --out …` and records `RC` plus stderr; `mutate SRC DST
  EXPR` re-serialises a fixture with a Python expression applied, then the mutated copy is routed.
- **Control needle first.** The suite refuses to proceed (`4`) unless the tool and both fixtures exist — the
  §11.4.201(4)/§11.4.273 discipline, so a missing file cannot read as "nothing routed wrongly".
- **Golden-FALSE controls (§11.4.201(1)):** the unmodified negative-control fixture MUST still route to
  `sonnet` with exit `0`, and the unmodified review fixture MUST still be refused with exit `1`. A fix that
  refuses everything fails this suite — the false-positive direction is explicitly guarded.
- **Hermetic:** every mutated fixture is written under `mktemp -d` and removed on exit; the checked-in fixtures
  are never modified.

## Edge cases

- `is_review_class` non-bool values are covered; a *string* `"true"` is the shape most likely to appear from
  JSON hand-editing, and whether it is treated as bool is UNCONFIRMED by this file.
- The refusal for a review-class fixture is exit `1` (a routed-but-refused verdict) while the two new
  fail-closed shapes are exit `2` (usage error). That distinction is deliberate but easy to miss: two different
  non-zero codes mean two different failure modes here.
- `default_tier: "haiku"` is the only prohibited tier exercised; the same override to another out-of-ladder
  value is not covered.

## Related scripts

- `test_tier_routing_red.sh` — the T109 RED baseline that defined the routing contract and its fixtures.
- `test_token_stability_red.sh`, `test_tool_deferral_red.sh` — the other Phase E (User Story 4) suites.
- `fixtures/tier_route/README.md` — the wire-format and tier-ladder documentation the fixtures assume.
