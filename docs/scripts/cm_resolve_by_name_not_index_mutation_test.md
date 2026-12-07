# cm_resolve_by_name_not_index_mutation_test.sh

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
The paired §1.1 mutation test for `cm_resolve_by_name_not_index.sh` (`CM-RESOLVE-BY-NAME-NOT-INDEX`, §11.4.111). Each
case builds a scratch tree of real `.sh`/`.py` files and runs the gate over it with `--root`.

| Case | Mutation | Expectation |
| --- | --- | --- |
| `G1` | list-only + serial-resolved selection | exit 0 |
| `G2` | `adb devices \| tail -n +2 \| head -1` | exit 1, naming the file |
| `G3` | `adb devices \| sed -n '2p'` | exit 1 |
| `G4` | `adb devices \| awk 'NR==2 …'` | exit 1 |
| `G5` | a python `[1:2]` slice over an enumeration result | exit 1 |
| `G6` | an empty tree | exit 2 (BLIND) |
| `L1` | the REAL repository | exit 0 |
| `M1` | gate with the selector match removed | C0 needle trips (exit 2 BLIND) |

## Prerequisites
- `bash`, `mktemp`, `python3` (used for the surgical gate mutation).

## Usage examples
```bash
scripts/gates/cm_resolve_by_name_not_index_mutation_test.sh
scripts/gates/cm_resolve_by_name_not_index_mutation_test.sh --quiet
```

## Edge cases
- The python case deliberately uses the list form `["adb", "devices"]`, not a shell string, so it exercises the
  python branch of the detector rather than the shell pipeline branch.
- Listing devices without selecting one is a control, not a mutation.

## Internal behaviour
One line per case, then `SUMMARY PASS|FAIL pass=N fail=M`; exit 1 on any misbehaviour.

## Related scripts
- `cm_resolve_by_name_not_index.sh` — the gate under test.
- `docs/scripts/cm_resolve_by_name_not_index.md` — the gate's guide.

## Last verified
2026-12-07 — `SUMMARY PASS pass=9 fail=0`.
