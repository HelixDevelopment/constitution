# gates / cm_no_local_user_paths_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-09 |
| Last modified | 2026-12-16T16:00:00Z |
| Status | active |

## Overview

Paired §1.1 test of `CM-NO-LOCAL-USER-PATHS`. It builds scratch git repositories with the synthetic
account name `fixtureacct`, drives the real gate over them, then breaks copies of the scanner and
the gate one way at a time and requires a case to notice each break.

## Usage

```sh
bash scripts/gates/cm_no_local_user_paths_mutation_test.sh [--cases-only]
```

## Cases and mutants

58 cases (each view planted, clean look-alikes, each exclusion kind pinned, changed and stale,
BLIND inputs, index versus worktree, `--rev`, name redaction of the output) and 38 mutants. A
mutant whose anchor text no longer matches exactly once is reported `APPLY-FAILED` and fails.

## Exit codes

0 all cases as expected and every mutant killed; 1 otherwise.

## Side effects

Writes only below one `mktemp` directory, removed on exit.

## Prerequisites

bash, git, python3 >= 3.14, `pdftotext`.

## Last verified

2026-12-16: `SUMMARY cases=58 mismatches=0 mutants=38 not_killed=0`.
