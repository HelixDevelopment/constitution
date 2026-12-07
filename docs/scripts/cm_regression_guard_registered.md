# cm_regression_guard_registered.sh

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
Asserts **§11.4.146(D3) LINK 3** of the status-custody chain: a registered guard must be an
**executable** artefact that has actually **emitted a verdict**. An unexecuted registration is
unvalidated instrumentation and proves nothing (**§11.4.115(F)**, **§11.4.226(6)**). The registry it
reads is `guard_registry` in the project's verdict store (`docs/custody.db` by default).

## Usage
```bash
scripts/gates/cm_regression_guard_registered.sh
scripts/gates/cm_regression_guard_registered.sh --quiet
scripts/gates/cm_regression_guard_registered.sh --db path/to/store.db --root .
```

## What it checks
| Check | Obligation |
| --- | --- |
| `C1` | the registry is non-empty (an empty registry is BLIND debt, not "nothing to guard") |
| `C2` | `guard_id` unique and non-empty; `item_id` non-empty |
| `C3` | every `guard_path` resolves **and is executable** |
| `C4` | `feature_class` ∈ `{runtime, artifact, source}` |
| `C5` | every registered guard carries ≥ 1 verdict row |
| `C6` | `registered_by` names a recorder (non-empty) |
| `C6b` | every named recorder resolves and is executable, so the registry is not hand-typed |

## Control needle
The same checks run against a synthetic registry with one planted violation per check (duplicate key,
blank id, absent guard, non-executable guard, out-of-set class, blank recorder). A missed plant makes
the instrument **BLIND (exit 2)** and no claim is made about the real registry.

## Honest boundary
This proves the registry is well-formed and observed. It does **not** prove each guard guards the
right thing, nor that a done-claiming item's full four-link chain holds — that join is
`CM-STATUS-CUSTODY-SWEEP`. Fingerprint/polarity pairing stays `CM-EVIDENCE-RECORDER-RECONCILED`.

## Exit codes
`0` PASS · `1` FAIL · `2` BLIND · `3` SKIP (no store, or an empty registry — never a PASS) · `64` usage.

## Related
- `scripts/gates/cm_regression_guard_registered_mutation_test.sh` — paired §1.1 mutation test
  (removes the executability half of the C3 condition; **run**, `MUTATION-TEST: PASS`).
- `docs/owed_gate_implementations.md` §`OWED-GATE-192` (bulk-registered name).

## Last verified
2026-12-06 — real store `docs/custody.db`: 34 guards, `VERDICT: PASS`; paired mutation test
`MUTATION-TEST: PASS`.
