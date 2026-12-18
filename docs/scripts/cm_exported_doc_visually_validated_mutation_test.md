# cm_exported_doc_visually_validated_mutation_test.sh — paired §1.1 test guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-18 |
| Last modified | 2026-12-18T09:47:09Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage examples](#usage-examples)
- [What it runs](#what-it-runs)
- [Edge cases](#edge-cases)

## Overview

The paired §1.1 test of [`cm_exported_doc_visually_validated`](cm_exported_doc_visually_validated.md). It runs the
gate against disposable scratch trees (never the repository's own records) and against mutants of the gate.

## Usage examples

```bash
env HOME="$(mktemp -d)" bash scripts/gates/cm_exported_doc_visually_validated_mutation_test.sh [--quiet]
CMXDVV_GATE_UNDER_TEST=/path/to/older_gate.sh bash scripts/gates/cm_exported_doc_visually_validated_mutation_test.sh   # replay the RED against another gate
```

Exit 0: every case behaved as required. Exit 1: at least one did not. It takes several minutes on a loaded host
(the timeout cells wait out a 2 s limit each).

## What it runs

1. Named cases G1 to G8, P1, P2, A, B, C, C2 to C4, C6 and L1 (see the test's own header).
2. The matrix: the table is complete (the cross product, none missing, none twice), its rows are consistent, `decide()`
   equals it, and every cell is run by behaviour as a real fixture.
3. Mechanical mutants of the gate, each required to be killed by a deviating cell or a `decide()` row: every verdict
   of `decide()` flipped to every other, each precedence condition dropped, BLIND-before-FAIL, each half of the probe
   decision removed or weakened (including a partial phrase), the time limit removed, BLIND pre-empting FAIL for a
   broken tool, the disclosure dropped or limited to an absent tool, and a PASS message that overstates its PDF check.

## Edge cases

- Cells needing a real `pdftotext`, or the ability to hide it from PATH, are skipped with a printed reason on a host
  that lacks it; the skip is never a pass for those cells.
- Case G5 needs a zero-text PDF from `ps2pdf`; hosts where it writes nothing skip it (P2 covers the case by hand).
- One mutant is recorded as equivalent, not killed: FAIL-before-SKIP, because zero pairs cannot carry a defect.
