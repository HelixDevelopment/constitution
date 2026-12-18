# cm_exported_doc_visually_validated_mutation_test.sh — paired §1.1 test guide

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-18 |
| Last modified | 2026-12-18T12:08:00Z |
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

1. Named cases G1 to G8, P1, P2, A, B, C, C2 to C4, C6, L1 and, since the G6S round 1 review, T1 (time-limit value), DV (`--decide` arguments), NP (`--no-pdf`), Z (0-byte HTML twin), FN (the 7 fenced trees), ND (control needle with a blind extractor), LO (locale-independent file order), C7 (a TERM-ignoring extractor) and N2 (no `timeout`).
2. The matrix (328 cells): the table is complete (the cross product of extractor state, HTML outcome, PDF outcome and pair
   layout, none missing, none twice), its rows are consistent and equal what the table's RULES derive (the rules are
   executed), `decide()` equals it, and every cell is run by behaviour as a real fixture. The layouts put the varied
   pair first, last and in the middle, with clean and defective companions before and after it, in a fixed walk order
   (the gate sorts with `LC_ALL=C`).
3. Mechanical mutants of the gate, each required to be killed by a deviating cell or a `decide()` row: every verdict
   of `decide()` flipped to every other, each precedence condition dropped, BLIND-before-FAIL, each half of the probe
   decision removed or weakened (including a partial phrase), the time limit removed, BLIND pre-empting FAIL for a
   broken tool, the disclosure dropped or limited to an absent tool, and a PASS message that overstates its PDF check.
4. Cross-pair state-leak mutants (the class behind G6S-R1-1): one per-pair variable reset or poisoned at the top of every
   pair, the reviewer mutants R1b, R27 and R1f, and eight more (pair count, PDF count, first unmeasured PDF, stale H1,
   arm switched off after a defect or a missing twin, extractor demoted after a defect). Each must be killed by a matrix
   CELL, not by `decide()` or a named case. Further mutants pin the time-limit validation, `--decide` validation,
   `--no-pdf`, the 0-byte twin rule, each fenced tree, the control needle, the unknown-token default arm and the locale pin.

Run it in both `LC_ALL=C` and `LC_ALL=en_US.UTF-8`; the result must not differ. A skipped-with-reason case is printed
and reported separately, never counted as a pass.

## Edge cases

- Cells needing a real `pdftotext`, or the ability to hide it from PATH, are skipped with a printed reason on a host
  that lacks it; the skip is never a pass for those cells.
- Case G5 needs a zero-text PDF from `ps2pdf`; hosts where it writes nothing skip it (P2 covers the case by hand).
- One mutant is recorded as equivalent, not killed: FAIL-before-SKIP, because zero pairs cannot carry a defect.
