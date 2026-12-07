# test_review_record_gate_authority_r3_regression.sh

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

T048 restart, independent review **round 3**, area V3
(`docs/qa/t048_restart_round3_20261008/V3_review_record.md`) — a **STRUCTURAL** round under §11.4.276(E).
The defect class "the gate trusts record-supplied fields" had recurred for the third time (R1-B1, R2-F1,
R3-F2), so the decision structure was **replaced, not patched**:

1. **RECORD AS POINTER (R3-F2).** `gate` admits EVERY record under `--records` before any selection:
   `body_hash` and every selection field (`batch_id`, `change_ids`, `round`, `review_base`/`review_head`,
   `verdict`, `layers`, `reviewer`, `source`) is re-derived from the reviewer's archived evidence. Any
   record failing admission is exit `4` naming it; an archived reviewer verdict that no admitted record
   points at (a removed or relabelled record) is also exit `4` naming it. Selection and the decision use
   only evidence-derived fields.
2. **CAPABILITY needs three distinct principals (R3-F1, m3)** — REPLACED in round 4 (R4-F1) by the
   positive allowlist. The tier cases here were re-expressed for it; the replacement's own cases live in
   `test_review_record_gate_authority_r4_regression.sh`.
3. **Isolating cases** for the round-3 reviewer's mutants R3-M3..M12.
4. **Minors**: duplicate JSON keys refused (m2); byte-identical duplicate records decided independently of
   filename (m1); records symlinked outside `--records` refused (m3).

Case labels (`R3-xx`) are the ids the guard table (`test_review_record_guard_table.sh`) binds each guard to.

## Prerequisites

- `bash`, `python3`, the real `review/review_record.py`, `lib/review_record_genuine.sh`.
- The tier cases call the real module's own functions in-process on REAL files with real owners and modes
  — the third-principal positive control is the root-owned `/etc/hostname`.
- `setfacl` for the ACL legs; without it those legs SKIP and the suite exits `77`.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_review_record_gate_authority_r3_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All checks pass and nothing skipped. |
| `1` | Any check failed. |
| `2` | Scratch dir unusable. |
| `77` | Every check that ran passed, but at least one proof leg SKIPPED (`SKIP reason=proof_legs_skipped`): SKIP, never PASS. |

This suite carries the highest concentration of `4` assertions in the directory: 24 distinct
`grep`-verified expectations that the gate refuses a record as **inadmissible** with exit `4` while naming
the offending record. `4` is therefore the normal, expected outcome for most of the forged cases here, not
an error.

## Internal behaviour

- Admission runs **before** selection, over the whole store, so a case that would previously pass by
  simply not being selected now fails loudly. That is the structural change: selection can no longer hide
  a bad record.
- The `body_hash` is recomputed for every admitted record; a forged field plus a recomputed hash still
  fails, because the field is re-derived from the archived evidence rather than trusted.
- Symlink legs: a record symlinked outside `--records` is refused (m3), extending the round-5 hash suite's
  containment rule to admission time.
- Duplicate handling: byte-identical duplicates are decided independently of filename (m1), so renaming a
  record cannot change which one counts.

## Edge cases

- The root-owned `/etc/hostname` positive control assumes a conventional Linux layout; on a system without
  that path the third-principal case cannot be built and reads as a FAIL rather than a SKIP.
- Round 4 replaced the capability structure this round introduced; the tier cases here still pass but no
  longer describe the live decision path.
- Because admission walks every record, a store with thousands of archived records makes this suite slow
  itself — the reason `run_all.sh`'s per-test timeout exists.

## Related scripts

- `test_review_record_gate_authority_r4_regression.sh` — the round-4 replacement of this round's capability
  structure.
- `test_review_record_evidence_hash_r5_regression.sh` — the later forgeries against archived evidence.
- `test_review_record_guard_table.sh` — binds the `R3-xx` labels to guards and to mutant kills.
- `test_review_record_gate_authority_mutations.sh` — R3-M1..M11 mutants adopted verbatim.
