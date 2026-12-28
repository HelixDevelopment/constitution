# tests/context/test_consumer_mode.sh — test-first suite for consumer_mode (WP12)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-25 |
| Last modified | 2026-12-26T14:30:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

96 assertions over throwaway consumer fixtures in both layouts: the check states (pinned, pinned without heading, dangling pin, thin with and without hooks, none, ambiguous), `pin-full` byte checks (mode, CRLF, BOM, no final newline, backup hash), `opt-in` refusals, `undo`, the symlink and missing-text refusals, and `cm_canonical_root_clarity.sh` on pinned fixtures. A second argument selects a mutant copy of the script. Its first run (script absent) is the recorded RED in `docs/qa/ctx_wp12/red_consumer_mode.txt`.

## Prerequisites

`bash`, `git`, `jq`, `cmp`, `sha256sum`, `stat`.

## Usage examples

```bash
nice -n 15 bash tests/context/test_consumer_mode.sh
```

## Exit codes

`0` all pass; `1` a case failed; `2` environment.

## Edge cases

Runs under `env -i` with a temporary HOME inside one sandbox removed by a guarded trap; no real project or HOME is read or written.

## Related scripts

`scripts/context/consumer_mode.sh`, `docs/scripts/consumer_mode.md`, `docs/scripts/test_consumer_mode_mutation.md`.

## Last verified

2026-12-25: evidence under `docs/qa/ctx_wp12/` (RED and GREEN runs, mutation run). PROVISIONAL: independent review owed; no live agent session was run.

Round 2 of the follow-up: hook registrations in this suite use `bash $REL/scripts/context/hooks/<file>` (closed-list template); see `consumer_mode.md`.
