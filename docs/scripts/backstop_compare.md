# backstop_compare.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T06:55:00Z |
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

`backstop_compare.py` is the DEC-17 **backstop drift detector**: it compares the full backstop lane's verdicts
against the fast lane's verdicts for the *same* change, and treats any gate the full lane FAILed but the fast
lane did not also FAIL as drift — a release blocker.

Two shapes of drift count, and both matter: the gate **absent** from the fast lane's results (a "selection
hole" — the fast lane never ran it) and the gate **present with a different verdict** (`PASS`/`SKIP`/`BLIND`).
The second shape is the one people argue about, and it is the one that ships defects: a gate that ran and
passed while the full lane failed it is not a hole, it is a wrong answer.

It also implements the force-full write-back: when drift is found, the fast lane's cached verdicts for that
change are not trustworthy, so the comparison writes back the full lane's results.

Plan.md T-C10; tasks.md T077; FR-006, FR-022, SC-003. Guard: `tests/test_backstop_red.sh` (T060). Wire format:
`tests/fixtures/backstop/README.md` (no `contracts/*.md` file names T-C10, confirmed absent by a real directory
listing).

## Prerequisites

- `python3`, a fast-lane `verdicts/v1` document and a full-lane one for the same `change_id`.

## Usage examples

```bash
python3 scripts/fastcycle/gates/lib/backstop_compare.py \
  --fast fast-verdicts.json --full full-verdicts.json --out drift.json
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | No drift: every gate the full lane FAILed, the fast lane also FAILed. |
| `1` | **Drift** — and exit `1` *is* the block (C-001 code `1` = a finding; here the finding is a release blocker). |
| `2` | Usage/config error: unreadable or malformed `verdicts/v1` input. |
| `4` | `BLIND` — a required lane document could not be read, so no comparison exists. |

`1` is not a soft warning that a wrapper may downgrade. In this tool the finding and the blocker are the same
exit; a caller that logs `1` and proceeds has disabled the backstop.

## Internal behaviour

- **Both lanes are read as `verdicts/v1`** (`{change_id, results: [{gate_id, verdict, source, evidence,
  duration_ms}], summary}`), the schema `affected-set-and-verdict-cache.md` already defines for the fast lane.
  No second shape is invented for the backstop (§11.4.6).
- **`SKIP` and `BLIND` count as "not FAIL"**, so a full-lane FAIL against a fast-lane `SKIP` is drift. This is
  the anti-euphemism rule: "we skipped it" is not "it passed".
- The comparison is per gate id per change, so a lane that ran *more* gates than the other is drift in one
  direction only — extra fast-lane gates are not drift.

## Edge cases

- **A fast-lane document with no results for a change** makes every full-lane FAIL drift; that is the
  selection-hole case, reported gate by gate.
- **Two lanes with different `change_id`s** is a usage error, not a comparison of unrelated runs.
- **A gate present in both lanes but with different evidence** and the same verdict is not drift — the
  comparison is over verdicts, and evidence differences are a separate question.

## Related scripts

- `backstop_run.py` — produces the full-lane document this consumes.
- `backstop_freshness.py` — the freshness queue that decides *which* guards need running at all.
- `catchset_compare.py`, `gate_audit.py` — the sibling gate-configuration proofs.
