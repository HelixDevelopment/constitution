# cm_every_finding_closed_or_tracked_mutation_test.sh — the §1.1 proof that an absent findings ledger is a vacuous PASS, not a defect

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:44:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_every_finding_closed_or_tracked.sh` (`CM-EVERY-FINDING-CLOSED-OR-TRACKED`,
§11.4.261(D)). The gate asserts that every row of the mechanical zero-findings ledger is either
**closed** with `mitigation_evidence`, or **tracked** with a `tracker_ref` — §11.4.261's
"every finding either closed with evidence at the defect layer or tracked with an item and a
mitigation".

Eleven sub-cases, run in a disposable `mktemp -d` scratch tree (§11.4.84), each mutation paired with
a restore so a "stuck" gate cannot masquerade as a working one:

| Case | Mutation | Expected reason |
| --- | --- | --- |
| `T1` | golden-GOOD: one tracked row (ref + evidence) and one closed row (evidence) | PASS |
| `T2` | a row with `status="open"` | FAIL, `FINDING_STILL_OPEN` |
| `T4` | a tracked row with an empty `tracker_ref` | FAIL, `TRACKED_MISSING_FIELDS` |
| `T6` | a closed row with **no** `mitigation_evidence` field at all | FAIL, `CLOSED_MISSING_MITIGATION_EVIDENCE` |
| `T8` | an unrecognised status (`"wontfix"`) | FAIL, `UNRECOGNISED_OR_MISSING_STATUS` |
| `T10` | **false-positive guard**: the ledger file does not exist at all | PASS (vacuous) |
| `T3`,`T5`,`T7`,`T9`,`T11` | restores between mutations | PASS each time |

`T6` is the sharpest: the field is *absent*, not empty, so a gate that reads `""` and stops there
would treat it as satisfied. `T10` is the honest-boundary guard — the target state of
§11.4.261 is "zero findings outstanding", and a missing ledger **is** that state, so refusing it
would be a §11.4.201(1) FAIL-bluff.

## Prerequisites

`bash`, `mktemp`, the gate. The gate is pointed at the scratch tree, so the real ledger is never
read or written. Parses clean under `bash -n`.

## Usage examples

```bash
bash scripts/gates/cm_every_finding_closed_or_tracked_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every sub-case behaved as required |
| `1` | at least one sub-case behaved incorrectly (gate is decoration or broken) |
| `-` | **no environment/BLIND code** |

The machine-parsed final line is `MUTATION-TEST-SUMMARY: pass=11 fail=0`; the full-suite runner
reads the last twelve lines and the case lines carry fail words such as `correctly FAILED`.

## What a FAIL means, and the top three causes

1. **`T10` failed** — an absent ledger is treated as a violation. That makes "we have no findings"
   impossible to represent, so the finding it should represent is silently dropped instead.
2. **`T6` passed** — `mitigation_evidence` is being checked for *presence of the key* rather than
   for usable content, so a finding can be closed with no evidence at all.
3. **A restore case failed** — the gate caches its verdict across files. Nothing after that point in
   the run is trustworthy.

## Related scripts

- `scripts/gates/cm_every_finding_closed_or_tracked.sh` — the gate.
- `scripts/gates/cm_zero_findings_audit_sweep_mutation_test.sh`, `cm_zero_findings_monotone_ratchet_mutation_test.sh` — the sibling §11.4.261 pairs.
- `scripts/audit/zero_findings_sweep.sh` — the sweep that produces the ledger.
- `Constitution.md` §1.1, §11.4.261, §11.4.201(1).

## Last verified

2026-12-05T03:44:00Z — read directly from
`scripts/gates/cm_every_finding_closed_or_tracked_mutation_test.sh` (lines 1–55 and the tail). Not executed here.
