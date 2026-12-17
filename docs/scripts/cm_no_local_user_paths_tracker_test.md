# gates / cm_no_local_user_paths_tracker_test.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-16 |
| Last modified | 2026-12-17T03:30:00Z |
| Status | active |

## Overview

Shows that ordinary tracker use keeps `CM-NO-LOCAL-USER-PATHS` passing with no tracker exclusion.
It copies the tracked workable-items database into a scratch git repository, runs `add`, `update`
and `export --formats` with the tracked engine binary, and runs the gate there with an empty
exclusion list for the real account name. A control run with a word every export holds must fail,
which shows the gate reads the database, DOCX and PDF files.

## Usage

```sh
bash scripts/gates/cm_no_local_user_paths_tracker_test.sh
```

## Inputs and outputs

`WORKABLE_ITEMS_BIN` overrides the engine binary. One line per case and a `RESULT:` line; the
name is never printed.

## Exit codes

0 all cases as expected; 1 a case differed; 2 could not run.

## Side effects

Writes only below one `mktemp` directory, removed on exit.

## Dependencies

bash, git, python3, pandoc, weasyprint, pdftotext.

## Last verified

2026-12-17: `RESULT: PASS`.
