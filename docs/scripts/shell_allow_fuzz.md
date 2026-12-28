# tests/context/shell_allow_fuzz.py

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
Second oracle. Random commands from allow-listed verbs, off-list verbs, nasty arguments, redirects and separators; every text the analyser calls `safe` is run by REAL bash with an empty PATH in a fresh directory, every allow-listed verb replaced by a logging function and `command_not_found_handle` logging any other word. Zero tolerance: no unlisted word runs, nothing is written to disk, and the logged argument vector equals the analyser's vector for words without an expansion character.

## Prerequisites
`python3`, `/bin/bash`.

## Usage examples
```bash
FUZZ_N=6000 FUZZ_SEED=3 python3 -I tests/context/shell_allow_fuzz.py
```

## Output and exit codes
`generated G, safe S, executed E, violations V` and up to 8 shortest violations. Exit 0 only when V is 0 and S is large enough; 2 when the control (an off-list verb IS logged) fails.

## Edge cases
The allow-listed programs are stubbed, so the flag tables are not exercised here (see `shell_allow_realprog.py`). `[`, `printf`, `test`, `cd`, `true`, `false` and `:` are shell builtins and are run for real (a builtin can evaluate a subscript, which a stub would hide). Background commands share the log file; each write is a single printf.

## Internal behaviour
Work in a mktemp directory removed at the end, fake HOME.

## Related scripts
[shell_allow](shell_allow.md), [shell_allow_cases](shell_allow_cases.md), [router_fuzz](router_fuzz.md).

## Last verified
2026-12-28: see `docs/qa/ctx_wp3_allowlist/README.md` for the captured runs. PROVISIONAL: independent review owed.
