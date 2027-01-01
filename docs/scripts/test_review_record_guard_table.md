# test_review_record_guard_table.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-23T18:15:21Z |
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

T048 restart, V3 round 4, structural item (3) (R4-F3; §11.4.276(C)/(D), §11.4.194(6)(d)). The defect class
**"a guard claimed with no isolating case"** recurred three times (R2-F6, R3-F3, R4-F3) because round 3's
meta-check trusted a HAND-MAINTAINED list of 19 functions, saw only `if` + return/append, and bound one
case to a whole compound condition. This file REPLACES that table with facts derived from the source plus
a measured kill ledger.

It is a **meta-check**: it does not test product behaviour, it tests whether the review_record test corpus
is honest about what it covers.

## Prerequisites

- `bash`, `python3`, the real `review/review_record.py`.
- `tests/lib/review_record_guard_analyzer.py` — the AST analyzer that lists decision constructs.
- `tests/fixtures/review_record_subclause_kills.tsv` — written by `sweep_review_record_subclauses.sh`; the
  suite FAILS if this ledger is stale or incomplete.
- `tests/fixtures/review_record_equivalent_subclauses.tsv` — the recorded-equivalent list with reasons.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_review_record_guard_table.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | The table is consistent AND every golden-bad self-validation case (GB1..GB11) was caught. |
| `1` | Any inconsistency, a stale or incomplete ledger, or a golden-bad case that was NOT caught. |
| `2` | Scratch dir unusable. |

No `77`: this suite has no environment-dependent proof legs, so it either can answer or it fails.

## Internal behaviour

| Check | Mechanism |
| --- | --- |
| **M1** | GUARDED SET is the call graph of `cmd_gate`/`cmd_record` from `lib/review_record_guard_analyzer.py`. **Every** decision construct in it — `if`/`elif`, `while`, `assert`, conditional expression, comprehension filter, `except` handler, boolean-valued return/assignment — carries `# guard: <ID>` or `# not-a-guard: <reason of >= 15 chars>` directly above its statement. A function added to the call graph is covered the moment it is called; nothing is hand-listed. |
| **M2** | Guard IDs are unique; no tag sits in a function outside the call graph (a stale tag); no `not-a-guard` tag lacks a reason. |
| **M3** | A `# guard:` tag on a NON-decision statement (a data-flow guard: key composition, merge, path list, strict parser hook) is bound in `DATA_GUARDS` to at least one mutation of the paired runner whose old text occurs exactly once and lands on that statement, or to `EQUIVALENT(<id>): <reason>`. |
| **M4** | The KILL LEDGER is **FRESH** — its sha256 of `review_record.py`, the analyzer, the genuine helper and every suite equal the current files — and **COMPLETE**: rows are exactly the current sub-clauses (same id, same leaf, same flip), each KILLED with at least one isolating case, or SURVIVED and listed in the equivalent file with a reason of at least 20 characters. An equivalence entry for a sub-clause that does not exist or was killed is itself stale and fails. |

**Golden-bad self-validation (GB1..GB11, §11.4.107(10)):** each perturbed copy of the inputs must make the
meta-check fail *for its own reason*. A meta-check that passes its own golden-bad fixture is the bluff this
suite exists to prevent.

## Edge cases

- Because M4 hashes the suite files, **editing any participating suite makes the ledger stale** until
  `sweep_review_record_subclauses.sh` is re-run. Some sibling suites explicitly note they are *not* hashed
  so that adding them does not invalidate the ledger.
- M3 accepts a data-flow guard only via an exact-text mutation anchor; a refactor that changes that text
  silently un-binds the guard until the table is updated — which M4's freshness check catches only if the
  sweep is re-run.
- The 15-character and 20-character minimums on reasons are style floors, not semantic ones: a 25-character
  non-explanation passes.

## Related scripts

- `sweep_review_record_subclauses.sh` — generates the mutants and writes the kill ledger this suite checks.
- `test_sweep_review_record_subclauses_red.sh` — the suite that pins the sweep's own refusal to report
  success when it did not sweep.
- `test_review_record_gate_authority_mutations.sh` / `test_review_record_subclause_cases.sh` — the two
  sources M3's data-guard bindings and M4's kill evidence point at.
- `lib/review_record_guard_analyzer.py` — the analyzer that defines the guarded set.

## Revision note (2026-12-23)

The two `if binding is None` type-narrowing checks in `review_record.py` carry `# not-a-guard:` tags with their reason, and the kill ledger was regenerated with `sweep_review_record_subclauses.sh --out`.
