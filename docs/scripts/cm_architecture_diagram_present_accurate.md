# cm_architecture_diagram_present_accurate.sh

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

Implements `CM-ARCHITECTURE-DIAGRAM-PRESENT-ACCURATE` (§11.4.258): for every
architecture diagram a consumer DECLARES in its inventory, the diagram must be
real (a Mermaid block of the architecture class, with at least two edges — not a
single decoration node), ACCURATE against the declared element list (every
declared script / directory / submodule must appear as literal text INSIDE the
Mermaid block, so naming it only in prose does not count), GROUNDED (the
document records how it was verified: a `Status summary`, `Grounding` or
`Verification record` field), and free of `TODO` / `TBD` / `FIXME` /
`<placeholder>` residue inside the block.

## Prerequisites

- `bash`, `awk`, `grep`.
- A consumer-owned inventory TSV (`docs/diagrams/ARCHITECTURE_MANIFEST.tsv` by
  default, DATA per §11.4.35) with three TAB-separated fields:
  `diagram_id<TAB>diagram_path<TAB>required_element`, one row per element.
- The diagram documents referenced by the inventory, in this repository's
  usual Markdown-with-`Status summary` form.

## Usage examples

```bash
# this repository, defaults
bash scripts/gates/cm_architecture_diagram_present_accurate.sh

# a consumer project with another root and inventory
bash scripts/gates/cm_architecture_diagram_present_accurate.sh \
  --root /path/to/project \
  --manifest docs/design/ARCH_MANIFEST.tsv

# print the in-source contract
bash scripts/gates/cm_architecture_diagram_present_accurate.sh --help
```

Paired mutation proof (§1.1):

```bash
bash scripts/gates/cm_architecture_diagram_present_accurate_mutation_test.sh
```

## Edge cases

| Situation | Behaviour |
| --- | --- |
| Inventory absent, or declared zero elements | exit `2` BLIND — never a vacuous PASS (§11.4.201) |
| Diagram file absent or empty | FAIL `MISSING_OR_EMPTY` |
| Document has no ```mermaid block | FAIL `NO_MERMAID_BLOCK` |
| Only a `stateDiagram`/`sequenceDiagram`/no opener | FAIL `WRONG_DIAGRAM_CLASS` |
| Block has < 2 edges | FAIL `STUB_DIAGRAM` |
| `TODO`/`TBD`/`FIXME`/`<placeholder>` in the block | FAIL `PLACEHOLDER_RESIDUE` |
| No `Status summary`/`Grounding`/`Verification record` field | FAIL `NO_GROUNDING_FIELD` |
| Declared element only in prose | FAIL `MISSING_ELEMENTS` |
| Several blocks in one document | each is evaluated SEPARATELY |

## Internal behaviour

`mermaid_block <file> <n>` prints the body of the n-th fenced block. Every block
is judged on its own; the declared elements must be drawn together in ONE
architecture-class block. This per-block scoping was forced by a measured
defect: the first revision concatenated every block of the document, so one
flowchart anywhere in the file satisfied the class assertion for a diagram drawn
elsewhere — mutation case C4 of the sibling state-machine test PASSED a swapped
opener until the fix (root cause fixed, not the symptom).

Direction of the assertion is one-way by design: the gate proves every DECLARED
element is drawn; it does not police elements drawn but not declared (that would
force the inventory to mirror every node and add noise without adding proof).

## Related scripts

- `cm_architecture_diagram_present_accurate_mutation_test.sh` — §1.1 paired
  mutation proof (6 cases: golden-good, element removed, stub, prose-only,
  ungrounded, BLIND).
- `cm_dataflow_diagram_per_service.sh`, `cm_statemachine_diagram_per_stateful_entity.sh`,
  `cm_sequence_diagram_per_critical_workflow.sh` — the other three §11.4.258
  diagram-class gates, same shape.
- `cm_diagram_embedded_not_orphan.sh` — the REACHABILITY half of §11.4.258
  (this gate is the content/accuracy half).

## Last verified

2026-12-07 — `bash scripts/gates/cm_architecture_diagram_present_accurate.sh`
on this tree: `PASS — 1 declared architecture diagram(s)`, and its mutation test:
`SUMMARY pass=6 fail=0`.
