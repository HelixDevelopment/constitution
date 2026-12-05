# cm_zero_findings_monotone_ratchet_mutation_test.sh — the §1.1 proof that the invariant is `<=`, not `<`

**Revision:** 1
**Last modified:** 2026-12-05T05:24:00Z

## Overview

The paired mutation for `cm_zero_findings_monotone_ratchet.sh`
(`CM-ZERO-FINDINGS-MONOTONE-RATCHET`, §11.4.261(C)). The gate holds each finding class's live count against
its recorded ratchet ceiling.

Nine sub-cases in a disposable `mktemp -d` scratch tree (§11.4.84):

| Case | Mutation | Expected reason |
| --- | --- | --- |
| `T1` | golden-GOOD: every class strictly under its ceiling | PASS |
| `T2` | findings added so one class **exceeds** its ceiling | `RATCHET_EXCEEDED` |
| `T3` | restore | PASS |
| `T4` | a finding of a class with **no** ratchet-snapshot entry at all | `UNRATCHETED_CLASS_PRESENT` (implicit ceiling `0`) |
| `T5` | restore | PASS |
| `T6` | the ratchet-snapshot file **deleted entirely** | `RATCHET_SNAPSHOT_MISSING` — a hard **FAIL**, never BLIND |
| `T7` | restore | PASS |
| `T8` | a class's live count set **exactly equal** to its ceiling | **PASS** |
| `T9` | restore | PASS |

Two of these are the reason the file exists:

- **`T8` — the boundary.** The invariant is `live <= ceiling`, not `<`. A gate that refused on exact equality
  would block a project sitting precisely at its ratified debt level, which is a §11.4.201(1) FAIL-bluff and
  the single most likely way this gate gets switched off.
- **`T6` — missing snapshot is a FAIL, not BLIND.** A deleted ratchet file must fail loudly: an absent
  ceiling reads as "unbounded" to a naive implementation, and unbounded debt is exactly what the ratchet
  prevents.

`T4` is the implicit-ceiling rule: a class that appears for the first time has a ceiling of `0`, so the first
finding of a new class is a violation until the snapshot is deliberately extended.

## Prerequisites

`bash`, `mktemp -d`, the gate, and its ratchet snapshot file.

## Usage examples

```bash
bash scripts/gates/cm_zero_findings_monotone_ratchet_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every sub-case behaved as required (`MUTATION-TEST-SUMMARY: pass=9 fail=0`) |
| `1` | at least one sub-case did not |
| `-` | **no environment/BLIND code** |

## What a FAIL means, and the top three causes

1. **`T8` failed** — exact equality is refused. The boundary is `<` where it should be `<=`, and every project
   at its accepted debt level is blocked.
2. **`T6` passed** — a missing ratchet snapshot is accepted, so the ceilings vanish and the ratchet is
   unenforced while reading green.
3. **`T4` passed** — a brand-new finding class has no ceiling, so new classes can be introduced without
   ratifying the debt.

## Related scripts

- `scripts/gates/cm_zero_findings_monotone_ratchet.sh` — the gate.
- `scripts/gates/cm_zero_findings_audit_sweep_mutation_test.sh`, `cm_every_finding_closed_or_tracked_mutation_test.sh` — the rest of the §11.4.261 family.
- `scripts/gates/cm_script_docs_ratchet_mutation_test.sh`, `cm_gate_ledger_ratchet_mutation_test.sh` — the other monotone-decreasing ratchets, same ratchet family.
- `Constitution.md` §1.1, §11.4.261(C), §11.4.135, §11.4.201(1).

## Last verified

2026-12-05T05:24:00Z — read directly from
`scripts/gates/cm_zero_findings_monotone_ratchet_mutation_test.sh` (lines 1–40 and the tail). Not executed here.
