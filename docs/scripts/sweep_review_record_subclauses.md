# sweep_review_record_subclauses.sh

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

`sweep_review_record_subclauses.sh` is the **DYNAMIC half** of the `review_record.py` guard meta-check (T048
restart, V3 round 4, structural item (3); R4-F3, §11.4.276(C)/(D), §11.4.194(6)(d)).

For every guard sub-clause the analyzer derives from the source, it builds **one mutant flipping just that
sub-clause** in a scratch mirror, then runs the **FULL** `review_record` suite set against it — with no early
exit. A sub-clause's **isolating cases** are the checks that PASS on the unmutated control and do **not** PASS
on that mutant: measured, never hand-claimed.

Note the rename: it was `test_review_record_subclause_sweep.sh` until CON-033 round 2 (review I5). Under the
`test_*` name, `run_all.sh` ran it under its 240 s default bound, where it **always ended `rc=124`** — it is a
~70-minute *generator*, not a test. It now sits outside `run_all`'s `test_*.sh` glob and is run on demand or by
a scheduled runner.

## Prerequisites

- `bash`, `python3`, the analyzer (`lib/review_record_guard_analyzer.py`), the tool
  (`review/review_record.py`), and the review_record suite set.
- Roughly 70 minutes of wall clock for a full sweep. This is the reason it is not in the default run.
- A scratch mirror; the real tree is not mutated.

## Usage examples

```bash
bash scripts/fastcycle/tests/sweep_review_record_subclauses.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | `== sub-clause sweep: every mutant KILLED ==` |
| `1` | Survived/error mutants (each needs an isolating case, or an `EQUIVALENT` entry with its reason in the guard table). Also the control-RED failure and the "no sub-clause to sweep" case. |
| `2` | `analyzer failed` — the analyzer's `list` subcommand could not produce `subclauses.tsv`. |
| `77` | `SKIP reason=control_proof_legs_skipped` — the control-proof legs were skipped (a topology skip, outside the C-001 table). |

The `1` from line 151 is worth singling out: if the **control** run is not RED at a given test
(`-- kills would be meaningless`), the sweep aborts with `1` rather than reporting kills, because a kill
measured against a suite that never failed proves nothing.

## Internal behaviour

- **A control run precedes every kill claim.** Each suite is run against an unmutated mirror first; only
  suites that PASS there are eligible, and a suite that is already RED aborts the sweep.
- **The output is a KILL LEDGER bound to sha256 digests** of `review_record.py`, the analyzer, and every suite.
  That binding is what lets `test_review_record_guard_table.sh` prove the ledger **FRESH and COMPLETE without
  re-running the 70-minute sweep**. Any edit to the tool, the analyzer or a suite makes the ledger stale, and
  the guard table then FAILS until the sweep is re-run — a ratchet that cannot silently rot.
- **No early exit** (`no early exit` in the header): every mutant is measured against every suite, so the
  isolating cases are a complete matrix rather than the first hit.
- **Mutants live in a scratch mirror**, applied by AST position via the analyzer's mutant generator.

## Edge cases

- **An empty sub-clause list** aborts with `1` (`no sub-clause to sweep (analyzer list empty, or no ID
  matched)`) rather than reporting a clean sweep — the false-null guard.
- **Without the `test_*` prefix it no longer runs in `run_all.sh`**, so a regression in the sweep itself is
  caught by the guard table's staleness check, not by CI directly.
- **`77` means the control-proof legs were skipped**, so a `77` result says nothing about kills.
- **Not covered:** mutant kinds the analyzer cannot express (comparison-operator swaps, `any`→`all`, narrowed
  exception tuples). `mutate_tier_legs.py` generates those for the tier legs specifically.

## Related scripts

- `review_record_guard_analyzer.py` — derives the guarded set, decision constructs, sub-clauses and mutants
  this sweep consumes.
- `mutate_tier_legs.py` — complementary mutation grammar for the same tool's tier decision.
- `review_record_genuine.sh` — builds real records for the suites this sweep drives.
