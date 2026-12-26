# scripts/context/context_brief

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
Prints the rule-card block for a task description, for pasting into a subagent brief. A thin wrapper of `context_hook.py --brief --task`.

## Prerequisites
`python3` (standard library only) and `bash`.

## Usage examples
```bash
bash scripts/context/context_brief --task 'merge the release branch'
```

## Output and exit codes
The block (first line `HELIX-CTX BRIEF`) or `no rule cards selected for this task`; exit 0; exit 2 when `--task` is missing or the tables cannot be read.

## Edge cases
Output is within the per-event budget. It credits no ledger: a brief cannot prove which child reads it.

## Internal behaviour
Calls the same `brief_block` that the Agent-tool PreToolUse uses.

## Related scripts
[context_hook](context_hook.md), [context_declare](context_declare.md).

## Last verified
2026-12-26: see `docs/qa/ctx_wp4/README.md` for the captured runs. PROVISIONAL: stacked on the router of PR 147; independent review owed. No live Claude Code session has run this hook.
