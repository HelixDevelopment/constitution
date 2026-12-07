# test_backstop_red.sh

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

`test_backstop_red.sh` is the T060 RED test (SpecKit-004 "fast-dev-cycles", Phase 5 / User Story 2; plan.md
T-C10; FR-006, FR-022, SC-003). It proves three things *before* the T-C10 `gates/backstop.sh` implementation
(T077) exists.

- **(A) The tool is genuinely absent today** — a control needle, *measured* not assumed (§11.4.6):
  `constitution/scripts/fastcycle/gates/` is confirmed to hold nothing but `.gitkeep`, and no dedicated
  `contracts/*.md` file exists for T-C10, confirmed by a real directory listing **and** by
  `common-conventions.md`'s own explicit "open gap" listing of `$FC/gates/backstop.sh (T-C10)`.
- **(B) `dec17_drift_ref.py` is non-vacuous** — the `bs_selection_hole` pair genuinely encodes a drift (a gate
  the full lane FAILed, absent from the fast lane's selection) and `bs_negctrl_equal` genuinely encodes
  **no** drift, including a **shared genuine FAIL both lanes caught**. That last detail is the false-positive
  guard: the negative control is not merely "nothing failed anywhere".
- **(C) The guard-freshness-queue ordering reference is non-vacuous** (§11.4.226 / §11.4.189), expecting the
  order `GUARD-HIGH,GUARD-MID,GUARD-TIE,GUARD-NEVER` with `GUARD-FRESH` excluded.

## Prerequisites

- POSIX `sh`, `python3`.
- The fixtures under `fixtures/backstop/` (including `bs_freshness_queue/`) and the two references
  `lib/dec17_drift_ref.py` and `lib/guard_freshness_ref.py`.
- `consumer_section.sh` sources it, so the POSIX-`sh` and `$0`-root conventions of that helper apply.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_backstop_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every assertion passed (via `fc_consumer_exit 0`). |
| `1` | A divergence (`fc_consumer_exit 1`). |
| `77` | Passed, but a consumer-data section was skipped — `fc_consumer_exit`'s topology SKIP. |

Because it ends in `fc_consumer_exit`, a partial run cannot masquerade as a full PASS. There is no `2` of its
own and no `3`.

## Internal behaviour

- **Absence is measured with a directory listing, not assumed** — the (A) block is explicitly a control needle
  for "is the tool really not there", so a later landing of `backstop.sh` flips this RED test to FAIL, which is
  the desired signal.
- **Reference-vs-fixture validation rather than fixture-vs-assertion.** The fixture pairs are run through the
  references and the result compared to the expected shape, so a fixture that no rule could distinguish is
  caught before anyone claims the future tool "should" produce something.
- **Two references are exercised in one file** (drift and freshness-queue), because both are T-C10 subcommands;
  `dec17_drift_ref.py` is polarity-`1`-on-finding while `guard_freshness_ref.py` is polarity-`0`-always, so the
  file must read each reference's own contract rather than a shared convention.
- **The expected freshness order is written out in full** (`GUARD-HIGH,GUARD-MID,GUARD-TIE,GUARD-NEVER`,
  `GUARD-FRESH` excluded) so a re-ordering of the queue rule is a named failure rather than a silent change.

## Edge cases

- **`bs_negctrl_equal`'s shared genuine FAIL** is the case a lazy implementation gets wrong: both lanes FAILing
  the same gate is **not** drift, and the fixture proves the rule distinguishes them.
- **`GUARD-FRESH` excluded** rather than ranked last — freshness contract compliance removes a guard from the
  queue entirely, which is the difference between "ordered last" and "not in the queue".
- **`bs_selection_hole` is a selection hole, not a verdict difference** — the fast lane never *ran* the gate, so
  a rule keyed on comparing two present verdicts would miss it.
- **Not covered:** the real tool's own behaviour — the whole file is a baseline for an absent tool.

## Related scripts

- `test_backstop_compare_exit_codes_r2_regression.sh`, `test_backstop_compare_r3_regression.sh` — the real
  `backstop_compare.py` regressions that sit downstream of this baseline.
- `dec17_drift_ref.py`, `guard_freshness_ref.py` — the two references this file validates.
- `consumer_section.sh` — supplies `fc_consumer_exit` and the POSIX-`sh` root convention.
