# test_real_row_judged.sh — Companion Guide

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08T22:37:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Cases](#cases)
- [Exit codes](#exit-codes)
- [Related files](#related-files)

Source: `scripts/upstream_forks/tests/test_real_row_judged.sh`.

## Overview

The full-suite row `scripts/upstream_forks/tests/test_real_upstream_fork_register.sh` is useful only if
the full-suite runner reads its outcome the way the row means it. This test builds small fixture
repositories in the row's default layout, runs the row in each, and passes the row's exit code and output
to `judge()` loaded from `scripts/full_suite/run_full_suite.py`. It also checks that the row's closed
SKIP code set equals the set `scripts/run_full_suite.sh` lists. It uses no network and removes its
scratch directory on exit.

Each fixture `Constitution.md` carries a heading for every other section the register names (the
`OTHER_HEADS` list of the hermetic test, plus 11.4.304), because the checker resolves every section number
it reads. Revision 3: before this, the clean fixtures failed with 11 or 12 "names no heading of the anchor
file" checks once the checker gained that check (round 3); the failing run is kept as
`docs/qa/third_party_register_2026_12_07/runs_structural/r3_judged_row_red_before_fix.txt`.

## Usage

```bash
bash scripts/upstream_forks/tests/test_real_row_judged.sh
```

`ROW_UNDER_TEST`, `CHECKER_UNDER_TEST` and `JUDGE_FROM` replace the row, the checker and the runner file
(the row mutation tool `docs/qa/third_party_register_2026_12_07/tools/row_mutations.py` uses the first).

## Cases

| Fixture | Row exit | Runner verdict |
| --- | --- | --- |
| anchor present, register clean | 0 | PASS |
| anchor absent, register clean | 77 | SKIP `artifact_not_yet_built` |
| anchor present, cited file changed | 1 | FAIL |
| anchor absent, cited file changed | 1 | FAIL |
| `Constitution.md` missing | 1 | FAIL |
| heading present, clause (F) renamed | 1 | FAIL |
| a tracked file equal to the path-negative needle | 1 | FAIL |
| `Constitution.md` mentions 11.4.305 but has no heading | 77 | SKIP `artifact_not_yet_built` |
| double: heading absent, anchor BLIND without "every other check passed" | 1 | FAIL |
| double: heading absent, exit 3 with the anchor-absent verdict | 1 | FAIL |
| double: PASS-OFFLINE first and FAIL last | 1 | FAIL |
| double: a `FAIL    ` line with PASS-OFFLINE | 1 | FAIL |
| double: the `FAIL    ` line on stderr only | 1 | FAIL |
| double: exit 2 with a PASS-OFFLINE verdict | 1 | FAIL |
| double: only 3 controls ok | 1 | FAIL |
| double: `Constitution.md` missing with the anchor-absent verdict | 1 | FAIL |

A "double" case replaces the checker in the fixture with a fixed script that prints given lines and
exits with a given code (gate-logic only, §11.4.289(C)(2)); these cases pin the row's own defensive
layers, which the real checker never exercises (reviewer round 4, RN1 and RN3-RN7; RM5, RM7, RM8, RM10).

## Exit codes

0 every case passed; 1 at least one case failed; 2 setup failed.

## Related files

- Row guide: [test_real_upstream_fork_register.md](test_real_upstream_fork_register.md)
- Checker guide: [check_upstream_fork_register.md](check_upstream_fork_register.md)
