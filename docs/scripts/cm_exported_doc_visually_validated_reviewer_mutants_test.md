# cm_exported_doc_visually_validated_reviewer_mutants_test.sh — reviewer-mutant replay guide

| Field | Value |
| --- | --- |
| Revision | 6 |
| Created | 2026-12-19 |
| Last modified | 2026-12-20T14:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

Replays the mutants of the CM-EXPORTED-DOC-VISUALLY-VALIDATED gate from files: 65 index rows (the test checks the count against `index.tsv`). Round 7 (structural replacement) retired the nine mutants of the deleted awk HTML scanner (X09, P3, S1, N1, N2, RM02, RM12, D2-comment-strip, D2-comment-strip-other; their probes are now rows of the 99-row HTML oracle) and added five gate-glue mutants H1..H5 (helper exit 3 read as a match, unmeasured arm not feeding `decide()`, an unusable `CMXDVV_HTML_PYTHON` falling through, a multi-line helper answer accepted, the twin compared through `norm` again). The probes of R01, R02, X10 and X12 moved to the source side of the comparison (the twin side no longer tag-strips or entity-folds). Every gate copy gets a `lib` link next to it, otherwise each mutant would be BLIND on its HTML arm and be "killed" for the wrong reason (found and fixed in round 7).

## Usage examples

```bash
bash scripts/gates/cm_exported_doc_visually_validated_reviewer_mutants_test.sh
bash scripts/gates/cm_exported_doc_visually_validated_reviewer_mutants_test.sh --only R43-swallow
CMXDVV_GATE_UNDER_TEST=/path/to/older_gate.sh bash scripts/gates/cm_exported_doc_visually_validated_reviewer_mutants_test.sh
```

Exit 0: every mutant killed and every intact probe as documented (skips are listed). Exit 1: a survivor or a deviation. About 280 seconds (measured 2026-12-20 on a host at load ~25: 172 checks, 0 failed, 0 skipped).

## Edge cases

- The test also checks both ways that every index probe has a fixture builder and a documented outcome and every built fixture is named by a row (E-3).
- A probe that needs `pdftotext`, a non-root user (the unreadable-directory walk) or `setsid` is skipped with the reason printed; a skip is never a pass.
- Signal probes inject a TERM into a copy of the gate with a DEBUG trap, or from a `mkdir` stand-in; nothing outside the test's own mktemp directory is touched and no signal goes to a process group other than the probe's own session.

## Related scripts

- [`cm_exported_doc_visually_validated_mutation_test`](cm_exported_doc_visually_validated_mutation_test.md) — the matrix and axis test
- [`cm_exported_doc_visually_validated`](cm_exported_doc_visually_validated.md) — the gate
