# cm_shell_exec_redirection_scoped_mutation_test.sh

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
The paired §1.1 mutation test for `cm_shell_exec_redirection_scoped.sh` (`CM-SHELL-EXEC-REDIRECTION-SCOPED`, §11.4.67(6)).
Each case builds a scratch tree of real `.sh` files and runs the gate over it with `--root`; the mutation moves the
CODE the assertion is about.

| Case | Mutation | Expectation |
| --- | --- | --- |
| `G1` | brace-scoped + exec-with-command + stdout-only | exit 0 |
| `G2` | bare `exec 9>>file 2>/dev/null` | exit 1, naming the file |
| `G3` | bare `exec 2>/dev/null` | exit 1 |
| `G4` | the brace-scoped form of the same open | exit 0 |
| `G5` | `exec <command> 2>/dev/null` | exit 0 |
| `G6` | an empty tree | exit 2 (BLIND) |
| `G7` | the form only in the gate's own two files (the carriers) | exit 0 |
| `G8` | the same text at another path | exit 1 |
| `G9` | the two carrier files under `constitution/scripts/gates/` (vendored) | exit 0 |
| `G10` | the same file name outside `scripts/gates/` | exit 1 |
| `G11` | the same text at `other/gates/<file>` and at `xscripts/gates/<file>` | exit 1 |
| `G12` | the carrier-path class (review round 4): the bare form at `other/gates/<f>`, `xscripts/gates/<f>`, `scripts/gates/x<f>`, `z/scripts/tools/<f>`, `constitution/xscripts/gates/<f>` and `constitution/scripts/gates/x<f>`, for both carrier file names; each shape breaks one part of the tail `*/scripts/gates/<f>` | exit 1 (kills the reviewer's CTR1 and the round's own CTM1-CTM6; CTM4 also by G11b) |
| `L1` | the REAL repository | exit 0 |
| `M1` | gate with the stderr check deleted | C0 needle trips (exit 2 BLIND) |

## Prerequisites
- `bash`, `mktemp`, `sed`.

## Usage examples
```bash
scripts/gates/cm_shell_exec_redirection_scoped_mutation_test.sh
scripts/gates/cm_shell_exec_redirection_scoped_mutation_test.sh --quiet
```

## Edge cases
- Fixtures are multi-line on purpose: a single-line `{ exec …; } 2>/dev/null;` form is lawful only when the stderr
  redirection sits OUTSIDE the braces, so the harness plants the genuinely bare shape on its own line.
- The gate mutant is expected to trip the control needle; a plain `FAIL` there would mean the needle is absent.

## Internal behaviour
One line per case, then `SUMMARY PASS|FAIL pass=N fail=M`; exit 1 on any misbehaviour. The real repository is only read.

## Related scripts
- `cm_shell_exec_redirection_scoped.sh` — the gate under test.
- `docs/scripts/cm_shell_exec_redirection_scoped.md` — the gate's guide.

## Last verified
2026-12-16 — `SUMMARY PASS pass=27 fail=0`, exit 0, in each of two runs on `031b762b` (review round 4 of
`vehicle/gates-main`; logs in `docs/qa/gates_main_7d2677ed_2026-12-09/green/r4/head/`).

2026-12-07 — `SUMMARY PASS pass=9 fail=0`.
