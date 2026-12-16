# cm_resolve_by_name_not_index_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-06 |
| Last modified | 2026-12-16T04:24:08Z |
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
| `G7` | the pattern only in the gate's own two files (the carriers) | exit 0 |
| `G8` | the same text at another path | exit 1 |
| `G9` | the two carrier files under `constitution/scripts/gates/` (vendored) | exit 0 |
| `G10` | the same file name outside `scripts/gates/` | exit 1 |
| `G11` | the same text at `other/gates/<file>` and at `xscripts/gates/<file>` | exit 1 |
| `G12` | the carrier-path class (review round 4): the pattern at `other/gates/<f>`, `xscripts/gates/<f>`, `scripts/gates/x<f>`, `z/scripts/tools/<f>`, `constitution/xscripts/gates/<f>` and `constitution/scripts/gates/x<f>`, for both carrier file names; each shape breaks one part of the tail `*/scripts/gates/<f>` | exit 1 (kills the reviewer's CTR1 and the round's own CTM1-CTM6; CTM4 also by G11b) |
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
2026-12-16 — `SUMMARY PASS pass=27 fail=0`, exit 0, in each of two runs on `031b762b` (review round 4 of
`vehicle/gates-main`; logs in `docs/qa/gates_main_7d2677ed_2026-12-09/green/r4/head/`).

2026-12-07 — `SUMMARY PASS pass=9 fail=0`.
