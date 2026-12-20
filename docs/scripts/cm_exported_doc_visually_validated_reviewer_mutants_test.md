# cm_exported_doc_visually_validated_reviewer_mutants_test.sh — reviewer-mutant replay guide

| Field | Value |
| --- | --- |
| Revision | 7 |
| Created | 2026-12-19 |
| Last modified | 2026-12-20T16:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

Replays the mutants of the CM-EXPORTED-DOC-VISUALLY-VALIDATED gate from files: 74 index rows (the test checks the count against `index.tsv`). Round 7 (structural replacement) retired the nine mutants of the deleted awk HTML scanner (X09, P3, S1, N1, N2, RM02, RM12, D2-comment-strip, D2-comment-strip-other; their probes are now rows of the 99-row HTML oracle) and added five gate-glue mutants H1..H5 (helper exit 3 read as a match, unmeasured arm not feeding `decide()`, an unusable `CMXDVV_HTML_PYTHON` falling through, a multi-line helper answer accepted, the twin compared through `norm` again). The probes of R01, R02, X10 and X12 moved to the source side of the comparison (the twin side no longer tag-strips or entity-folds). Every gate copy gets a `lib` link next to it, otherwise each mutant would be BLIND on its HTML arm and be "killed" for the wrong reason (found and fixed in round 7).

## Usage examples

```bash
bash scripts/gates/cm_exported_doc_visually_validated_reviewer_mutants_test.sh
bash scripts/gates/cm_exported_doc_visually_validated_reviewer_mutants_test.sh --only R43-swallow
CMXDVV_GATE_UNDER_TEST=/path/to/older_gate.sh bash scripts/gates/cm_exported_doc_visually_validated_reviewer_mutants_test.sh
```

Exit 0: every mutant killed and every intact probe as documented (skips are listed). Exit 1: a survivor or a deviation. About 280 seconds (measured 2026-12-20 on a host at load ~25: 172 checks, 0 failed, 0 skipped).

## Round 2 of the structural replacement (review G6V2-F, NO-GO on `cd192aa0`)

Nine index rows were added (74 in all): `F1-ambient-honoured` (probe `htmlambient`: an ambient `CMXDVV_HTML_PYTHON` shim, passed WITHOUT `HELIX_TEST_MODE`, must be ignored: intact FAIL), `R01-match-unmeasured` (a matching twin read as unmeasured), `R02-no-vmem-cap` (probe `htmlvmem`: a 1200 MiB allocation under `CMXDVV_HTML_VMEM_KB=524288`), `R03-no-helper-timeout` (probe `htmlhang`: a helper that sleeps, `CMXDVV_HTML_TIMEOUT=2`), `R04-no-basename-check` (probe `htmlbasename`: an interpreter file not named `python3`), `R05-selfcheck-ignored` (probe `htmlselfcheck`: a self-check that exits 2), `F10-selfcheck-line-ignored` (probe `htmlselfsilent`: exit 0 without the `selfcheck ok` line), `D7-import-unchecked` (probe `htmlimport`: `import tinyhtml5` fails under the candidate) and `D7-minor-rejected` (probe `htmlpy311`: `python3.11` must be accepted). The stand-in interpreters are written by `mkshim` into a seed directory that `run` copies into the run's own TMPDIR (`@T@` in the override stands for that directory, the only place the guard honours a test-mode path). Mutant copies now live at `mut/scripts/gates/<name>/cm_exported_doc_visually_validated.sh` with `mut/scripts/gates/lib/gate_env_override.sh` beside them, because the guard names the gate from its path and reads `<gatedir>/../lib/`; a copy anywhere else would ignore the override and its probe would be answered by the default interpreter (the wrong reason). Stand-in interpreters are test inputs, not evidence about the helper (§11.4.289(C)(3)).

## Edge cases

- The test also checks both ways that every index probe has a fixture builder and a documented outcome and every built fixture is named by a row (E-3).
- A probe that needs `pdftotext`, a non-root user (the unreadable-directory walk) or `setsid` is skipped with the reason printed; a skip is never a pass.
- Signal probes inject a TERM into a copy of the gate with a DEBUG trap, or from a `mkdir` stand-in; nothing outside the test's own mktemp directory is touched and no signal goes to a process group other than the probe's own session.

## Related scripts

- [`cm_exported_doc_visually_validated_mutation_test`](cm_exported_doc_visually_validated_mutation_test.md) — the matrix and axis test
- [`cm_exported_doc_visually_validated`](cm_exported_doc_visually_validated.md) — the gate
