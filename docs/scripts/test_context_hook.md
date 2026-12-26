# tests/context/test_context_hook.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-26 |
| Last modified | 2026-12-26T12:00:00Z |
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
Shell entry of the delivery-hook behaviour suite: fake HOME, `nice`, then `hook_cases.py`.

## Prerequisites
`python3` (standard library only) and `bash`.

## Usage examples
```bash
bash tests/context/test_context_hook.sh [case-name-substring]
```

## Output and exit codes
The suite's lines; exit 0 only when the last line ends `0 failed`.

## Edge cases
`HOOK_ROOT` overrides the tree. Takes about 6 s.

## Internal behaviour
Wraps [hook_cases](hook_cases.md).

## Related scripts
[hook_cases](hook_cases.md), [test_context_hook_mutation](test_context_hook_mutation.md).

## Last verified
2026-12-26: see `docs/qa/ctx_wp4/README.md` for the captured runs. PROVISIONAL: stacked on the router of PR 147; independent review owed. No live Claude Code session has run this hook.
