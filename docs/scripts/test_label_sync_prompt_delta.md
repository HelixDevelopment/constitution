# test_label_sync_prompt_delta.sh — hermetic test of the delta-only label context (WP6)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-24 |
| Last modified | 2026-12-24T19:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Sections](#sections)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Drives the real hooks `label-sync-prompt.sh`, `label-sync-session-start.sh` and `label-sync-session-end.sh`
with synthetic hook JSON inside one `mktemp` directory (own HOME, state dir, ledger, git project) and asserts
the WP6 contract: the prompt hook writes the request-history ledger row on every prompt but emits
`additionalContext` only when the label differs from the last one emitted in the session
(`hooks/lastctx/<sid>`); SessionStart always emits; the record is private (0600 in a 0700 directory),
per session, fails towards emitting and is removed by SessionEnd.

## Prerequisites

`bash`, `jq`, `git`, `flock` (section F), and `go` unless `LS_TEST_BIN` names a directory with a built `labelctl`.

## Usage examples

```bash
bash scripts/hooks/test_label_sync_prompt_delta.sh
bash scripts/hooks/test_label_sync_prompt_delta.sh --hooks-dir /path/to/copy/of/hooks   # test a mutant copy
```

## Exit codes

`0` all assertions passed, `1` at least one failed, `2` environment problem (no `jq`, build failed).

## Sections

A unchanged label (3 prompts: 3 ledger rows, 1 message); B model change; C per-session state; D SessionStart and
compaction; E missing record; F a SessionStart that fails (state lock held) must leave the next prompt emitting;
G record hardening (modes, branch change, symlink to a file and to a directory, empty and unreadable record,
failed write); H SessionEnd removes the record. 28 assertions measured on 2026-12-24.

## Edge cases

The unreadable-record and failed-write cases are skipped when run as root. Nothing outside the temp directory is
touched; the real HOME and label-sync state are never read.

## Related scripts

`scripts/label-sync/prove_prompt_delta_mutations.sh` (the §1.1 mutation proof for this suite),
`scripts/hooks/test_label_sync_hooks.sh`, `docs/scripts/label-sync-prompt.md`.

## Last verified

2026-12-24: 28 passed, 0 failed.
