# test_token_stability_red.sh

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-05 |
| Last modified | 2026-12-23T23:14:06Z |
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

T110 (SpecKit-004, User Story 4 / Phase E) RED test for T119's separate, later measurement task: the **token
stability double-run** — each frozen sample item run twice on the same inputs, recorded tokens per item
compared against a pre-written tolerance, results under `qa-results/fastcycle/tokens/stability/` (plan.md
T-E07; SC-005, FR-021).

spec.md US4 AS3, quoted verbatim in the file, is the acceptance scenario: *"Given the same item run on the same
inputs twice, When token usage is compared, Then both runs are within a stated tolerance (the reduction is
stable, not a lucky run)."*

At authoring time `qa-results/fastcycle/tokens/` did not exist at all (confirmed live, never assumed), so there
was no T119 binary to wait on. The load-bearing, protectable **contract is the comparison logic itself** — the
delta percentage against the configured tolerance — which this file fixes now, independently, exactly as
`test_governance_subset_red.sh` fixed T112's selection contract before T112 existed.

## Prerequisites

- `bash`, `python3`.
- `config/fastcycle/thresholds.yaml` — written by **T003, before any run**, and the sole source of the
  tolerance. The tolerance is read from configuration, never hardcoded here.
- The already-landed `tokens/transcript_ingest.py` (T038) supplies per-item recorded token sums; T119 reuses it
  rather than introducing a new tool file.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_token_stability_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every case held and no item fell outside the tolerance. |
| `77` | Honest SKIP: every artefact-free check passed and at least one consumer-data section was skipped (not a full PASS). |
| `1` | Any case failed, or a run pair exceeded the configured tolerance. |
| `2` | Setup failure (scratch dir, missing tool, or unreadable thresholds file). |
| `130` / `143` | The `INT` / `TERM` traps fired: children reaped, temp dir removed, conventional status returned. |

The `SUMMARY pass=N fail=M total=N` line is the machine-readable result; a run with consumer artefacts absent skips only the consumer-data sections and exits `77` (see below); no `4`.

## Internal behaviour

- `stability_verdict` is a **DERIVED oracle** (§11.4.245): computed independently from spec.md AS3's own wording
  and this file's fixture data, never from a not-yet-existing T119 evidence file.
- The comparison is per item, not aggregate: an item outside tolerance FAILs that item, so a lucky aggregate
  mean cannot hide an unstable item — the "reduction is stable, not a lucky run" clause made mechanical.
- The test-type list in the suite covers unit (the verdict function), integration (paired run records), e2e
  (real CLI), determinism (repeated comparison), idempotency and a paired §1.1 mutation of the tolerance
  comparison.
- Producer ≠ verifier (§11.4.240): this file's author never performs the T119 measurement.

## Edge cases

- The ±10 % figure lives in `config/fastcycle/thresholds.yaml`; a missing or unparseable thresholds file is a
  setup failure, not a lenient default. UNCONFIRMED: whether the suite distinguishes "file absent" from "key
  absent" in its message.
- Zero-token items are the classic division-by-zero in a delta calculation; the suite's fixtures include a
  rate-limited-turn-shaped all-zero pair, but whether the oracle treats 0 → 0 as in-tolerance is defined only by
  the oracle's own code.
- Because the suite compares *recorded* pairs, it can only be as honest as the transcript ingest it reuses — a
  systematically under-counting ingest passes this suite.

## Related scripts

- `test_token_attribution_red.sh` — the per-item attribution suite whose ingest this one consumes.
- `test_tier_routing_red.sh`, `test_tool_deferral_red.sh` — the sibling Phase E suites.
- `config/fastcycle/thresholds.yaml` — the tolerance source (T003).

## Honest SKIP while the implementation is absent

While `qa-results/fastcycle/tokens/stability/` is absent under the resolved ROOT, only Section 1 (the evidence-presence check) and the real-tolerance checks that read `config/fastcycle/thresholds.yaml` are skipped, one
`SKIP-SECTION:` line each (reason `topology_unsupported`, the code of `lib/consumer_section.sh`; tracked placeholder
`CON-PENDING-T119-T116-IMPL`, triage `CON-PENDING-TRIAGE-B2`), through `lib/consumer_section.sh`. Every other
section still runs and a failure there is a FAIL; with no failure the exit is **77**, which `run_all.sh` reports as
SKIP (not a PASS). The test prints the resolved ROOT. An artefact that is empty, unreadable, a dangling symlink, or
present under the canon repository root but not under ROOT is a **FAIL**, never a SKIP. This test checks the PRESENCE of stability evidence only; it does not read or judge the evidence (its Section 7 says so), so garbage evidence does NOT make it fail.
The paired proof is [test_skip_t119_t116_mutation](test_skip_t119_t116_mutation.md).
