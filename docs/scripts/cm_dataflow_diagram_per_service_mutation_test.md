# cm_dataflow_diagram_per_service_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Cases](#cases)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

§1.1 paired mutation proof for `CM-DATAFLOW-DIAGRAM-PER-SERVICE` (§11.4.258).
Each case mutates the ground truth (the flow document's content or the declared
service set) and asserts the verdict moves; the gate itself is never edited.

## Prerequisites

- `bash`, `sed`, `mktemp`.
- `docs/diagrams/data_flow.md` and `docs/diagrams/DATAFLOW_MANIFEST.tsv` present.

## Usage examples

```bash
bash scripts/gates/cm_dataflow_diagram_per_service_mutation_test.sh
bash scripts/gates/cm_dataflow_diagram_per_service_mutation_test.sh --root /path/to/project
```

## Cases

| Case | Mutation (the condition changed) | Expected |
| --- | --- | --- |
| C1 | none — unmodified ground truth | PASS (0), positive control |
| C2 | a declared service renamed out of the flow block (`scripts/badges` → `scripts/renamed-away`) | FAIL (1) |
| C3 | every edge operator removed | FAIL (1) |
| C4 | the verification field removed | FAIL (1) |
| C5 | inventory emptied | exit 2 BLIND |

## Edge cases

C2 is the load-bearing case: it proves the gate reads the FLOW BLOCK, not the
document's prose, because the name remains present in surrounding text.

## Internal behaviour

Sandbox per case via `seed`; cleanup through a `trap` with
`rm -rf "${scratch:?}"` (§11.4.287).

## Related scripts

- `cm_dataflow_diagram_per_service.sh` — the gate under proof.
- `docs/scripts/cm_dataflow_diagram_per_service.md` — the gate's guide.

## Last verified

2026-12-07 — `SUMMARY pass=5 fail=0`.
