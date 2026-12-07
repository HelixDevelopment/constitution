# test_batch_bisect_red.sh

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

`test_batch_bisect_red.sh` is the T056 RED test (SpecKit-004 "fast-dev-cycles", Phase 5 / User Story 2; plan.md
T-C06; SC-002, FR-005). It proves four things *before* the T-C06 implementation of
`constitution/scripts/fastcycle/gates/batch_bisect.py` exists.

- **(A)** the tool is genuinely absent today — a control needle, **measured not assumed** (§11.4.6).
- **(B)** the toy corpus under `fixtures/batch_bisect/` is **non-vacuous**: a real reference bisector
  (`lib/bb_ref_bisect.py`, a from-scratch standalone helper that never informs the real T-C06 implementation —
  the same role T051's `lib/dec07_key_ref.py` plays for its DEC-07 formula) genuinely runs a real toy gate
  against real toy trees and reproduces every fixture's `expected.json` **exactly**.
- **(C)** T056's three specifically-cited clauses are each covered by a **real, running** check: (1) a seeded
  batch with one bad change → bisection names it; (2) per-change verdicts equal individual runs; (3) two
  concurrent workers never receive each other's verdicts.
- **(D)** the task's own named paired-mutation anti-pattern is **proven caught, not merely asserted**: "attribute
  the batch verdict to every member → the attribution fixture FAILs", verified by comparing a real
  "naive-attribution" computation against the real reference.

## Prerequisites

- POSIX `sh`, `python3`, `git`, `mktemp -d`. No network.
- `fixtures/batch_bisect/` and `lib/bb_ref_bisect.py`.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_batch_bisect_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All assertions passed (`[ "$FAIL" -eq 0 ] && exit 0`). |
| `1` | At least one `bad()` fired (`exit 1` fallthrough). |

Only `0`/`1`; there is no `77` skip path, so a missing fixture fails rather than skipping. Note that the file
also *describes* an exit contract for the absent tool at line 363 — `"must exit 0 iff the batch (all changes
applied together) PASSes the gate, exit 1 iff it FAILs; result.json must ALWAYS be written"` — which is the
**tool's** contract, printed as part of the RED report, not this harness's status.

## Internal behaviour

- **`result.json` must ALWAYS be written**, even when the tool fails. That is the C-001-adjacent expectation
  pinned here: a finding still produces an inspectable document, so absence of the file is a distinct defect
  from a FAIL verdict.
- **Clause (3) — two concurrent workers never receive each other's verdicts — is the concurrency-hygiene
  clause**, and it is the one a naive implementation fails by sharing a scratch directory or a mutable
  per-batch output path.
- **The anti-pattern check (D) is a comparison, not a string assertion.** A naive-attribution computation is
  actually run and compared against the real reference, so the fixture is proven able to distinguish
  "attributed correctly" from "batch verdict smeared onto every member".
- **Fixture reproduction is exact** against each `expected.json`, so a re-generated fixture cannot drift from
  the reference silently.
- **The absence check is a measurement**, so T-C06 landing flips this RED test to FAIL — the intended signal.

## Edge cases

- **A batch where no single change is individually guilty** (an interaction defect) legitimately yields an empty
  `culprits` list while `batch_verdict` is FAIL — the reference models this and the fixtures must too.
- **`--gate` is a real invocation**; a hung gate is out of scope here (that is the round-2 regression's MINOR
  fix in `test_batch_bisect_r2_regression.sh`).
- **Concurrent-worker isolation** is proven against two workers, not N; `UNCONFIRMED:` whether the fixture
  exercises more than two.
- **Not covered:** the tool's own `wip-caps` file handling — that is the r2 regression's B-R2-5.

## Related scripts

- `bb_ref_bisect.py` — the reference bisector this file validates.
- `test_batch_bisect_r2_regression.sh`, `test_batch_bisect_r3_regression.sh`,
  `test_batch_bisect_r5_regression.sh` — the review-finding regressions for the same tool.
- `scripts/fastcycle/gates/batch_bisect.py` — the absent tool (T-C06) this baseline pins.
