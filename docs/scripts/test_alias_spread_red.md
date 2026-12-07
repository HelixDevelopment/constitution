# test_alias_spread_red.sh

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

`test_alias_spread_red.sh` is the T128 RED baseline (SpecKit-004 "fast-dev-cycles", User Story 5 / Phase B)
for `orchestration/limit_class.py place` — T136's own, separate, later implementation task. It encodes plan.md
T-B07's dispatcher placement rule of DEC-22 (*"aliases near a recorded cap get no new long agents"*) and
tasks.md T128's own golden pair: *"8 agents over 4 aliases → ≤3 per alias; negative control: a single
operational alias → all placed on it, not refused"*. FR-016, FR-018.

## Prerequisites

- `bash`, `python3`, `mktemp -d`.
- The fixture corpus under `fixtures/alias_spread/` (three fixtures plus a `README.md`).
- Read `fixtures/alias_spread/README.md` before touching this file: it carries the full rationale, the
  placement rule, and the **closed wire-format vocabulary** the oracle uses.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_alias_spread_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check passed — the GREEN target once T136 lands. |
| `1` | A check diverged; today the absence check passing and the fixture checks failing is the expected RED state. |
| `2` | `mktemp -d` failed (`TMPDIR` unusable). |
| `130` / `143` | Killed by `SIGINT` / `SIGTERM`; the trap removes the temp dir and re-raises. |

The file also contains an inner `sys.exit(2)` inside its embedded `python3` oracle (line 415), which is the
*oracle's* usage error, surfaced to the harness as a divergence rather than being passed through — a caller
should not read the harness's `1` as the oracle's `2`.

## Internal behaviour

The checks run in a documented order:

1. **Absence check** — `orchestration/limit_class.py` (T135/T136) does not exist yet.
2. **Four §11.4.273 control needles** — the instrument is proven able to see before any assertion built on it
   is trusted.
3. **Fixture presence** — three fixtures plus `README.md`.

- **The contract status is unusual and stated plainly**: `limit_class.py` **is** covered by a real contract
  file (`contracts/agent-registry-and-handoff.md`), unlike T109/T118's `context/tier_route.py` which has none.
  But that contract's Components block fixes only the `classify` verb's CLI shape
  (`--signal <raw> --out <class.json>`, T-B06/T127/T135) and defines **no `place` verb at all**.
  `place` is therefore an **under-specified corner of an existing contract** — the T104/T108 situation, not
  the T109/T118 one. That distinction decides how a future implementer may extend the contract file.
- **Four control needles, not one**, because the oracle has four independent reading paths (fixture count,
  vocabulary, placement arithmetic, refusal detection). A single needle would only certify one.
- **The negative control is a first-class fixture**: one operational alias must receive *all* agents and must
  **not** be refused. A placement rule that refuses whenever any alias is near a cap fails this.

## Edge cases

- **8 agents over 4 aliases with `≤3 per alias`** requires distribution: `8 ≤ 4 × 3`, and the assertion is on
  the per-alias maximum, so a rule that dumps all 8 on one alias technically satisfies the *spread* but fails
  the cap.
- **A single operational alias** must be used, not refused — the false-positive guard that stops the rule
  from deadlocking a small fleet.
- **The closed vocabulary is fixed by the fixture README**, not by this script, so a wire-format change belongs
  in the README and the fixtures together.
- **Not covered:** real alias/limit telemetry. Everything is fixture-driven, so the rule is proven, not the
  integration with the live registry.

## Related scripts

- `fixtures/alias_spread/README.md` — the authoritative placement rule and vocabulary for this baseline.
- `test_affected_set_red.sh`, `test_anchor_citations_red.sh` — sibling RED baselines in this batch.
- `scripts/fastcycle/orchestration/limit_class.py` — the absent tool (T135/T136) this file pins.
