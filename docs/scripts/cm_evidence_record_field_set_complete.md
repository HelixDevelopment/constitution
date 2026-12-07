# cm_evidence_record_field_set_complete.sh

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
Asserts **§11.4.268(A)/(C)** and **§11.4.115(F)**: an accepted evidence record must carry the complete
field set that makes a verdict machine-checkable — guard, item, polarity, exit code, artifact
fingerprint, evidence class, evidence path and run count. A record missing any of them is
metadata-only evidence and can never back a closure (**§11.4.226**). The store it reads is the
project's verdict store, `docs/custody.db` by default.

## Usage
```bash
scripts/gates/cm_evidence_record_field_set_complete.sh          # PASS/FAIL on the real store
scripts/gates/cm_evidence_record_field_set_complete.sh --quiet  # only failures + VERDICT
scripts/gates/cm_evidence_record_field_set_complete.sh --db path/to/store.db --root .
scripts/gates/cm_evidence_record_field_set_complete.sh --help
```

## What it checks
| Check | Obligation |
| --- | --- |
| `C1` | the required columns exist in `verdicts` |
| `C2` | no required field is NULL or blank |
| `C3` | `polarity`, `evidence_class`, `precondition_provenance` are in their closed sets |
| `C3b` | polarity agrees with the exit code (RED ⇒ exit ≠ 0, GREEN ⇒ exit = 0) |
| `C4` | a GREEN row carries `iterations >= 3` (§11.4.50) |
| `C5` | every `evidence_path` resolves in the tree |

Prints one `✅ PASS` / `❌ FAIL` line per check and a final `VERDICT: PASS|FAIL|SKIP` line, which is
the machine-readable value callers must parse — the exit code alone is not the verdict.

## Control needle
Before any verdict the same check functions run through the same code path against a synthetic
fixture store carrying **one planted violation per check**. A check that misses its plant makes the
instrument **BLIND (exit 2)** and no claim is made about the real store (§11.4.201(6)/(7)(b)).

## Honest boundary
Complete ≠ true. This gate proves a record is fully populated, never that it is honest: who wrote it
is `CM-GUARD-VERDICT-MACHINE-WRITTEN`, registry/stream reconciliation is
`CM-EVIDENCE-RECORDER-RECONCILED`, and real-target proof for live-labelled records is
`CM-LIVE-EVIDENCE-HAS-REAL-TARGET-FIELDS`. One mechanism per obligation (§11.4.251).

## Exit codes
`0` PASS · `1` FAIL · `2` BLIND (needle failed / store unreadable) · `3` SKIP (no verdict store in
this project — latent binding §11.4.96, never a PASS) · `64` usage.

## Related
- `scripts/gates/cm_evidence_record_field_set_complete_mutation_test.sh` — the paired §1.1 mutation
  test (mutates the C4 condition; **run**, `MUTATION-TEST: PASS`).
- `docs/scripts/cm_evidence_recorder_reconciled.md`, `docs/scripts/cm_guard_verdict_machine_written.md`,
  `docs/scripts/cm_live_evidence_has_real_target_fields.md`.
- `docs/owed_gate_implementations.md` §`OWED-GATE-092`.

## Last verified
2026-12-06 — real store `docs/custody.db`: `VERDICT: PASS`; paired mutation test `MUTATION-TEST: PASS`.
