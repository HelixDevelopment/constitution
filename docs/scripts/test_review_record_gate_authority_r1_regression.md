# test_review_record_gate_authority_r1_regression.sh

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

T048 restart, independent review **round 1**, report R7
(`docs/qa/t048_restart_round1_20261008/R7_review_record_metatest.md`). This is the regression suite for
the defect **class** "the gate trusts unauthenticated record fields" in `review/review_record.py`
(R7 B1/B2/I1/I2/I3/M-a).

The class members, as enumerated in `review_record.py`'s own "Verdict authority" module docstring, are:
verdict, findings, round, model tier, effort, reviewer identity, producer identity, same-round precedence,
evidence-path base, precheck `all_pass`/`schema`/`batch` binding, dispatch reuse, round budget, per-slice
verdicts, record body integrity, backfill rows, and seam/independence tier.

Every case drives the REAL `record` / `gate` CLI. Nothing here re-implements gate logic (§11.4.276(D)).
Each reviewer mutation M1..M4 from R7 B2 has a dedicated scenario in which **every other qualification
condition holds**, so removing the one guarded condition flips the verdict; the paired mutation runner is
`test_review_record_gate_authority_mutations.sh`.

## Prerequisites

- `bash`, `python3`, the real `review/review_record.py`, and the sourced helper
  `lib/review_record_genuine.sh` (real records are built through the real `record` CLI).
- A non-root uid is preferable; the tier legs depend on real ownership semantics.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_review_record_gate_authority_r1_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All checks pass. |
| `1` | Any check failed (the last line exits 0 only when the FAIL counter is zero). |
| `2` | Scratch dir unusable. |

Notably this round-1 suite emits **no `77`** — the SKIP-leg convention was introduced by round 2
(CON-033 round 3, R2-F3). So a leg that cannot run here would report `1` (a product failure) rather than
an honest SKIP. The sibling `_r2_`/`_r3_`/`_r4_` suites do emit `77`.

## Internal behaviour

- `fresh_case NAME` creates an isolated `records/` dir and a `: >`-truncated ledger per scenario, so no
  case can contaminate another's evidence store.
- **B1-C**: an edited record is inadmissible (`4`, `body_hash`) — and even with a re-computed `body_hash`
  it stays inadmissible because the verdict is re-derived from the reviewer's archived evidence.
- **B1-E**: a record whose `round` was edited away from the reviewer's archived round is inadmissible.
- **BF2**: a genuine live record relabelled `source=backfill` is inadmissible — a backfill row never
  carries live evidence.
- Cases assert both the refusal code AND the refusal text (`printf '%s\n' "$G_OUT" | grep -q "live-only"`),
  so a refusal for an unrelated reason does not count.

## Edge cases

- Round 1's guard set was superseded structurally in rounds 3 and 4 (record-as-pointer, positive
  ownership allowlist). Some cases here therefore assert behaviour that later rounds tightened — they
  remain valid but no longer exercise the current decision structure alone.
- The tier legs need real file ownership; on a host where the scratch dir is already group-writable the
  tier result will be `instance` for reasons unrelated to the case. UNCONFIRMED: whether the suite
  guards that precondition.
- The `2` path is only reachable when `mktemp -d` fails, which the file checks explicitly with a message
  on stderr.

## Related scripts

- `test_review_record_gate_authority_mutations.sh` — the paired-mutation runner for this round's mutants.
- `test_review_record_gate_authority_r2_regression.sh` … `_r4_regression.sh` — rounds 2–4, which replaced
  the structures this round patched.
- `test_review_record_backfill_evidence_r2_regression.sh` — the backfill-as-history rule asserted here
  (BF2/R2) in its own dedicated suite.
