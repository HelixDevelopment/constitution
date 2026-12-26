# scripts/context/delivery_log.py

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
Per-session delivery ledger of the context hook. Append-only JSON lines, hash chained, holding anchor ids, counts and hashes only (never prompt, command or path text). Rows are keyed by agent key: `main` for the conversation, `a-` plus a hash of the agent id for a child. `replay` rebuilds the state of one key since its last compaction row; `level` returns `listed`, `card` or `full`, where `full` needs every line of the rule file, the same rule text as now and, in a child, a proven compaction state. The CLI `report` lists the anchors a session still lacks.

## Prerequisites
`python3` (standard library only) and `bash`.

## Usage examples
```bash
python3 -I scripts/context/delivery_log.py report --session s1 --state-dir "$HELIX_CONTEXT_STATE_DIR"
```

## Output and exit codes
`report` prints tab-separated lines `agent  anchor  needed-level  held-level`; exit 0, or 2 when the ledger is unreadable or the session id invalid (message on stderr).

## Edge cases
A missing ledger file is a new session (empty). A broken chain, a bad row, a file over 16 MiB or an unreadable file raises `LedgerError`, which the hook turns into a block of high-risk actions. Files are mode 0600 in a 0700 state directory (`HELIX_CONTEXT_STATE_DIR`, default under the user's state home). Appends take an exclusive `flock`; there is no fsync (a lost row only lowers a credit).

## Internal behaviour
`seq` and the chain hash are assigned under the lock at append time. A `compact` row resets the cards, coverage and character count of its key. Coverage ranges are merged per rule and voided when the rule file hash or line total changes.

## Related scripts
[context_hook](context_hook.md), [hook_cases](hook_cases.md).

## Last verified
2026-12-26: see `docs/qa/ctx_wp4/README.md` for the captured runs. PROVISIONAL: stacked on the router of PR 147; independent review owed. No live Claude Code session has run this hook.
