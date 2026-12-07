# cm_review_finding_class_recorded.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Honest boundary](#honest-boundary)
- [Related](#related)
- [Last verified](#last-verified)


## Overview

`CM-REVIEW-FINDING-CLASS-RECORDED` — §11.4.235(D). §11.4.235(D) makes the build-eligibility split decidable only through a recorded `finding_layer` from the closed set {source-defect, test-instrumentation, process-doc}, with an undecidable finding defaulting to source-defect and a per-slice verdict for a batched review. This gate asserts the review-record WRITER still carries that contract.

## Prerequisites

`bash` 4+, `python3` (the review-record writer is `py_compile`d, never imported).

## Usage examples

```bash
bash scripts/gates/cm_review_finding_class_recorded.sh [--root DIR] [--writer FILE] [--quiet]
```

Exit codes: `0` PASS · `1` FAIL · `2` BLIND · `3` SKIP · `64` usage.

## Edge cases

- A writer that does not compile ⇒ exit 2 BLIND (never a PASS).
- No writer at all ⇒ exit 3 SKIP: latent binding (§11.4.96), never a PASS.
- The closed vocabulary is consumer DATA (CM_FINDING_LAYERS).
- A prose mention of a layer name is a CARRIER, not the contract: C4 requires the conservative default in CODE (a branch treating a missing layer as source-defect).

## Internal behaviour

Five checks: a compile needle (the same probe must reject a deliberately broken source), the closed vocabulary, a rejection path for an out-of-set value, the conservative default in code, and per-slice verdict validation where an overall GO may not contradict a NO-GO slice.

## Honest boundary

proves the MECHANISM carries the vocabulary, the rejection path, the conservative default and the per-slice rule; it does not replay a live review record (the writer's own regression suite does that) and it does not judge whether a layer was classified correctly.

## Related

cm_review_finding_class_recorded_mutation_test.sh, CM-BUILD-ON-SOURCE-PROVEN-NOT-TEST-SIDE, scripts/fastcycle/review/review_record.py

## Last verified

2026-12-06T00:00:00Z — the gate and its paired mutation test both run green on this tree.
