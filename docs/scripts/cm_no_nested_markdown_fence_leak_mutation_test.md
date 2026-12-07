# cm_no_nested_markdown_fence_leak_mutation_test.sh — the §1.1 proof that four distinct fence leaks are caught and prose is not

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:49:00Z |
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

The paired mutation for `cm_no_nested_markdown_fence_leak.sh`
(`CM-NO-NESTED-MARKDOWN-FENCE-LEAK`, HXC-159 T-P9.03 F-19). The gate asserts that a fenced block nested
inside a longer fence uses a strictly shorter run-length (CommonMark), so a nested diagram cannot
terminate its parent fence and leak out into the surrounding document.

Fixtures are sandboxed files under `mktemp -d` — never the real tree (§11.4.84):

| Case | Fixture | Required | Signature |
| --- | --- | --- | --- |
| GOLDEN-GOOD | correctly nested: outer fence run-length strictly longer than every inner fence, a real mermaid diagram, a code sample inside a longer-fenced example block, and a second top-level mermaid diagram | PASS (`0`) | — |
| GOLDEN-BAD-1 | **the exact historical defect**: an inner ` ```mermaid ` opened inside an outer fence of the **same** run-length (the class fixed four times across B3 / T-P8.01 / T-P8.04 / F-10) | FAIL (`1`) | `S1` + `S3` |
| GOLDEN-BAD-2 | a raw diagram directive with **no fence at all** (the artifact-layer leaked-directive symptom) | FAIL (`1`) | `S2` |
| GOLDEN-BAD-3 | a mermaid fence opened with `~~~` but closed with a backtick-shaped line that never matches | FAIL (`1`) | `S4` |
| NEGATIVE CONTROL | only a normal, correctly-fenced **non**-mermaid code block, plus ordinary prose containing the word "graph" mid-sentence (never at line start) | PASS (`0`) | — |

`GOLDEN-BAD-3` is the case that justifies the fourth signature: the fence *characters* differ, so a
balance check based on run-length alone (`S1`) cannot see it. `NEGATIVE CONTROL` is the false-positive
guard — "graph" appearing in prose must not be read as a diagram directive, which would fire on almost
every document that discusses graphs.

Each FAIL case also asserts the gate **names the expected signature**, so a gate failing for an unrelated
reason cannot pass this test.

## Prerequisites

`bash`, `mktemp -d`, `printf`/`sed`, and the gate. The gate is invoked with `--quiet` optionally.

## Usage examples

```bash
bash scripts/gates/cm_no_nested_markdown_fence_leak_mutation_test.sh
bash scripts/gates/cm_no_nested_markdown_fence_leak_mutation_test.sh --quiet
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `== CM-NO-NESTED-MARKDOWN-FENCE-LEAK: PASS (5/5 cases) ==` |
| `1` | `== <NAME>: FAIL (<n> failing case(s)) ==` on stderr |
| `-` | **no environment/BLIND code** |

The gate's own codes are `0` PASS / `1` FAIL, and the test asserts them per case.

## What a FAIL means, and the top three causes

1. **`GOLDEN-BAD-1` passed** — the same-run-length nesting is accepted again. This class has been fixed
   four times in this repository's history; a fifth regression is a process finding, not just a bug.
2. **`GOLDEN-BAD-3` passed** — the `~~~`-opened / backtick-closed imbalance is invisible, so only a
   character-blind balance check exists.
3. **`NEGATIVE CONTROL` failed** — prose containing "graph" is being read as a directive. That refusal
   makes the gate unusable on any document that discusses diagrams.

## Related scripts

- `scripts/gates/cm_no_nested_markdown_fence_leak.sh` — the gate.
- `scripts/gates/cm_doc_reachability.sh`, `cm_diagram_embedded_not_orphan_mutation_test.sh` — the other document-structure gates.
- `Constitution.md` §1.1, §11.4.107(10), §11.4.258, §11.4.84.

## Last verified

2026-12-05T04:49:00Z — read directly from
`scripts/gates/cm_no_nested_markdown_fence_leak_mutation_test.sh` (lines 1–50 and the tail). Not executed here.
