# tests/context/test_consumer_hook_step.sh — post_update_hook STEP 4h on a fixture (WP12)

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

Cuts the REAL `check_consumer_mode` function out of `scripts/post_update_hook.sh` and runs it with the hook's own helper names against a fixture consumer: an unsafe consumer yields a warning that carries the fix command and the function still returns 0, the step is read-only, a pinned or thin-with-hooks consumer is ok, a constitution that is its own root and a missing script are skipped, a stalled check is cut by the timeout, stdin is detached, a crashing check never fails the hook, and the step is wired into both paths of the hook's main.

## Prerequisites

`bash`, `git`, `jq`, `awk`, `sha256sum`; the full-disk part needs `bwrap` (otherwise an honest SKIP).

## Usage examples

```bash
bash tests/context/test_consumer_hook_step.sh [path-to-post_update_hook.sh]
```

## Exit codes

`0` all cases pass; `1` a case failed; `2` environment.

## Edge cases

Honest boundary: the whole hook runs about twenty other steps and is NOT run here; only the real function text is. A mutant copy of the hook may be given as the argument.

## Related scripts

`scripts/post_update_hook.sh`, `scripts/context/consumer_mode.sh`, `tests/context/test_consumer_mode_mutation.sh`.

## Last verified

2026-12-25: evidence under `docs/qa/ctx_wp12/` (RED and GREEN runs, mutation run). PROVISIONAL: independent review owed; no live agent session was run.

Round 3: S7 also asserts the timeout is shown as a `WARN` line and recorded as a warning entry.
