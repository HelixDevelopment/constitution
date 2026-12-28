# tests/context/shell_allow_cases.py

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
Known-answer cases for the allow-list and the router built on it: safe commands (must be `safe` and silent in the router), unknown commands (must be `unknown` and never silent in the router), including every reviewer shape of PR 152 (quote and comment desync, file-then-run, wrappers, heredocs, interpreters, gate scripts with arguments), option-like variables, brace expansion, credential-looking variables and paths, and unclosed quotes with a risky command (must be blocked).

## Prerequisites
`python3`; the router and `shell_allow.py` of the same tree (override with `ROUTER`, `ROUTER_ROOT`, `SHELL_ALLOW`).

## Usage examples
```bash
python3 -I tests/context/shell_allow_cases.py
```

## Output and exit codes
`cases N, failed F`; a `FAIL ...` line per failure. Exit 0 all hold, 1 a case failed, 2 the control failed (BLIND).

## Edge cases
Risky text in the cases is assembled from fragments. A control checks that `ls` is safe and a delete command is not.

## Internal behaviour
Runs `shell_allow.analyse` and `router.build` in process. Nothing is executed.

## Related scripts
[shell_allow](shell_allow.md), [router](router.md), [test_router](test_router.md).

## Last verified
2026-12-28: see `docs/qa/ctx_wp3_allowlist/README.md` for the captured runs. PROVISIONAL: independent review owed.
