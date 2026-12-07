# cm_architecture_diagram_present_accurate_mutation_test.sh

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

§1.1 paired mutation proof for `CM-ARCHITECTURE-DIAGRAM-PRESENT-ACCURATE`
(§11.4.258). Every case CHANGES THE CONDITION the gate asserts — the diagram
document's real content or the inventory's declared set — never the gate itself,
so the proof is about the condition and not about an artefact. The real tree is
never written: each case works in a `mktemp -d` sandbox seeded from the tracked
documents.

## Prerequisites

- `bash`, `sed`, `mktemp`.
- The tracked ground truth (`docs/diagrams/architecture.md`,
  `docs/diagrams/ARCHITECTURE_MANIFEST.tsv`) present in the project root.

## Usage examples

```bash
bash scripts/gates/cm_architecture_diagram_present_accurate_mutation_test.sh
bash scripts/gates/cm_architecture_diagram_present_accurate_mutation_test.sh --root /path/to/project
```

## Cases

| Case | Mutation (the condition changed) | Expected |
| --- | --- | --- |
| C1 | none — unmodified ground truth | PASS (0), the positive control |
| C2 | the `scripts/post_update_hook.sh` node removed from the diagram | FAIL (1) |
| C3 | every edge operator removed (isolated nodes only) | FAIL (1) |
| C4 | a declared element survives in the inventory but is drawn nowhere | FAIL (1) |
| C5 | the verification field (`Status summary`/`Grounding`/`Verification record`) removed | FAIL (1) |
| C6 | inventory emptied (nothing declared) | exit 2 BLIND, never a PASS |

## Edge cases

An empty inventory must be BLIND, not PASS: a green verdict over an empty
declaration is the decoration §11.4.227(A) forbids, and no case here accepts it.

## Internal behaviour

`seed <case>` copies the two tracked files into a per-case sandbox; `ok`/`bad`
tally the outcomes; the sandbox is removed through a `trap` using
`rm -rf "${scratch:?}"` (§11.4.287 — a guarded, non-empty target only).

## Related scripts

- `cm_architecture_diagram_present_accurate.sh` — the gate under proof.
- `docs/scripts/cm_architecture_diagram_present_accurate.md` — the gate's guide.

## Last verified

2026-12-07 — `SUMMARY pass=6 fail=0`.
