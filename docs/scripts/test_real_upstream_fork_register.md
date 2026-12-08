# test_real_upstream_fork_register.sh — Companion Guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08T06:52:58Z |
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
fixtures; this test proves that the real files pass every check that can run here. It reads only and
uses no network.

## Usage

```bash
bash scripts/upstream_forks/tests/test_real_upstream_fork_register.sh
```

## Accepted outcomes

- Exit 3 (PASS-OFFLINE) with no failed check: the §11.4.305 anchor is in `Constitution.md`.
- Exit 2 whose verdict says `anchor unavailable` and `every other check passed`, with no failed check:
  §11.4.305 is not on `main` yet and the register lands after it.

Any other outcome fails, and so does a run in which fewer than four controls passed.

## Exit codes

0 accepted outcome; 1 any other outcome; 2 setup failed.

## Related files

- Checker guide: [check_upstream_fork_register.md](check_upstream_fork_register.md)
- Hermetic test: [test_check_upstream_fork_register.md](test_check_upstream_fork_register.md)
