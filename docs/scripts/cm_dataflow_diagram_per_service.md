# cm_dataflow_diagram_per_service.sh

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

Implements `CM-DATAFLOW-DIAGRAM-PER-SERVICE` (§11.4.258): for every service a
consumer DECLARES, the declared data-flow document must draw it in a REAL flow —
a Mermaid block of the flow class (`flowchart`/`graph`), the service present as
literal text INSIDE that block, at least two edges (an isolated node is not a
flow), and the document carrying a verification field (`Status summary`,
`Grounding`, `Verification record`).

## Prerequisites

- `bash`, `awk`, `grep`.
- Consumer inventory TSV (`docs/diagrams/DATAFLOW_MANIFEST.tsv` by default),
  two TAB fields: `service_id<TAB>diagram_path`.

## Usage examples

```bash
bash scripts/gates/cm_dataflow_diagram_per_service.sh
bash scripts/gates/cm_dataflow_diagram_per_service.sh --root /path/to/project --manifest docs/design/FLOW.tsv
bash scripts/gates/cm_dataflow_diagram_per_service_mutation_test.sh   # §1.1 proof
```

## Edge cases

| Situation | Behaviour |
| --- | --- |
| Inventory absent / zero services | exit `2` BLIND (never a vacuous PASS) |
| Document absent or empty | FAIL `MISSING_OR_EMPTY` |
| No Mermaid block | FAIL `NO_MERMAID_BLOCK` |
| Block is not flowchart/graph | FAIL `WRONG_DIAGRAM_CLASS` |
| Service only in prose, absent from every flow block | FAIL `SERVICE_NOT_IN_FLOW` |
| < 2 edges in the block holding the service | FAIL `STUB_DIAGRAM` |
| No verification field | FAIL `NO_GROUNDING_FIELD` |
| Two services declared to two documents | each (service, document) pair judged independently |

## Internal behaviour

Each declared pair (`service`, `document`) is checked against every fenced block
of that document, and must find at least ONE flow-class block that both contains
the service literal and carries ≥ 2 edges. Blocks are never concatenated: a
document with several flows must draw the service in a flow of its own, not have
the name appear in some other block (measured defect in the first revision of the
sibling architecture gate, mutation case C4).

## Related scripts

- `cm_dataflow_diagram_per_service_mutation_test.sh` — 5 cases.
- `cm_architecture_diagram_present_accurate.sh`, `cm_statemachine_diagram_per_stateful_entity.sh`,
  `cm_sequence_diagram_per_critical_workflow.sh` — the sibling diagram classes.
- `cm_diagram_embedded_not_orphan.sh` — reachability of every declared diagram.

## Last verified

2026-12-07 — `PASS — 7 declared service(s) each drawn in a real, grounded
data-flow block`; mutation test `SUMMARY pass=5 fail=0`.
