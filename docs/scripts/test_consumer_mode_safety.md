# tests/context/test_consumer_mode_safety.sh — data-safety and check-verdict suite for consumer_mode (WP12 round 2)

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

Test-first suite for the round-1 review findings of PR 143: failing and short writes (PATH shims for head, tail, cp, mv), a real size-limited tmpfs swept over the free space (`bwrap --size`), backup and restore failures (exit 4 with the backup path), the `check` verdicts for a comment-only hook, `disableAllHooks`, a missing or unreadable carrier-form row, an import in a code fence and an empty full text, exact BOM preservation, the opt-in attestation (project, timestamp, window), the import forms setup accepts and the quoted fix command. Every case runs on a throwaway fixture with `env -i` and a temporary HOME.

## Prerequisites

`bash`, `git`, `jq`, `awk`, `sha256sum`; the full-disk part needs `bwrap` (otherwise an honest SKIP).

## Usage examples

```bash
bash tests/context/test_consumer_mode_safety.sh [path-to-consumer_mode.sh]
CM_SKIP_ENOSPC=1 bash tests/context/test_consumer_mode_safety.sh   # skip the tmpfs sweep
```

## Exit codes

`0` all cases pass; `1` a case failed; `2` environment.

## Edge cases

Without `bwrap` or a usable tmpfs the full-disk case is an honest SKIP, never a PASS. `CM_SKIP_ENOSPC=1` skips it on purpose (the mutation runner does, because the unmutated run covers it). A mutant copy of the script may be given as the argument.

## Related scripts

`scripts/context/consumer_mode.sh`, `tests/context/test_consumer_mode.sh`, `tests/context/test_consumer_mode_mutation.sh`.

## Last verified

2026-12-25: evidence under `docs/qa/ctx_wp12/` (RED and GREEN runs, mutation run). PROVISIONAL: independent review owed; no live agent session was run.

Round 3 adds the `R3` sections: fence cases (inline span, 4-backtick block, list-item fence, other fence char, length, info string), hook command operator cases (`;`, `||`, redirections, `true`/`echo`/`false &&` not ok), a failing state-file write, and a missing evidence file.
