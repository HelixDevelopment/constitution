# guard_freshness_ref.py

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

`guard_freshness_ref.py` is the T060 reference **guard-freshness-queue drain-order builder** (SpecKit-004
"fast-dev-cycles", plan T-C10). It is an independent implementation of the constitution §11.4.226 (clause 6)
guard-freshness-queue rule combined with §11.4.189's most-reopened-first ordering, used **only** to prove the
toy registry fixture under `fixtures/backstop/bs_freshness_queue/` is non-vacuous before any claim is made
about the absent real tool (`gates/backstop.sh freshness-queue`). It must not be imported by, or inform the
design of, that implementation (§11.4.240).

## Prerequisites

- `python3`. No network.
- A toy registry fixture declaring each guard's reopen count and its last-verdict age.
- No SOL-09 document is required or read — see the honest-boundary note below.

## Usage examples

```bash
python3 scripts/fastcycle/tests/lib/guard_freshness_ref.py fixtures/backstop/bs_freshness_queue/registry.json
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | A drain order was computed and printed (line 112 `return 0`). |
| `2` | Malformed input / usage (lines 99 and 104). |

Exit `0` means "the reference computed an order", not "every guard is fresh"; the ordering is the output.
Codes `1`, `3` and `4` are never emitted, so this reference is **polarity-different from
`dec17_drift_ref.py`** in the same directory (which exits `1` on a finding) — the `_ref` family does not share
one uniform contract.

## Internal behaviour

- **The rule is §11.4.226 clause (6) as quoted in the header**: *"every registered, topology-present guard
  carries a FRESHNESS CONTRACT (verdict on the CURRENT artifact fingerprint within a declared staleness
  budget) … the never-executed/stale/over-budget set feeds a STANDING risk-ordered re-run queue
  (most-reopened-first §11.4.189, then stalest-first)"*.
- **Two-key ordering**: most-reopened first, then stalest-first as the tiebreaker. The header states this is
  derived directly from §11.4.226's and §11.4.189's own text.
- **SOL-09 was checked with a real `find` and confirmed ABSENT from this checkout before writing the file**
  (§11.4.6), so the ordering mechanics are *not* fabricated from an unavailable document. That is a
  provenance statement, not a feature.
- **The toy registry is the unit of truth**: only registered, topology-present guards are candidates, so a
  guard absent from the topology is excluded rather than ranked last.

## Edge cases

- **A guard never executed** has no age; treating it as "infinitely stale" is the intended direction, but
  `UNCONFIRMED:` the header does not state its exact sentinel.
- **An empty registry** yields an empty order and exit `0` — a clean answer for the rule, not evidence any
  guard ran.
- **A tie on both keys** leaves the relative order to the sort's stability, which is not specified.
- **Not covered:** actually *running* the guard, executing the drain, or writing any verdict back. The real
  `backstop.sh freshness-queue` does that.

## Related scripts

- `scripts/fastcycle/gates/backstop.sh` — the real tool this reference precedes, via its `freshness-queue`
  subcommand.
- `dec17_drift_ref.py` — the sibling backstop reference; note the differing exit polarity.
- `fixtures/backstop/bs_freshness_queue/` — the toy registry this file exists to validate.
