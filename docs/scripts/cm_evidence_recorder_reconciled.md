# cm_evidence_recorder_reconciled.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T21:01:38Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [What it checks](#what-it-checks)
- [Control needle](#control-needle)
- [Honest boundary](#honest-boundary)
- [Exit codes](#exit-codes)
- [Related](#related)
- [Last verified](#last-verified)

## Overview
Asserts **§11.4.115(F)(2)** and **§11.4.268**: a GREEN verdict is proof only when it pairs a **prior
RED on a different artifact fingerprint** (the fix was actually deployed between the runs), and every
verdict must reconcile with the registry it claims to belong to. A stream that does not reconcile is
a record of runs, not of evidence.

## Usage
```bash
scripts/gates/cm_evidence_recorder_reconciled.sh
scripts/gates/cm_evidence_recorder_reconciled.sh --quiet
scripts/gates/cm_evidence_recorder_reconciled.sh --db path/to/store.db --root .
```

## What it checks
| Check | Obligation |
| --- | --- |
| `C1` | no verdict cites a `guard_id` absent from `guard_registry` (orphan verdict) |
| `C2` | the verdict's denormalised `item_id` equals its registry row's `item_id` (drift after a re-key) |
| `C3` | every guard carrying a GREEN also carries a RED |
| `C4` | every GREEN pairs a RED on a **different** `artifact_fingerprint` |
| `C5` | registry keys are unique, so the join is unambiguous |

## Control needle
The same checks run against a synthetic stream with one planted violation per check (duplicate key,
GREEN-only guard, same-fingerprint pair, drifted item id, orphan verdict). A missed plant makes the
instrument **BLIND (exit 2)** and no claim is made about the real stream.

## Honest boundary
This proves the stream is **internally consistent**. It does not prove the RED ran against the
genuinely-broken artifact (first-refusal, **§11.4.115(F)**) nor that the evidence class matches the
defect layer (**§11.4.226**) — those stay with their own gates, named here rather than silently widened.

## Exit codes
`0` PASS · `1` FAIL · `2` BLIND · `3` SKIP (no store, or an empty stream — never a reconciled pass) · `64` usage.

## Related
- `scripts/gates/cm_evidence_recorder_reconciled_mutation_test.sh` — paired §1.1 mutation test
  (neutralises the fingerprint-inequality condition; **run**, `MUTATION-TEST: PASS`).
- `docs/owed_gate_implementations.md` §`OWED-GATE-091`.
- `scripts/gates/cm_status_custody_sweep.sh` (the four-link chain this gate is one link of).

## Last verified
2026-12-06 — real store `docs/custody.db` (68 verdicts, 34 guards): `VERDICT: PASS`; paired mutation
test `MUTATION-TEST: PASS`.
