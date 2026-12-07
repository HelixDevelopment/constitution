# cm_statemachine_diagram_per_stateful_entity.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T20:06:58Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Implements `CM-STATEMACHINE-DIAGRAM-PER-STATEFUL-ENTITY` (§11.4.258): for every
stateful entity a consumer DECLARES, a real Mermaid state diagram must draw it —
a `stateDiagram`/`stateDiagram-v2` block, at least two transitions, the entity
named in the document, and EVERY declared state present as a WHOLE state token
inside that block. `Fixed` is not satisfied by `Fixed.md`, and `InProgress` not
by the prose "in progress" — a lifecycle that silently loses a terminal state is
exactly the drift this gate exists to catch.

## Prerequisites

- `bash`, `awk`, `grep`.
- Consumer inventory TSV (`docs/diagrams/STATEMACHINE_MANIFEST.tsv` by default),
  three TAB fields: `entity_id<TAB>diagram_path<TAB>expected_state` (one row per
  state; several rows may name one entity).

## Usage examples

```bash
bash scripts/gates/cm_statemachine_diagram_per_stateful_entity.sh
bash scripts/gates/cm_statemachine_diagram_per_stateful_entity.sh --root . --manifest docs/diagrams/STATEMACHINE_MANIFEST.tsv
bash scripts/gates/cm_statemachine_diagram_per_stateful_entity_mutation_test.sh
```

## Edge cases

| Situation | Behaviour |
| --- | --- |
| Inventory absent / zero states | exit `2` BLIND (never a vacuous PASS) |
| Document absent or empty | FAIL `MISSING_OR_EMPTY` |
| Document never names the entity | FAIL `ENTITY_NOT_NAMED` |
| No state-diagram block | FAIL `WRONG_DIAGRAM_CLASS` |
| < 2 transitions | FAIL `STUB_DIAGRAM` |
| A declared state missing, or present only as a substring | FAIL `MISSING_STATES` |
| Several state machines in one document | each block judged separately; one block must carry ALL of that entity's states |

## Internal behaviour

Per-block evaluation, never whole-document concatenation. The first revision
concatenated all blocks and its mutation case C4 (swap a `stateDiagram-v2`
opener for `flowchart`) PASSED — another block in the same file was still a
valid state diagram, masking the defect. That was a real gate weakness, not a
test artefact, and it was fixed at the root: the class check and the state set
must both hold inside ONE block.

State matching uses `(^|[^A-Za-z0-9_])<state>([^A-Za-z0-9_]|$)`, so a substring
match cannot satisfy a state.

## Related scripts

- `cm_statemachine_diagram_per_stateful_entity_mutation_test.sh` — 5 cases,
  including the whole-token and wrong-class cases.
- `cm_architecture_diagram_present_accurate.sh`, `cm_dataflow_diagram_per_service.sh`,
  `cm_sequence_diagram_per_critical_workflow.sh` — the sibling diagram classes.
- `cm_diagram_embedded_not_orphan.sh` — reachability of every declared diagram.

## Last verified

2026-12-07 — `PASS — 3 declared stateful entity(ies) each drawn with every
declared state`; mutation test `SUMMARY pass=5 fail=0`.
