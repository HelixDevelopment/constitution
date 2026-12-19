# cm_exported_doc_visually_validated_reviewer_mutants_test.sh — reviewer-mutant replay guide

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-19 |
| Last modified | 2026-12-19T17:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

Replays the reviewer mutants of the CM-EXPORTED-DOC-VISUALLY-VALIDATED gate (review G6S-R5, 19 mutants, plus 8 of the round-6 changes and 18 of fix round 1; 45 mutant files in all) and runs a cross-pair matrix over the real documents (every real HTML with every real PDF through the real gate: self pairs PASS, cross pairs FAIL) from files. `scripts/gates/cm_exported_doc_visually_validated_mutants/` holds `NAME.old` / `NAME.new` (an exact text of the gate and its replacement) and `index.tsv` (name, probe, description). For each mutant the test builds the mutant (the old text must occur exactly once and differ from the new), runs the mutant's probe, a small real tree through the real gate, and requires the intact gate to give the documented outcome and the mutant a different one.

## Usage examples

```bash
bash scripts/gates/cm_exported_doc_visually_validated_reviewer_mutants_test.sh
bash scripts/gates/cm_exported_doc_visually_validated_reviewer_mutants_test.sh --only R43-swallow
CMXDVV_GATE_UNDER_TEST=/path/to/older_gate.sh bash scripts/gates/cm_exported_doc_visually_validated_reviewer_mutants_test.sh
```

Exit 0: every mutant killed and every intact probe as documented (skips are listed). Exit 1: a survivor or a deviation. About 20 seconds.

## Edge cases

- A probe that needs `pdftotext`, a non-root user (the unreadable-directory walk) or `setsid` is skipped with the reason printed; a skip is never a pass.
- Signal probes inject a TERM into a copy of the gate with a DEBUG trap, or from a `mkdir` stand-in; nothing outside the test's own mktemp directory is touched and no signal goes to a process group other than the probe's own session.

## Related scripts

- [`cm_exported_doc_visually_validated_mutation_test`](cm_exported_doc_visually_validated_mutation_test.md) — the matrix and axis test
- [`cm_exported_doc_visually_validated`](cm_exported_doc_visually_validated.md) — the gate
