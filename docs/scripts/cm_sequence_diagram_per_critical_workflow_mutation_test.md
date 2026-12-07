# cm_sequence_diagram_per_critical_workflow_mutation_test.sh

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

§1.1 paired mutation proof for `CM-SEQUENCE-DIAGRAM-PER-CRITICAL-WORKFLOW`
(§11.4.258). Cases mutate the sequence document's real content; none edits the
gate.

## Prerequisites

- `bash`, `sed`, `mktemp`.
- `docs/diagrams/agent_selection_sequence.md`,
  `docs/diagrams/tracker_mirror_sequence.md` and
  `docs/diagrams/SEQUENCE_MANIFEST.tsv` present.

## Usage examples

```bash
bash scripts/gates/cm_sequence_diagram_per_critical_workflow_mutation_test.sh
bash scripts/gates/cm_sequence_diagram_per_critical_workflow_mutation_test.sh --root /path/to/project
```

## Cases

| Case | Mutation (the condition changed) | Expected |
| --- | --- | --- |
| C1 | none — unmodified ground truth (both declared workflows seeded) | PASS (0), positive control |
| C2 | `participant U as User` renamed to `participant U as Operator` | FAIL (1) |
| C3 | every message arrow removed | FAIL (1) |
| C4 | the `sequenceDiagram` opener swapped for `flowchart TD` | FAIL (1) |
| C5 | inventory emptied | exit 2 BLIND |

## Edge cases

The inventory names two workflows, so `seed` copies both documents: a clean case
that exercised only one file would not be the real condition.

## Internal behaviour

Sandbox per case via `seed`; cleanup through a `trap` with
`rm -rf "${scratch:?}"` (§11.4.287).

## Related scripts

- `cm_sequence_diagram_per_critical_workflow.sh` — the gate under proof.
- `docs/scripts/cm_sequence_diagram_per_critical_workflow.md` — its guide.

## Last verified

2026-12-07 — `SUMMARY pass=5 fail=0`.
