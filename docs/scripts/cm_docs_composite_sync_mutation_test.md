# cm_docs_composite_sync_mutation_test.sh — the §1.1 proof that a stale export is caught, and that "switch off" is not "compliant"

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:35:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [PASS-expected (golden-TRUE)](#pass-expected-golden-true)
  - [FAIL-expected (the mutations)](#fail-expected-the-mutations)
  - [The two golden-FALSE shapes](#the-two-golden-false-shapes)
  - [The defect the gate itself closes](#the-defect-the-gate-itself-closes)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_docs_composite_sync.sh` (`CM-DOCS-COMPOSITE-SYNC`, §11.4.60). The gate
walks the eight documentation classes and fails if any `.html` or `.pdf` sibling is **older** than
its `.md`. This test proves it in both directions on throwaway fixture trees — the real repository
is never touched.

### PASS-expected (golden-TRUE)

| Case | Fixture |
| --- | --- |
| `COMPLIANT` | md + html + pdf siblings, siblings newer than the md |
| `EMPTY-SIBLING-OK` | a fixed class absent from the fixture is not a violation — only instances with a `.md` present are bound |

### FAIL-expected (the mutations)

| Case | Fixture | The defect |
| --- | --- | --- |
| `M1` | `docs/Issues.html` backdated to 2000-01-01 | stale export |
| `M2` | `docs/Fixed.pdf` backdated | stale export |
| `M3` | `docs/CONTINUATION.html` deleted | missing sibling |
| `M4` | `README.pdf` deleted | missing sibling |
| `M5` | `docs/x/Status.html` backdated | proves the recursive **Status fleet** is walked, not a hardcoded class list |

`M5` is the one that generalises: a gate that only knows the five named docs would pass `M1`–`M4`
while every `Status.md`/`Status_Summary.md` pair in the tree drifted.

### The two golden-FALSE shapes

| Case | Fixture | Required | Why |
| --- | --- | --- | --- |
| `M6` | siblings with the **same** mtime as the md | PASS | the invariant is "not older", not "strictly newer" — otherwise the gate demands spurious regenerations |
| `S2` | an empty tree | exit `2` (UNVERIFIED) | empty and clean must not look the same |

### The defect the gate itself closes

| Case | Fixture | Required |
| --- | --- | --- |
| `S1` | `DOCS_EXPORT=0` | exit `2`, never `0` |

`S1` is the case the whole test exists for in this repository's history: **a disabled switch is not
compliance.** A composite-sync gate that returns `0` when its exporter is switched off reports
agreement it never checked — the §11.4.201(6) false-null in its most literal form.

## Prerequisites

`bash`, `touch`, `date`, `mktemp`. **No pandoc or weasyprint is needed**: the gate compares mtimes
and presence only, so fixture siblings are tiny placeholder files. That the siblings have real
*content* is the exporter's problem, tested by `tests/test_export_docs_formats.sh`.

## Usage examples

```bash
bash scripts/gates/cm_docs_composite_sync_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | proof holds — 5 mutations FAIL the gate and 3 golden-FALSE/unverified cases are correctly not reported as PASS |
| `1` | a verdict was misclassified |
| `2` | environment error |

House convention including `2`. Note that `S1` and `S2` *expect* the **gate** to exit `2`; a `2`
from this test is a harness error, so the two meanings must not be conflated when reading logs.

## What a FAIL means, and the top three causes

1. **`S1` returned `0`** — switching the exporter off satisfies the gate. Every doc in the tree can
   then be stale while the composite badge reads green.
2. **`M6` FAILed** — equal mtimes are being treated as stale, so the gate demands a regeneration on
   every run and will be disabled by the first person who hits it.
3. **`M5` passed** — the Status fleet is not being walked recursively; only the named classes are
   checked. That is exactly the class of drift §11.4.60 exists to catch.

## Related scripts

- `scripts/gates/cm_docs_composite_sync.sh` — the gate.
- `scripts/testing/export_docs_formats.sh` — the exporter whose output the gate dates.
- `docs/scripts/cm_docs_composite_sync.md` — the gate's own guide.
- `Constitution.md` §1.1, §11.4.60, §11.4.12, §11.4.201(6).

## Last verified

2026-12-05T03:35:00Z — read directly from
`scripts/gates/cm_docs_composite_sync_mutation_test.sh` (lines 1–45 and the tail). Not executed here.
