# checker_test_entry.py — Companion Guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08T22:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Switches](#switches)
- [Exit codes](#exit-codes)
- [Limits](#limits)
- [Related files](#related-files)

Source: `scripts/upstream_forks/tests/fixtures/checker_test_entry.py`.

## Overview

A test-only entry point for `scripts/upstream_forks/check_upstream_fork_register.py`. It loads the
checker, applies at most two test switches, and then runs the checker's own `cli()` unchanged. It exists
so that the hermetic suite can prove the output sink with positive controls (a needle the sink hides
must appear when the sink is bypassed) and can drive the uncaught-exception route, without editing the
checker. It is never used outside the test suite, and the switches are inert unless their variables are
set to exactly `1`. The checker loaded is `CHECKER_UNDER_TEST`, or the sibling checker when that
variable is unset, so the paired mutation run can point it at a mutant copy.

## Usage

```bash
TP_TEST_NO_REDACT=1 python3 -I scripts/upstream_forks/tests/fixtures/checker_test_entry.py --offline --db /some/abs/zz.db
```

## Switches

- `TP_TEST_NO_REDACT=1`: replaces `render_register.redact` by the identity, so absolute paths are printed
  as given (positive control for the sink).
- `TP_TEST_FORCE_EXC=1`: makes `render_register.collect` raise `RuntimeError` holding the path in
  `TP_TEST_NEEDLE_PATH` (default `/nonexistent`), to prove the exception route: a traceback through the
  sink, verdict BLIND, exit 2.

## Exit codes

Whatever the checker exits (0, 1, 2, 3 or 64).

## Limits

- It replaces module attributes after import; a checker that stopped calling `rr.redact` or `rr.collect`
  would make a switch silently inert. The suite's positive controls (T12g, T12h) fail in that case.

## Related files

- Suite: `scripts/upstream_forks/tests/test_check_upstream_fork_register.py` ([guide](test_check_upstream_fork_register.md))
- Checker: [check_upstream_fork_register.md](check_upstream_fork_register.md)
