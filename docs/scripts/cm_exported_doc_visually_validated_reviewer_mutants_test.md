# cm_exported_doc_visually_validated_reviewer_mutants_test.sh — reviewer-mutant replay guide

| Field | Value |
| --- | --- |
| Revision | 5 |
| Created | 2026-12-19 |
| Last modified | 2026-12-20T08:45:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

Replays the reviewer mutants of the CM-EXPORTED-DOC-VISUALLY-VALIDATED gate (review G6S-R5, 19 mutants, plus 8 of the round-6 changes, 18 of fix round 1 and 9 of fix round 2 (review G6V2-B) and 11 of fix round 4 (review G6V2-C: RM01-RM12 adopted, RM04 is an equivalent kept in the mutation test, RM08 obsolete because identity is now the first largest-type block; N2-first-h1 became N2-any-h1 and S1-sigpipe-q became S1-sigpipe-head); and 8 of fix round 5 (review G6V2-D: RV1, RV2, RV5, D1-paronly-top, D1-lateh1-pages9, D1-pdfsub-anywhere, D2-comment-strip, D2-comment-strip-other); 69 mutant files in all. The test also FAILs when a built `mkfx_` fixture is named by no `index.tsv` row (the shared root `one` is exempt), so an unindexed fixture can no longer hide. Fix round 2 deleted X07, X08 and A1 with the `PDF_LEAD_LINES` constant they pointed at; the reviewer mutants RB01 and RB02 (lead window 5 and 2) are obsolete for the same reason and are replaced by P4, a lead window of 2 blocks, killed by an exporter-rendered PDF with a notice above the H1) and, for the PDF arm, documents rendered by the repository exporter's own commands (pandoc, the tag sanitizer, weasyprint; skipped when one is absent): front matter, a three-line notice above the H1, a long wrapping H1, a longer sibling title, two documents with one file name, a body block equal to the H1. It also runs a cross-pair matrix over the real documents (every real HTML with every real PDF through the real gate: self pairs PASS, cross pairs FAIL) from files. `scripts/gates/cm_exported_doc_visually_validated_mutants/` holds `NAME.old` / `NAME.new` (an exact text of the gate and its replacement) and `index.tsv` (name, probe, description). For each mutant the test builds the mutant (the old text must occur exactly once and differ from the new), runs the mutant's probe, a small real tree through the real gate, and requires the intact gate to give the documented outcome and the mutant a different one.

## Usage examples

```bash
bash scripts/gates/cm_exported_doc_visually_validated_reviewer_mutants_test.sh
bash scripts/gates/cm_exported_doc_visually_validated_reviewer_mutants_test.sh --only R43-swallow
CMXDVV_GATE_UNDER_TEST=/path/to/older_gate.sh bash scripts/gates/cm_exported_doc_visually_validated_reviewer_mutants_test.sh
```

Exit 0: every mutant killed and every intact probe as documented (skips are listed). Exit 1: a survivor or a deviation. About 100 to 250 seconds (measured 2026-12-19, 114 checks).

## Edge cases

- A probe that needs `pdftotext`, a non-root user (the unreadable-directory walk) or `setsid` is skipped with the reason printed; a skip is never a pass.
- Signal probes inject a TERM into a copy of the gate with a DEBUG trap, or from a `mkdir` stand-in; nothing outside the test's own mktemp directory is touched and no signal goes to a process group other than the probe's own session.

## Related scripts

- [`cm_exported_doc_visually_validated_mutation_test`](cm_exported_doc_visually_validated_mutation_test.md) — the matrix and axis test
- [`cm_exported_doc_visually_validated`](cm_exported_doc_visually_validated.md) — the gate
