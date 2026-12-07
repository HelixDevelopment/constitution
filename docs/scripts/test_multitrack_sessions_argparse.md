# test_multitrack_sessions_argparse.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [How to run](#how-to-run)
- [What each leg proves](#what-each-leg-proves)
- [Exit codes and evidence](#exit-codes-and-evidence)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.115 / §11.4.292(E) / §11.4.50 / §12
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/test_multitrack_sessions_argparse.sh`

## Overview

Permanent regression guard for a genuine unbounded busy-loop in
[`multitrack_sessions.sh`](multitrack_sessions.md)'s `cmd_spawn` / `cmd_resume`
argument loops.

A value-taking flag given as the LAST token (`spawn sometrack --cwd`, no value) made
`shift 2` a no-op — POSIX/bash `shift N` with N > `$#` does not shift — so `$1`
never changed and `while [ $# -gt 0 ]` spun forever. Verified: bash spins silently;
POSIX sh floods stderr with "shift count out of range" at roughly 5.7 MB/s.

## Prerequisites

- POSIX `sh`, `bash`, `git`, `timeout`, `date`, `mktemp`, `diff`, `wc`.
- The pinned pre-fix commit reachable for the RED leg.

## How to run

```text
sh test_multitrack_sessions_argparse.sh              # RED then GREEN
RED_MODE=1 sh test_multitrack_sessions_argparse.sh   # RED only
RED_MODE=0 sh test_multitrack_sessions_argparse.sh   # GREEN only
```

Default `RED_MODE=both`.

## What each leg proves

- **RED (`1`)** — drives the dangling-flag input against the **pinned pre-fix
  copy** under a bounded `timeout`, and asserts the copy IS killed by the timeout
  (exit 124). That is the loop, reproduced on the actual artifact this fix
  replaced. The test never lets a hung child run unbounded (§12).
- **GREEN (`0`)** — drives the SAME input at the current copy, for both `spawn` and
  `resume`, under both bash and POSIX sh, and asserts a clean "missing value"
  error with non-zero exit, well inside the timeout — plus a negative control
  where a well-formed value is still accepted.

## Exit codes and evidence

Exit `0` iff FAIL is 0. Three iterations must be byte-identical. Evidence under
`$EV/results.log` (override `MT_ARGPARSE_TEST_EVIDENCE_DIR`).

## Edge cases and failure modes

- **Exit 124 in the GREEN leg is a failure, not a slow pass.** If GREEN ever
  reports 124, the loop is back.
- The `shift 2`-in-a-value-branch pattern is the defect shape. Any new
  value-taking flag must guard `$#` before shifting.
- The RED leg never runs the unbounded loop without `timeout`; do not remove the
  bound to "make it faster".

## Related scripts

- [`multitrack_sessions.sh`](multitrack_sessions.md) — unit under test
  (`cmd_spawn`, `cmd_resume`).
- [`test_multitrack_sessions_pid_status.sh`](test_multitrack_sessions_pid_status.md),
  [`test_multitrack_sessions_balance_autoselect.sh`](test_multitrack_sessions_balance_autoselect.md)
  — the sibling session guards.

## Last verified

2026-12-04 — the defect mechanism, both polarities and the timeout discipline
re-read from the working tree.
