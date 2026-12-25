# tests/context/test_consumer_update_wiring.sh — update.sh consumer-check wiring test (WP12)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-25 |
| Last modified | 2026-12-25T00:00:00Z |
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

Runs the real `scripts/update.sh --no-fetch --no-hook` on throwaway git fixtures: an unsafe consumer gets a warning carrying the fix command and exit 0; a pinned consumer and a thin consumer on full carriers get no warning; `CLAUDE.md` is never changed; `--dry-run` skips the check.

## Prerequisites

`bash`, `git`, `sha256sum`.

## Usage examples

```bash
nice -n 15 bash tests/context/test_consumer_update_wiring.sh [path-to-update.sh]
```

## Exit codes

`0` all pass; `1` a case failed; `2` environment.

## Edge cases

The `post_update_hook.sh` STEP 4h is syntax-checked only; it was not run end to end.

## Related scripts

`scripts/update.sh`, `scripts/context/consumer_mode.sh`, `docs/scripts/test_consumer_mode_mutation.md`.

## Last verified

2026-12-25: evidence under `docs/qa/ctx_wp12/` (RED and GREEN runs, mutation run). PROVISIONAL: independent review owed; no live agent session was run.
