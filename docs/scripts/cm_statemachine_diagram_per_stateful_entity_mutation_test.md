# cm_statemachine_diagram_per_stateful_entity_mutation_test.sh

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

§1.1 paired mutation proof for `CM-STATEMACHINE-DIAGRAM-PER-STATEFUL-ENTITY`
(§11.4.258). Cases mutate the lifecycle document's real content; none edits the
gate.

## Prerequisites

- `bash`, `sed`, `mktemp`.
- `docs/diagrams/lifecycles.md` and
  `docs/diagrams/STATEMACHINE_MANIFEST.tsv` present.

## Usage examples

```bash
bash scripts/gates/cm_statemachine_diagram_per_stateful_entity_mutation_test.sh
bash scripts/gates/cm_statemachine_diagram_per_stateful_entity_mutation_test.sh --root /path/to/project
```

## Cases

| Case | Mutation (the condition changed) | Expected |
| --- | --- | --- |
| C1 | none — unmodified ground truth | PASS (0), positive control |
| C2 | every `ClosedOut` occurrence removed (a declared state lost) | FAIL (1) |
| C3 | `Fixed` renamed to `FixedByOtherName` (state survives only as a substring) | FAIL (1) |
| C4 | the first `stateDiagram-v2` opener swapped for `flowchart TD` | FAIL (1) |
| C5 | inventory emptied | exit 2 BLIND |

## Edge cases

C4 is a regression case with a forensic record: it FAILED against the gate's
first revision, which concatenated every Mermaid block of the document, so a
later state diagram kept satisfying the class assertion. The gate was fixed at
the root (per-block evaluation) rather than the test being weakened.

## Internal behaviour

Sandbox per case via `seed`; cleanup through a `trap` with
`rm -rf "${scratch:?}"` (§11.4.287).

## Related scripts

- `cm_statemachine_diagram_per_stateful_entity.sh` — the gate under proof.
- `docs/scripts/cm_statemachine_diagram_per_stateful_entity.md` — its guide,
  recording the per-block root cause.

## Last verified

2026-12-07 — `SUMMARY pass=5 fail=0` (C4 green only after the per-block fix).
