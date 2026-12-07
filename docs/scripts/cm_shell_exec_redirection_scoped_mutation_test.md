# cm_shell_exec_redirection_scoped_mutation_test.sh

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
2026-12-07 — `SUMMARY PASS pass=9 fail=0`.
