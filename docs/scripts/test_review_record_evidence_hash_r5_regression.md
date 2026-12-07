# test_review_record_evidence_hash_r5_regression.sh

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

T085 US2 round-5 remediation regression (finding R4-I1, BLOCKING+IMPORTANT, 2026-10-02), re-pointed
2026-10-08 by T048 restart round 1 (R7 B1): every forgery below now attacks a **genuine live record's**
archived evidence, because backfill rows are history only and are never gate coverage. The previous
version of this file asserted that a hand-authored backfill row was COVERED — which was itself the
self-certification path R7 reported.

What makes each check discriminating rather than accidentally-refused: a forged evidence file carries a
*correct* content hash and the record's `body_hash` is recomputed, so each attack would be COVERED if its
guard were removed.

## Prerequisites

- `sh`, `python3`, the real `review/review_record.py`, and the sourced helper
  `lib/review_record_genuine.sh` (which builds the genuine record through the real `record` CLI, so the
  negative control is real, never hand-written).
- `$RR_TOOL` is exported by the caller of the helper.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_review_record_evidence_hash_r5_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All seven classes held (six attacks refused, one negative control COVERED). |
| `1` | Any check FAILed. |

This suite emits **no** `77`: it does not use the SKIP-leg convention that its sibling
`test_review_record_backfill_evidence_r2_regression.sh` uses. That inconsistency is real — a future leg
that cannot run here would have to exit `1` (read as a product failure) rather than `77`.

## Internal behaviour

The shared primitive is `_evidence_hash_verified()`: realpath containment against `--records`,
self-citation refusal, and content-hash binding. R7 I2 made relative citations resolve against the *citing
record's own directory* rather than the process cwd.

| # | Forgery class | Expected |
| --- | --- | --- |
| 1 | a symlink inside `--records` pointing at a file outside it | UNCOVERED |
| 2 | a symlinked **directory** inside `--records` pointing outside | UNCOVERED |
| 3 | a record citing its own file as its evidence | UNCOVERED (structurally unverifiable: a file cannot contain its own sha256) |
| 4 | a hand-written "live" record with `precheck_used:true` and no evidence | UNCOVERED |
| 5 | a `..` path escape to a file outside `--records` | UNCOVERED |
| 6 | negative control: the genuine live record | COVERED |
| 7 | content swapped in the archived verdict evidence after the record was written | COVERED before, UNCOVERED after |

Class 3 is documented as a *consequence* of the hash guard rather than as a separately discriminating
check — the header says so plainly, which is the honest reading of its own coverage.

## Edge cases

- Class 3 cannot distinguish "self-citation refused" from "hash mismatch" — both produce UNCOVERED. A
  regression in the self-citation guard alone would not be caught by this suite.
- Class 2 leans on symlink support; on a filesystem without symlinks the case cannot be built and would
  read as a FAIL rather than a SKIP.
- The suite never edits `--records` outside its own `SCRATCH` tree, so a real store is never at risk.

## Related scripts

- `test_review_record_backfill_evidence_r2_regression.sh` — the round-2 sibling using the same genuine-record
  helper and the same forgery-vs-control shape.
- `test_review_record_gate_authority_r3_regression.sh` — the structural round that made admitted records
  pointers to archived evidence, the structure this suite's hash binding guards.
- `lib/review_record_genuine.sh` — builds the genuine record used as class 6.
