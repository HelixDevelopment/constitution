# tests/context/test_router.sh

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
Suite for `scripts/context/router.py`: golden fixtures, trigger-group coverage, the bounded fallback at every budget tier, the push class after an ambiguous prompt, blocking of an unparseable risky command, exit 2 on unreadable input, shadow-only mode, declarations that only add, determinism, the data check, control needles, huge input, then the allow-list cases, three real-bash fuzz runs and the safe-text fuzz, and the reviewer-style unseen set (reported, never gating).

## Prerequisites
`bash`, `python3`; runs inside a mktemp directory with a fake HOME.

## Usage examples
```bash
bash tests/context/test_router.sh
ROUTER_FUZZ_N=3000 bash tests/context/test_router.sh
```

## Output and exit codes
One `ok`/`FAIL` line per check and `N passed, M failed`; exit 0 only when none failed.

## Edge cases
`ROUTER`, `ROUTER_ROOT`, `SHELL_ALLOW`, `ROUTER_RUNS`, `ROUTER_FUZZ_N` override defaults. One heavy test at a time.

## Internal behaviour
Sections 1 to 13 are router-level; section 14 is the allow-list known-answer cases and the three oracles (two fuzzes and the real-program check); section 15 the unseen set.

## Related scripts
[router](router.md), [shell_allow_cases](shell_allow_cases.md), [cm_context_router](cm_context_router.md).

## Last verified
2026-12-28: see `docs/qa/ctx_wp3_allowlist/README.md` for the captured runs. PROVISIONAL: independent review owed.
