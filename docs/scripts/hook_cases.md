# tests/context/hook_cases.py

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
In-process behaviour cases of the delivery hook (45): seam replay, card once per agent key and again after compaction, golden block-then-clear for each of the 7 action classes, child proofs and compaction, load_rule credit, changed-rule voiding, unreadable catalog and ledger, missing class row, stale catalog, malformed inputs, recovery commands, dual, monolith and unknown modes, the 9,000 cap, budgets, hashes-only ledger, byte-identical output, ReDoS and time bounds, declaration, the CLIs, the wrapper and a python outage, and the settings fragment.

## Prerequisites
`python3` (standard library only) and `bash`.

## Usage examples
```bash
HOOK_ROOT=. python3 -I tests/context/hook_cases.py [case-name-substring]
```

## Output and exit codes
One `ok` or `FAIL` line per case and a final `N passed, M failed`; exit 0 only when none failed.

## Edge cases
`HOOK_ROOT` selects the tree under test (the mutation test points it at mutated copies). Uses a mktemp directory and a fake HOME; removed at the end. Payloads are synthetic, built from the documented hook shapes.

## Internal behaviour
Run by `test_context_hook.sh`, by the gate three times, and by every mutant of `test_context_hook_mutation.sh`.

## Related scripts
[test_context_hook](test_context_hook.md), [test_context_hook_mutation](test_context_hook_mutation.md), [context_hook](context_hook.md).

## Last verified
2026-12-26: see `docs/qa/ctx_wp4/README.md` for the captured runs. PROVISIONAL: stacked on the router of PR 147; independent review owed. No live Claude Code session has run this hook.
