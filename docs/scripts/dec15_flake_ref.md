# dec15_flake_ref.py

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

`dec15_flake_ref.py` is the T059 reference flake detector (SpecKit-004, plan T-C09, DEC-15). It is an
independent, from-scratch implementation of DEC-15's rule used **only** to prove the fixture verdict sequences
under `fixtures/flake_ledger/` are non-vacuous, before any claim is made about the absent real tool
(`gates/flake_ledger.py`). It must not be imported by, or inform the design of, that real implementation
(§11.4.240 producer ≠ verifier).

DEC-15's text, quoted verbatim in the header: *"a gate whose verdict differs across >= 2 of its last 10 runs
on an unchanged cache key is flaky."*

## Prerequisites

- `python3`. No network, no filesystem input.
- The **caller** is responsible for passing only same-key runs; this file cannot tell whether two verdicts
  came from different cache keys.

## Usage examples

```bash
python3 scripts/fastcycle/tests/lib/dec15_flake_ref.py PASS PASS FAIL PASS
# -> "STABLE minority=1 majority=PASS"
python3 scripts/fastcycle/tests/lib/dec15_flake_ref.py PASS FAIL PASS FAIL
# -> "FLAKY minority=2 majority=PASS"
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | A reference computation was printed — **in BOTH the STABLE and the FLAKY case**. |
| `2` | Malformed argument: a verdict other than `PASS`/`FAIL`, or no arguments at all (lines 55 and 59). |

The single most important thing about this contract: **exit 0 does not mean "stable"**. The verdict is in the
printed line, not in the status. This is stated explicitly in the header ("this is a REFERENCE COMPUTATION,
not a pass/fail judgement — the caller decides what STABLE/FLAKY means for its own test"), and it inverts the
polarity a C-001 reader would expect from code `1`. Codes `1`, `3` and `4` are never emitted.

## Internal behaviour

- **The counting mechanics are this file's own interpretation**, recorded rather than guessed into the real
  tool, because DEC-15 is silent on them. "differs across >= 2 of its last 10 runs" is read as: among the last
  `min(10, len(history))` runs, count how many disagree with the **majority** verdict (the minority count);
  flaky iff that minority count is `>= 2`.
- **A single dissenting run (minority count 1) is NOT flaky** under this reading — it takes at least two runs
  landing on the "wrong side" of the majority to prove the verdict is not a pure function of the unchanged
  key.
- **Only same-key runs are compared.** A key change legitimately changes the verdict and must never be
  mistaken for flakiness; enforcing that is the caller's job, which is why this limitation is stated in the
  header rather than checked.
- **Majority is reported alongside the minority count** so a caller can see the direction, not just the flag.

## Edge cases

- **A gate with fewer than 10 recorded runs** is evaluated over `min(10, n)`, so a 2-run history with one
  dissent is STABLE — "not yet evidence of flakiness", not "proven reliable".
- **An even split** (e.g. `PASS PASS FAIL FAIL`) has no strict majority; which side is reported as `majority`
  is an implementation detail of this reference that the real tool need not copy.
- **A verdict flip and a flip back** is two changes in the window and is FLAKY — the window is a multiset, not
  a trajectory.
- **Not covered:** cache-key validation, run ordering, or timestamps. `gates/flake_ledger.py` implements the
  real rule and is deliberately independent.

## Related scripts

- `scripts/fastcycle/gates/flake_ledger.py` — the real DEC-15 ledger this reference was written ahead of.
- `dec17_drift_ref.py` — the sibling reference for DEC-17's backstop drift rule.
- `bb_ref_bisect.py`, `dec07_key_ref.py`, `shard_ref.py` — the other references in this family.
