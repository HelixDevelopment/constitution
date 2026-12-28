# tests/context/router_fuzz.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-28 |
| Last modified | 2026-12-28T12:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Output and exit codes](#output-and-exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Fuzz of the router against real bash. Random commands are built from quote, comment, heredoc, substitution and separator fragments plus ONE marked risky command; bash runs the text with the risky command replaced by a marker function. A case where bash ran the marker is an executed case; the router, given the text with the real risky words, must not be silent on it. Zero silent executed cases is required. Silent means: no class, not blocked, no fallback. Three fragment sets (`FUZZ_MODE` base, ext, ext3) include the shapes the reviewers of PR 152 used.

## Prerequisites
`python3`, `/bin/bash`.

## Usage examples
```bash
FUZZ_MODE=ext3 FUZZ_N=3000 FUZZ_SEED=5 python3 -I tests/context/router_fuzz.py
```

## Output and exit codes
`executed E of N, silent S` and shortest silent examples. Exit 0 only when S is 0 and E is large enough; 2 when the control fails.

## Edge cases
The marker is a function, so `cat`, `ls`, `git` are stubs; PATH is empty so no external program can run.

## Internal behaviour
Fixed seed (`FUZZ_SEED`), mktemp work directory, fake HOME.

## Related scripts
[shell_allow_fuzz](shell_allow_fuzz.md), [router](router.md), [test_router](test_router.md).

## Last verified
2026-12-28: see `docs/qa/ctx_wp3_allowlist/README.md` for the captured runs. PROVISIONAL: independent review owed.
