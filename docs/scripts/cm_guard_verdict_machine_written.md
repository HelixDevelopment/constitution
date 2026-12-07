# cm_guard_verdict_machine_written.sh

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
Asserts **§11.4.115(F)** at the structural layer: a verdict must be written by the harness and a
hand-written verdict must be **impossible**, not merely discouraged (**§11.4.240** — capability, not
instruction). The guarantee is carried by the store's own `CHECK (written_by = 'harness')`
constraint, and this gate proves the constraint exists, is satisfied by every stored row, and really
refuses a `written_by='hand'` insert.

## Usage
```bash
scripts/gates/cm_guard_verdict_machine_written.sh
scripts/gates/cm_guard_verdict_machine_written.sh --quiet
scripts/gates/cm_guard_verdict_machine_written.sh --db path/to/store.db --root .
```

## What it checks
| Check | Obligation |
| --- | --- |
| `C1` | the `verdicts` DDL carries a CHECK pinning `written_by` to the literal `'harness'` |
| `C2` | no stored row is anything but `written_by='harness'` |
| `C3` | on a private **copy** of the store, an INSERT with `written_by='hand'` is REFUSED by the database |
| `C4` | on the same copy, the same INSERT as `written_by='harness'` SUCCEEDS — the control needle proving C3's refusal comes from the constraint, not from an unrelated error |

The live store is never written: C3/C4 run against `sqlite3 .backup` output in a `mktemp -d`
(**§11.4.84**).

## Control needle
C4 is the needle, in both directions: a refusal that cannot be distinguished from a broken INSERT
path proves nothing (**§11.4.201(6)/(7)(b)**). If the harness INSERT is refused, the gate reports
**BLIND (exit 2)** instead of claiming a pass.

## Honest boundary
This proves the **store** refuses a labelled hand-written verdict. It cannot prove the process that
invoked the harness was the harness — that is bounded by producer/verifier separation
(**§11.4.240**, `CM-PRODUCER-NOT-VERIFIER-SCOPE-SPLIT`) and by `CM-EVIDENCE-RECORDER-RECONCILED`.

## Exit codes
`0` PASS · `1` FAIL · `2` BLIND · `3` SKIP (no store) · `64` usage.

## Related
- `scripts/gates/cm_guard_verdict_machine_written_mutation_test.sh` — paired §1.1 mutation test
  (inverts the refusal condition; **run**, `MUTATION-TEST: PASS`).
- `docs/owed_gate_implementations.md` §`OWED-GATE-192` (bulk-registered name).

## Last verified
2026-12-06 — real store `docs/custody.db`: `VERDICT: PASS`; paired mutation test `MUTATION-TEST: PASS`.
