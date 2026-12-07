# dec17_drift_ref.py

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

`dec17_drift_ref.py` is the T060 reference backstop drift detector (SpecKit-004 "fast-dev-cycles", plan
T-C10, research.md DEC-17). It is an independent implementation of DEC-17's rule, used **only** to prove the
fixture verdict pairs under `tests/fixtures/backstop/` are non-vacuous before any claim is made about the
absent real tool (`gates/backstop.sh compare`). It must not be imported by, or inform the design of, that
implementation (§11.4.240).

DEC-17, quoted verbatim in the header: *"A verdict that the full lane produces and the fast lane did not (a
drift) is a release blocker and automatically widens the affected-set rule for the offending gate (its map
entry is marked `force-full` until re-traced)."* VC-005 adds the special case: any gate **PASS in fast lane
but FAIL in full lane** is a release blocker.

## Prerequisites

- `python3`.
- Two lane documents shaped as `verdicts/v1`, reusing the schema
  `affected-set-and-verdict-cache.md`'s "Output schemas" section already defines:
  `{change_id, results: [{gate_id, verdict, source, evidence, duration_ms}], summary}`.
- Both lane files must exist and parse; there is no partial-read mode.

## Usage examples

```bash
python3 scripts/fastcycle/tests/lib/dec17_drift_ref.py fast.json full.json
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | No DRIFT lines — the lanes agree, or the full lane found nothing the fast lane missed. |
| `1` | `DRIFT_COUNT > 0` — this IS the drift judgement (header, lines 53–55). |
| `2` | Malformed input / usage (lines 89 and 95). |

**This reference is coded differently from its siblings**: unlike `dec15_flake_ref.py` and
`dec07_key_ref.py`, which always exit `0` on a successful computation, this file exits `1` when it finds
drift, "because DEC-17 drift is a release blocker by definition". Code `1` therefore means a **finding** here
— consistent with the C-001 row but *inconsistent with the other references in the same directory*, so a
caller of the `_ref` family cannot assume one uniform contract.

## Internal behaviour

- **A gate DRIFTS iff the full lane's verdict for it is FAIL and the fast lane did NOT also report FAIL for
  that same `gate_id`.** That single predicate covers both sub-cases in DEC-17's wording ("produce … and the
  fast lane did not"), so there is no separate code path for the VC-005 PASS-in-fast/FAIL-in-full case.
- **Both lanes are read as verdicts/v1 documents** rather than inventing a bespoke input shape for
  `backstop.sh`, per §11.4.6 (do not invent when something adjacent already exists). The header records this
  as an interpretation, not a restatement of the decision text.
- **Drift is per `gate_id`**, so a gate present in one lane and absent from the other is decided by the same
  predicate rather than by set difference alone.
- Names print as `DRIFT` lines so the caller can pipe them into a changelog; the count is what the exit code
  reflects.

## Edge cases

- **A gate only in the fast lane** cannot drift under this predicate (drift requires a full-lane FAIL), which
  is the intended asymmetry: the fast lane missing coverage is an affected-set question, not a drift.
- **Duplicate `gate_id`s within one lane** are not de-duplicated or refused — `UNCONFIRMED:` whether the
  caller is expected to guarantee uniqueness.
- **An empty full-lane document** yields no drift and exit `0`; that is a clean answer for the *rule*, not
  evidence the full lane ran.
- **Not covered:** the `force-full` widening itself. This reference decides drift only; marking the map entry
  is the real tool's job.

## Related scripts

- `scripts/fastcycle/gates/backstop.sh` — the real DEC-17 gate this reference precedes.
- `test_backstop_red.sh`, `test_backstop_compare_exit_codes_r2_regression.sh`,
  `test_backstop_compare_r3_regression.sh` — the suites that consume these fixtures and pin the real gate's
  exit codes.
- `dec15_flake_ref.py`, `dec07_key_ref.py`, `bb_ref_bisect.py` — the sibling references (note the differing
  exit polarity documented above).
