# cm_sequence_diagram_per_critical_workflow.sh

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

Implements `CM-SEQUENCE-DIAGRAM-PER-CRITICAL-WORKFLOW` (§11.4.258): for every
critical workflow a consumer DECLARES, the document must draw a REAL Mermaid
sequence — a `sequenceDiagram` block, at least three message arrows (a two-line
sketch is not a sequence), and EVERY declared participant declared in that block
as `participant <X>` / `participant <X> as <label>` (or `actor`). A name that
merely appears in message text or prose does not satisfy a participant.

## Prerequisites

- `bash`, `awk`, `grep`.
- Consumer inventory TSV (`docs/diagrams/SEQUENCE_MANIFEST.tsv` by default),
  three TAB fields: `workflow_id<TAB>diagram_path<TAB>participant`.

## Usage examples

```bash
bash scripts/gates/cm_sequence_diagram_per_critical_workflow.sh
bash scripts/gates/cm_sequence_diagram_per_critical_workflow.sh --root . --manifest docs/diagrams/SEQUENCE_MANIFEST.tsv
bash scripts/gates/cm_sequence_diagram_per_critical_workflow_mutation_test.sh
```

## Edge cases

| Situation | Behaviour |
| --- | --- |
| Inventory absent / zero participants | exit `2` BLIND (never a vacuous PASS) |
| Document absent or empty | FAIL `MISSING_OR_EMPTY` |
| No sequence block | FAIL `WRONG_DIAGRAM_CLASS` |
| < 3 message arrows | FAIL `STUB_DIAGRAM` |
| Declared participant not declared in the block | FAIL `MISSING_PARTICIPANTS` |
| Several sequences in one document | each block judged separately; one block must declare all of that workflow's participants |

## Internal behaviour

Per-block evaluation (never whole-document concatenation — see the measured
defect recorded in the sibling state-machine guide). Participant matching
accepts both Mermaid declaration forms:

```mermaid
sequenceDiagram
    participant U as User
    participant install_constitution.sh
```

Arrows counted: `->`, `-->`, `->>`, `-->>`, `-x`, `--x`.

## Related scripts

- `cm_sequence_diagram_per_critical_workflow_mutation_test.sh` — 5 cases.
- `cm_architecture_diagram_present_accurate.sh`, `cm_dataflow_diagram_per_service.sh`,
  `cm_statemachine_diagram_per_stateful_entity.sh` — the sibling diagram classes.
- `cm_diagram_embedded_not_orphan.sh` — reachability of every declared diagram.

## Last verified

2026-12-07 — `PASS — 2 declared critical workflow(s) each drawn as a real
sequence with every declared participant`; mutation test `SUMMARY pass=5 fail=0`.
