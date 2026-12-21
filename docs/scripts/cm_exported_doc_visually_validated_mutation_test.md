# cm_exported_doc_visually_validated_mutation_test.sh — paired §1.1 test guide

| Field | Value |
| --- | --- |
| Revision | 10 |
| Created | 2026-12-18 |
| Last modified | 2026-12-20T12:30:00Z |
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

Exit 0: every case behaved as required. Exit 1: at least one did not. It takes tens of minutes on a loaded host (measured 2426 s (40 min 26 s) at load about 25 on 2026-12-20; the timeout cells wait out a 2 s limit each). Copies of the gate it writes get a `lib` link next to them, because the HTML arm finds its helper `lib/html_first_h1.py` through the gate's own directory; without the link the arm is BLIND and a mutant would be "killed" for the wrong reason.

## What it runs

1. Named cases G1 to G8, P1, P2, A, B, C, C2 to C4, C6, L1 and, since the G6S round 1 review, T1 (time-limit value), DV (`--decide` arguments), NP (`--no-pdf`), Z (0-byte HTML twin), FN (the 7 fenced trees), ND (control needle with a blind extractor), LO (locale-independent file order), C7 (a TERM-ignoring extractor) and N2 (no `timeout`: since round 6 the PDF arm prints its notice and still runs, the HTML arm is BLIND, so the run exits 2 with one notice per arm and `HTML arm CANNOT run` once).
2. The matrix (456 cells): the table is complete (the cross product of extractor state, HTML outcome, PDF outcome and pair
   layout, none missing, none twice), its rows are consistent and equal what the table's RULES derive (the rules are
   executed), `decide()` equals it, and every cell is run by behaviour as a real fixture. The layouts put the varied
   pair first, last and in the middle of one to three pairs (three-pair layouts: varied pair in slot 1, 2 and 3), with clean and
   defective companions before and after it, in a fixed walk order (the gate sorts with `LC_ALL=C`).
   Next to it, the class x position dimension (G6S-R2-1): each of the eight per-pair FAIL classes (HTML H1-ABSENT, PDF H1-ABSENT,
   PDF-UNREADABLE, HTML DEGENERATE, NO-H1, HTML UNVERIFIED, PDF DEGENERATE, PDF-EMPTY) at slot 1, 2 and 3 of a three-pair tree (24
   cells), two of one class in slots 1 and 3 (8), every ordered pair of two different classes (56): each cell checks the exact
   ordered FAIL lines and the `not rendered from <rel>` text. Case ORD builds twelve sibling directories in a scrambled
   creation order so that the sort cannot pass by the volume's directory order.
3. Mechanical mutants of the gate, each required to be killed by a deviating cell or a `decide()` row: every verdict
   of `decide()` flipped to every other, each precedence condition dropped, BLIND-before-FAIL, each half of the probe
   decision removed or weakened (including a partial phrase), the time limit removed, BLIND pre-empting FAIL for a
   broken tool, the disclosure dropped or limited to an absent tool, and a PASS message that overstates its PDF check.
4. Cross-pair state-leak mutants (the class behind G6S-R1-1): one per-pair variable reset or poisoned at the top of every
   pair, the reviewer mutants R1b, R27 and R1f, and eight more (pair count, PDF count, first unmeasured PDF, stale H1,
   arm switched off after a defect or a missing twin, extractor demoted after a defect). Each must be killed by a matrix
   CELL, not by `decide()` or a named case. Further mutants pin the time-limit validation, `--decide` validation,
   `--no-pdf`, the 0-byte twin rule, each fenced tree, the control needle, the unknown-token default arm and the locale pin.
   The review G6S-R2 mutants (PO1 to PO10, LKX1 to LKX12, UV1) are killed by the class x position cells or the matrix.
   Case C8 pins a TERM-ignoring grandchild that holds the pipe (the gate blocks as long as it lives; verdict still `PDF-UNREADABLE` timed out).

The test pins `LC_ALL=C` by default; run it a second time with `CMXDVV_TEST_LOCALE=en_US.UTF-8`; the result must not differ.
`CMXDVV_NO_POS_CELLS=1` replays the RED (the new mutants against the matrix alone, where they survive). A skipped-with-reason case is printed
and reported separately, never counted as a pass.

## Edge cases

- Cells needing a real `pdftotext`, or the ability to hide it from PATH, are skipped with a printed reason on a host
  that lacks it; the skip is never a pass for those cells.
- Case G5 uses a hand-written zero-text PDF (no Ghostscript), so it needs only `pdftotext`.
- The HTML-unreadable class needs a file the user cannot read; as root those cells (and mutant UV1) skip with a printed reason.
- One mutant is recorded as equivalent, not killed: FAIL-before-SKIP, because zero pairs cannot carry a defect.

## Round 4 additions (structural)

- WALK tree of 14 classes (in order, reversed, rotated; long, spaced and upper-case directory names; case-tie pair; lone md dirs) checked for the exact ordered FAIL lines, with a draining extractor shim that kills any stdin leak; RL (symlinked root), NL (newline directory name) and TERM (TERM during a slow mkdir leaves TMPDIR empty) cells.
- Every cell runs with `CMXDVV_PDFTOTEXT_TIMEOUT=20` (the timeout cells set their own) and checks TMPDIR for leaked scratch (TL1).
- All 19 reviewer mutants of review G6S-R3 plus controls K1-K3 and round-4 mutants NLN1, RS1, STL1, TRP1, UNR1, PIPE1 are adopted; each must die in a named cell.
- EQ1, EQ2 and EQ12 (stdin guards) were wrongly documented as equivalents in revision 3; round 5 kills them with the stdin-state cell (closed, open pipe, finite file). Documented equivalents added in round 5: TRP1 (the creation-time signal handlers only set a flag, so arming the EXIT trap just after clearing them changes no reachable state) and RA8 (`-eq` to `-ge` on `n_seen`/`total_md`: n_seen is incremented once per array element, so it can never exceed total_md).

## Round-5 axes (G6S-R4)

The WALK class table gained axes (cells derive from the axis, not from single defects): defect combinations within one pair (S x H x P triples, forward and reversed order); the symlink kind of each twin (HTML, PDF, dangling, symlinked directories and `.md` files inside the root); near-miss H1 twins (prefix, suffix, case, mid-word); caller stdin state (closed, open pipe, finite file); an extractor that leaves a writer behind (including a TERM-ignoring session-detached grandchild); extractor-output file creation failure; scratch mode under `umask 022`; unique scratch names for concurrent runs; TERM during scratch creation; `--root` under `.fc_worktrees/` or `submodules/`; `--help`; a path with a newline in a FAIL line. `CMXDVV_LIGHT=1` skips the 456-cell matrix and the old-mutant kill checks (it still builds every mutant); it is a fast iteration aid, not a proof. A run without `pdftotext` reports PDF-needing mutants as skipped, not SURVIVED.

## Round 6: reviewer mutants as files (review protocol v2)

`cm_exported_doc_visually_validated_reviewer_mutants_test.sh` replays the 19 mutants of review G6S-R5, 8 mutants of the round-6 changes and 18 of fix round 1 (the 14 reviewer mutants of review G6V2-R1 plus 4 more), and a cross-pair matrix over the real documents, from `scripts/gates/cm_exported_doc_visually_validated_mutants/` (`NAME.old` replaced by `NAME.new` once in the gate; `index.tsv` names each mutant's probe). A probe runs a small real tree through the real gate; the intact gate must give its documented outcome and the mutant a different one. A probe needing `pdftotext`, a non-root user or `setsid` is skipped with a printed reason, never counted as a pass. The RA8 visited-count check (`n_seen` against `total_md`) can only catch a loop that ends early; it cannot see a loop that visits too many files, which cannot happen because `n_seen` gets one increment per array element.

Fix round 2 (review G6V2-B): the PDF arm now reads `pdftotext -bbox-layout -l 2` and decides identity from layout blocks, so every hand-made extractor in this test emits the same block markup (`<block>`, `<line>`, `<word>` on their own lines) instead of plain text; the PIPE1 mutant text was re-pointed to the new extractor call. Real PDFs made with the test's own PDF writer are one block each and need no change. The review control K2 (a PDF whose text is only line breaks) is now a documented equivalent confirmed to survive every cell: block extraction never yields whitespace-only text. Result: 229 of 229 cases GREEN.

Fix round 4 (review G6V2-C): M1 is re-pointed to the first-`<h1>` (`sed -n 1p`) text; RM04 (UTF-8 entity folding of `&lt;`/`&gt;`) is added as a documented equivalent next to K2, because the extractor output never carries those entities after the exporter's escaping.

Fix round 5 (review G6V2-D): a three-block hand-written PDF cell (`mkpdf3`, `mb_check`, run with the axis cells) and the reviewer mutant RV5 (any largest-type block may carry the PDF identity) are added; before, every readable PDF of this test had one text block, so RV5 survived 230/230.
