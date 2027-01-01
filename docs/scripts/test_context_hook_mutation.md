# tests/context/test_context_hook_mutation.sh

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
Paired §1.1 mutants of the hook, the ledger library, the wrapper and the tables (57 of them). Each is a one-edit copy of the tree; the behaviour suite must fail on it. A SURVIVED or BROKEN line is a gap in the suite.

## Prerequisites
`python3` (standard library only) and `bash`.

## Usage examples
```bash
bash tests/context/test_context_hook_mutation.sh
```

## Output and exit codes
`ok baseline`, then one `KILLED` / `SURVIVED` / `BROKEN` line per mutant and `N killed, M survived`; exit 0 only when the baseline passes and every mutant is killed.

## Edge cases
One suite run at a time (about 45 s each, about 45 minutes in all). A mutant whose pattern is not found exactly once is BROKEN. One mutant considered (the final slice of the subagent-start text) is documented as equivalent and not counted.

## Internal behaviour
Mutants include: ledger keyed by session only, a card satisfying a high-risk check, a partial read counted as full, degraded mode never blocking, no reset after compaction, child full credit without proof, L0 charged to the budget, dropped Agent fields, a logged tool input, an unverified chain, an unknown class not blocking, a recovery regex leaking separators, dual mode blocking, a stale catalog not blocking, a changed rule keeping credit, an unchecked read tail, reads outside the rule directory credited, a missing session or an unreadable ledger allowing risky actions, a non-idempotent brief, an unconsumed declaration, a table row turned off, a wrapper crash allowing, a fragment without onFailure, an unreadable rule file tolerated, and an unenforced stdin cap.

## Related scripts
[test_context_hook](test_context_hook.md), [hook_cases](hook_cases.md).

## Last verified
2026-12-29: 57 killed, 0 survived on the PR 166 branch (three anchors re-pointed after the dual-mode rework). 2026-12-26: see `docs/qa/ctx_wp4/README.md` for the captured runs. PROVISIONAL: stacked on the router of PR 161; independent review owed. No live Claude Code session has run this hook.
