# cm_readme_doc_link_rows_complete_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
The paired §1.1 mutation test for `cm_readme_doc_link_rows_complete.sh` (`CM-README-DOC-LINK-ROWS-COMPLETE`, §11.4.57).
Each case builds a scratch project root with its own `README.md` and `docs/` tree; `G3` plants a NEW status document,
so the TREE changes rather than a record of it.

| Case | Mutation | Expectation |
| --- | --- | --- |
| `G1` | rows for all five base documents | exit 0 |
| `G2` | the `CONTINUATION` row deleted | exit 1, naming the label |
| `G3` | `docs/dom2/Status.md` planted, no row added | exit 1, naming `dom2/Status` |
| `G4` | the section markers stripped | exit 1 |
| `G5` | no README at all | exit 3 (SKIP) |
| `G6` | a complete set plus an unrelated row | exit 0 |
| `L1` | the REAL repository | exit 0 |
| `M1` | gate with the row-match test neutered | C0 needle trips (exit 2 BLIND) |

## Prerequisites
- `bash`, `mktemp`, `find`, `python3` (used for the one surgical gate mutation).

## Usage examples
```bash
scripts/gates/cm_readme_doc_link_rows_complete_mutation_test.sh
scripts/gates/cm_readme_doc_link_rows_complete_mutation_test.sh --quiet
```

## Edge cases
- A spare unrelated row must never fire (`G6`), because a project may list documents this gate does not require.
- The mutation is applied by an exact string substitution; if the gate's wording changes the substitution is a no-op
  and the `M1` case reports it instead of silently passing.

## Internal behaviour
One line per case, then `SUMMARY PASS|FAIL pass=N fail=M`; exit 1 on any misbehaviour.

## Related scripts
- `cm_readme_doc_link_rows_complete.sh` — the gate under test.
- `docs/scripts/cm_readme_doc_link_rows_complete.md` — the gate's guide.

## Last verified
2026-12-07 — `SUMMARY PASS pass=10 fail=0`.
