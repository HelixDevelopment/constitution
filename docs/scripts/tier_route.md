# tier_route.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T06:34:00Z |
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

`tier_route.py` assigns a model **tier and effort** per task class, under §11.4.231's lightest-capable-first
rule — with one hard exclusion that a reader must know before using it: **review-class work is refused
outright.**

It does not merely default a review to the top tier within the router. Review tier/effort belongs
exclusively to the already-landed `review/review_record.py`'s RB-004 refusal (`DESIGNATED_TIER="opus"`,
`DESIGNATED_EFFORT="xhigh"`) and to the contracts' "Designated review tier" term, which is never lowered or
routed. The same pin binds §11.4.211 merge-conflict resolution. So a review-class task must never be
*considered* by this router at all — routing it here, even to `opus`/`xhigh`, would create a second opinion
about a pinned substrate.

Plan task T-E06; SC-005, FR-023. Interim contract: `tests/fixtures/tier_route/README.md` and
`tests/test_tier_routing_red.sh` (T109).

## Prerequisites

- `python3`, a rule/config document declaring the tiers and, per class, whether a deterministic verifier
  exists.

## Usage examples

```bash
python3 scripts/fastcycle/context/tier_route.py route \
  --config tiers.json --task-class focused-debug --out route.json
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | A tier was assigned. |
| `1` | **Refused** — `refused=true` in the document; the class is review-class (or otherwise excluded), or the required tier exceeds every rung including the top one. |
| `2` | Usage error: malformed fixture, missing/invalid arguments. |

A refusal is exit `1` **with `refused=true` in the document**, not `4`: the tool reached a definite answer
("this router may not route this"), which is a finding about scope, not blindness about instrumentation. That
distinction is what lets an orchestrator tell "do not route" apart from "I could not decide".

## Internal behaviour

- **Two different rules apply depending on whether a deterministic verifier exists.** A class **with** one
  starts at the *lightest* tier declared to fit (`min_fitting_tier`, a given, not a guess) because a failing
  cheap attempt is caught mechanically and escalated. A class **without** one cannot rely on a cheap tier
  being corrected, so the router escalates rather than starting light — the cost of a wrong answer is paid in
  a shipped defect, not in a re-run.
- **The top-rung refusal**: when even the heaviest declared tier does not fit, the tool refuses (`1`) instead
  of silently clamping to the heaviest. Clamping would present an under-powered dispatch as a deliberate
  choice.
- The router is a **pure function of the declared rule table plus the task class**; it never inspects the
  live model roster, so its output is stable across hosts.

## Edge cases

- **An unknown task class** is a usage error, not a default to the middle tier.
- **A class whose declared effort exceeds the ladder** (for example `max` on a `sonnet < opus` roster) is
  refused rather than downgraded.
- **Fixture-authored vs live provenance** — the RED test drives fixtures; a live roster's actual availability
  is not this tool's question. Do not read its output as "this model is free right now".
- **Two classes sharing one rule row** route identically; the router keys on class, never on file paths.

## Related scripts

- `scripts/fastcycle/review/review_record.py` — owns the designated review tier this tool refuses to touch.
- `dispatch_prefix.py` — the other context-layer tool that is a pure function of declared inputs.
- `governance_subset.py` — produces the token measurements that make light tiers reachable.
