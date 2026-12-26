# scripts/context/context_declare and context_declare.py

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
Lets an agent declare the work phase, an action class or extra rule ids for the next hook event, so the router selects what the free-text prompt did not reveal. A declaration only adds to the selection; the hook consumes it once.

## Prerequisites
`python3` (standard library only) and `bash`.

## Usage examples
```bash
bash scripts/context/context_declare --class push
bash scripts/context/context_declare --add 11.4.113
```

## Output and exit codes
Exit 0 and one line stating what was written; exit 2 on an unknown phase, class or rule id (validated against the router tables) with the reason on stderr.

## Edge cases
Writes `declaration.json` (mode 0600, atomic rename) in the state directory. An unreadable pending declaration is dropped with a note in the next hook output. Never blocked by the hook (recovery command).

## Internal behaviour
`take_declaration` in `context_hook.py` reads and deletes the file, then passes it to `router.build`.

## Related scripts
[context_hook](context_hook.md), [context_brief](context_brief.md).

## Last verified
2026-12-26: see `docs/qa/ctx_wp4/README.md` for the captured runs. PROVISIONAL: stacked on the router of PR 147; independent review owed. No live Claude Code session has run this hook.
