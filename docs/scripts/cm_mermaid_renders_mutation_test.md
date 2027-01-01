# cm_mermaid_renders_mutation_test.sh — the §1.1 proof that a Mermaid block which does not parse is caught

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-24T03:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_mermaid_renders.sh` (`CM-MERMAID-RENDERS`, §11.4.258). The gap it closes is
stated precisely in the header: §11.4.258 requires a diagram be **"rendered non-blank and non-degenerate"**,
and nothing in this repository checked that. Before the gate existed, a Markdown file could carry a Mermaid
block that **does not parse** and every reachability and orphan check would still pass — because those read
**links**, not **renderability**.

The header's one-line framing is the argument for the whole class: *a picture nobody can see is the same
failure as a document nobody can reach.*

The test builds a disposable scratch tree (never the real working tree, §11.4.84 quiescence) holding one
known-good diagram, runs the gate, then mutates it.

## Prerequisites

`bash`, `mktemp -d`, and the gate `cm_mermaid_renders.sh` from the same directory. Parses clean under
`bash -n`.

## Usage examples

```bash
bash scripts/gates/cm_mermaid_renders_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every case behaved as required — the gate is proven not to be a tautology |
| `1` | a case did not (the gate did not refuse a mutated diagram, or refused the clean one) |
| `-` | **no environment/BLIND code**; a missing renderer or an unwritable temp root reads as a case failure |

## What a FAIL means, and the top three causes

1. **The broken-diagram case passed** — a Mermaid block that does not parse is accepted. Every document can
   then carry an unrenderable diagram while the reachability and orphan gates report it as linked.
2. **The clean diagram was refused** — the renderer is unavailable or the gate cannot tell a valid diagram
   from a broken one. Treat an absent renderer as BLIND before trusting any PASS from this gate.
3. **A no-op mutation** — the mutator's pattern drifted. Repair it; a case that cannot mutate proves nothing.

## Related scripts

- `scripts/gates/cm_mermaid_renders.sh` — the gate.
- `scripts/gates/lib/nested_fence_detector.py` — the CommonMark nested-fence audit that catches the sibling
  defect class (a fence that never closes).
- `scripts/gates/cm_diagram_embedded_not_orphan_mutation_test.sh` — the reachability half of §11.4.258.
- `Constitution.md` §1.1, §11.4.258, §11.4.84.

## Last verified

2026-12-05T05:48:00Z — read directly from `scripts/gates/cm_mermaid_renders_mutation_test.sh` (lines 1–16).
Not executed here.

## Amendment 2026-12-24 (B6, PR 126): SKIP 77 and the independent probe

The table above is superseded on one point. The script now has a third code:

| Code | Meaning |
| --- | --- |
| `77` | SKIP `topology_unsupported`: the gate answered BLIND for a known-good tree AND an independent `mmdc` run on the same block also failed (no mmdc, or headless Chrome not found: set `PUPPETEER_CACHE_DIR`). T6 (the no-renderer BLIND path) runs first; T1-T5 and T7 are not judged. |
| `1` | also: the gate answered BLIND although `mmdc` renders the known-good block directly. A gate broken towards BLIND is never skipped. |

The host is probed by running `mmdc` itself, never by asking the gate under test.
