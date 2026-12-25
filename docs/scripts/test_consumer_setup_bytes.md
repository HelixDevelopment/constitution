# tests/context/test_consumer_setup_bytes.sh — setup and installer byte tests for the pinned import (WP12)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-25 |
| Last modified | 2026-12-25T15:00:00Z |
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

Part A runs `setup.sh` (curl-pipe form) on fixture upstreams in both layouts: a pin outside or inside setup's block is neither prepended, replaced nor removed, a second run changes nothing, a thin, a foreign-full-text and a dangling-pin control behave as before. Part B runs the real installer on a real clone: a pinned consumer is accepted (`verify.claude_import` pass, `CLAUDE.md` bytes identical) and a heading plus a foreign `*.full.md` import fails. RED runs: `red_setup_bytes.txt`, `red_installer_import.txt`.

## Prerequisites

`bash`, `git`, `sha256sum`; Part B clones the repository (about 95 s).

## Usage examples

```bash
nice -n 15 bash tests/context/test_consumer_setup_bytes.sh all   # or A | B
SETUP_UNDER_TEST=<mutant> bash tests/context/test_consumer_setup_bytes.sh A
```

## Exit codes

`0` all pass; `1` a case failed.

## Edge cases

Honors `SETUP_UNDER_TEST`, `INSTALLER_UNDER_TEST`, `CONSUMER_MODE_UNDER_TEST`. Throwaway sandboxes only.

## Related scripts

`scripts/setup.sh`, `scripts/install_constitution.sh`, `tests/install/lib.sh`, `docs/scripts/test_consumer_mode_mutation.md`.

## Last verified

2026-12-25: evidence under `docs/qa/ctx_wp12/` (RED and GREEN runs, mutation run). PROVISIONAL: independent review owed; no live agent session was run.

Round 3: a stalled check (a stub that sleeps) with `HELIX_CTX_CHECK_TIMEOUT=2` must be reported by setup as timed out and skipped, within the bound.
