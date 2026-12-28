# tests/context/router_fuzz.py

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
Fuzz of the router against real bash. Commands are generated from heredoc, quote, comment, substitution and wrapper templates around a risky verb; real bash executes each text with the risky verb replaced by a harmless marker function (empty PATH, other verbs stubbed). An executed case whose marker ran but that the router calls silent (no class, not blocked, no fallback) is a miss. A control check proves the fuzz can find a miss. It exits 0 only with zero misses and enough executed cases.

## Prerequisites
`python3` (standard library only) and `bash`, the router and its tables.

## Usage examples
```bash
FUZZ_N=4000 FUZZ_SEED=5 ROUTER=scripts/context/router.py ROUTER_ROOT=. python3 -I tests/context/router_fuzz.py
```

## Output and exit codes
A summary line `executed X of N, silent S`; exit 0 only when S is 0 and X is at least max(50, N/3).

## Edge cases
Cases bash cannot run (syntax errors, unterminated heredocs) are not counted as executed. Only the generated verbs and shapes are covered; it is not a proof for other commands.

## Internal behaviour
Seeded random generation (`FUZZ_SEED`, `FUZZ_N`); everything runs in a mktemp directory with a fake HOME and no network.

## Related scripts
[router](router.md), [router_shapes](router_shapes.md), [test_router](test_router.md).

## Last verified
Not yet verified on a final tree when this file was written; see docs/qa/ctx_wp3/README.md for the recorded runs (PROVISIONAL: independent review owed).
- Round 2 (PR 152 review): the generator now also builds glued redirects (`ls;>o CMD`), leading redirects, concatenated heredoc delimiters, `source /dev/stdin` heredocs and env-prefixed commands around the marked command.
