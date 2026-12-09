# test_real_upstream_fork_register.sh — Companion Guide

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08T16:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Accepted outcomes](#accepted-outcomes)
- [Exit codes](#exit-codes)
- [Related files](#related-files)

Source: `scripts/upstream_forks/tests/test_real_upstream_fork_register.sh`.

## Overview

Runs `scripts/upstream_forks/check_upstream_fork_register.py --offline` on this repository's real
register, citation manifest, item database and TSV. The hermetic test proves the checker's logic on
fixtures; this full-suite row proves that the real files pass every check that can run here. It reads
only and uses no network. The checker's lines are printed with the prefix `checker| `, so the full-suite
runner judges the row's own last line, never a word of the checker's output.

## Usage

```bash
bash scripts/upstream_forks/tests/test_real_upstream_fork_register.sh
```

## Accepted outcomes

The state is read from `Constitution.md` (does it hold the heading `### §11.4.305 —`?), not from the
checker's words.

- Heading present: the checker must exit 3 (PASS-OFFLINE) with no failed check and at least four controls
  ok. The row prints `SUMMARY: 1 passed, 0 failed` and exits 0; the runner judges it PASS.
- Heading absent: the checker must exit 2 with no failed check, at least four controls ok and the verdict
  `anchor unavailable: section 11.4.305 is not in ... every other check passed`. The row checks its code
  against the closed §11.4.69 set, prints `SKIP reason=artifact_not_yet_built` as its last line and exits
  77; the runner judges it SKIP with that reason. The row's own `ok` line says that upstream
  reachability was not checked (the row always runs `--offline`).

Anything else prints `SUMMARY: 0 passed, 1 failed` and exits 1: a failed check, a failed control, any
other BLIND, a PASS-OFFLINE while the heading is absent, or a missing `Constitution.md`.

## Exit codes

0 heading present and accepted; 77 SKIP (heading absent, every other check passed); 1 any other
outcome; 2 setup failed.

## Related files

- Checker guide: [check_upstream_fork_register.md](check_upstream_fork_register.md)
- Hermetic test: [test_check_upstream_fork_register.md](test_check_upstream_fork_register.md)
- This row judged by the runner's `judge()`: [test_real_row_judged.md](test_real_row_judged.md)
