# test_review_record_subclause_cases.sh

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

T048 restart, V3 round 4, finding R4-F3 (§11.4.276(D), §11.4.194(6)(d)): the **isolating cases** for guard
sub-clauses that the mechanical sweep (`sweep_review_record_subclauses.sh`) found **SURVIVING** every earlier
suite.

Each case is named after the sub-clause id it isolates (`<GUARD-ID>#<n>`, as printed by
`lib/review_record_guard_analyzer.py list`) and holds every OTHER condition of that guard, so flipping only
that sub-clause changes the observed outcome. The file is explicit that the label is a human pointer and the
**kill ledger is the evidence** — a case whose name promises isolation but whose assertions are not
discriminating is caught by the ledger, not by reading this file.

## Prerequisites

- `bash`, `python3`, the real `review/review_record.py`, `lib/review_record_genuine.sh`.
- `setfacl` for the ACL sub-clauses; without it those legs SKIP and the suite exits `77`.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_review_record_subclause_cases.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All checks pass and nothing skipped. |
| `1` | Any check failed. |
| `2` | Scratch dir unusable. |
| `77` | Every check that ran passed, but at least one proof leg SKIPPED (`SKIP reason=proof_legs_skipped`): SKIP, never PASS. |

`FAIL` is evaluated before `SKIPPED`, so a run with both a failure and a skip reports `1`. This suite is one
of the files the guard table's kill ledger hashes, so editing it makes that ledger stale until the sweep is
re-run — a trap worth knowing before making a small fix here.

## Internal behaviour

- Every case drives the REAL `record` / `backfill` / `gate` CLI. Where only an internal function can reach a
  sub-clause, the real module's own function is called in-process on real files — never a re-implementation
  (§11.4.276(D)).
- `expect NAME GOT WANT NOTE` is the assertion helper; every case states the wanted value, so a case that
  silently returns the wrong thing fails with `got '…' want '…'`.
- `skip "LEG [LEG...]" WHY` records each skipped leg by name in `SKIPPED_LEGS` and prints a
  `SKIP: <leg> -- <why>` line, which is what the runner and the sweep parse.
- The cases exist in the shape they do because a mechanism test cannot generate them: `sweep_review_record_subclauses.sh`
  flips one `and`/`or` operand at a time, so a sub-clause that no case distinguishes survives by definition.

## Edge cases

- Case names encode the analyzer's ids; a renumbering by the analyzer orphans the mapping (the name becomes a
  lie) even though the case still runs. The ledger, not the name, is authoritative.
- ACL sub-clauses cannot be exercised on a filesystem without POSIX ACL support; those legs skip.
- Because the suite is in the ledger's hash set, a formatting-only edit invalidates recorded kill evidence
  until the sweep is re-run — which is a deliberate cost, not a defect.

## Related scripts

- `sweep_review_record_subclauses.sh` — the generator whose surviving sub-clauses these cases isolate.
- `test_sweep_review_record_subclauses_red.sh` — pins the sweep's own refusals (no silent success on an
  interrupted or empty sweep).
- `test_review_record_guard_table.sh` — checks that every sub-clause in the ledger has an isolating case here.
