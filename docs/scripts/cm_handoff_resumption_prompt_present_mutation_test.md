# cm_handoff_resumption_prompt_present_mutation_test.sh — operator guide (§11.4.18)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T22:45:00Z |
| Status | active |
| Anchor | §1.1 |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)


## Overview

The paired §1.1 mutation test for `scripts/gates/cm_handoff_resumption_prompt_present.sh`. It proves the gate is
genuinely load-bearing by mutating the CONDITION the gate asserts (D43) inside a
disposable `mktemp -d` scratch tree — never the real working tree (§11.4.84
quiescence) — then restoring the condition and asserting the gate re-evaluates
live rather than sticking on FAIL.

Every case class is represented: a golden-GOOD that must PASS, one mutation per
distinct failure mode, a restore, a §11.4.201(1) false-positive guard proving the
gate does not over-fire on compliant input, and the BLIND/SKIP paths (exit 2 / 3)
that must never be reported as PASS.

## Prerequisites

- `bash`, `mktemp`, and the gate under test from the same directory.
- No network, no credentials, no writes outside the scratch directory.

## Usage examples

```bash
bash scripts/gates/cm_handoff_resumption_prompt_present_mutation_test.sh
echo "exit=$?"   # 0 = every sub-case behaved as required
```

## Edge cases

- A mutation that still PASSes the gate is reported as `MUTATION-TEST-FAIL` and
  makes the run exit 1: a gate that cannot fail is decoration, not a gate.
- The false-positive guard fails the run if the gate rejects compliant input,
  which is the §11.4.201(1) FAIL-bluff in the opposite direction.
- The summary line `MUTATION-TEST-SUMMARY: pass=N fail=0` is emitted last so a
  suite runner's verdict parser reads a parseable outcome.

## Internal behaviour

Each sub-case writes a real fixture (a hook body, a registry, a document set) into
the scratch tree, runs the gate with `--root ""`, and compares the exit
code against the required one. Cleanup runs through a `trap` with
`${scratch:?must be non-empty}` so a failed trap cannot delete a real path
(§11.4.287).

## Related scripts

- `scripts/gates/cm_handoff_resumption_prompt_present.sh` — the gate this test pairs with.
- `docs/scripts/cm_handoff_resumption_prompt_present.md` — the gate's own operator guide.

## Last verified

2026-12-07 — every sub-case GREEN on `main` of this repository.
