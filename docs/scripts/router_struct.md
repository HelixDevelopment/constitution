# tests/context/router_struct.py

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-27 |
| Last modified | 2026-12-27T23:00:00Z |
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
Structural cases of the round-5 router (item CON-PENDING-CTXOPT-WP3-STRUCT, which supersedes PR 147): every round-4 shape N1 to N7 (redirect targets of shells, runner prefixes, option values, heredoc bodies, writer-capable readers, unknown code on stdin, file and search tool paths) must be classed or `unresolved` with the bounded fallback, never a silent none; a benign set must stay silent; the fallback rate on `router_ordinary.txt` must stay within 10 percent. The router is advisory and its silence is not proof of safety.

## Prerequisites
`python3` (standard library only), the router and its tables.

## Usage examples
```bash
ROUTER=scripts/context/router.py ROUTER_ROOT=. python3 -I tests/context/router_struct.py
```

## Output and exit codes
One `ok`/`FAIL` line per case, the fallback rate, and `N passed, M failed`; exit 0 only when nothing failed.

## Edge cases
Risky words are built from parts and no command is executed; the router is imported in-process with a fake HOME and no shadow log.

## Internal behaviour
A case is a name, a command (or a tool, key and value triple) and an expected class or none; a silent result fails the case.

## Related scripts
[router](router.md), [router_shapes](router_shapes.md), [test_router](test_router.md).

## Last verified
Not yet verified on a final tree when this file was written; see docs/qa/ctx_wp3/README.md for the recorded runs (PROVISIONAL: independent review owed).
- Round 2 (PR 152 review): adds the S1 to S9 cases and the reviewer's O2/O6/O7/O8 cases (278 checks in total at this head).
