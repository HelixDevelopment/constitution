# scripts/context/consumer_mode.sh — consumer import forms: check, pin-full, opt-in, undo (WP12)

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

Manages how a consumer project imports the constitution. `check` is read-only and reports whether the consumer is safe when the constitution's carriers become thin; `pin-full` replaces the thin import with the pinned import of the full carrier under the heading `## INHERITED FROM <path>/CLAUDE.md`; `opt-in` returns to the thin import and is refused unless the context hooks are registered (the marker `HELIX_CTX_HOOK_MARKER`, default `scripts/context/hooks/`, in both SessionStart and PreToolUse of `.claude/settings*.json`) and `--live-evidence <file>` holds a line starting `HELIX-CTX ACTIVE`; `undo` restores the backup. Both layouts (`submodules/constitution` and legacy `constitution`) are handled. Writes go through a temporary file and a rename, keep mode, CRLF, BOM and a missing final newline, take a hash-verified backup under `<git-dir>/helix-consumer-mode/` (directory 0700, files 0600), and are checked afterwards (restored on failure).

## Prerequisites

`bash`, `git`, `jq`, `sha256sum`, `stat`, `awk`.

## Usage examples

```bash
bash scripts/context/consumer_mode.sh check --root <project>
bash scripts/context/consumer_mode.sh pin-full --root <project>
bash scripts/context/consumer_mode.sh opt-in --root <project> --live-evidence <file>
bash scripts/context/consumer_mode.sh undo --root <project>
```

## Exit codes

`0` ok or done; `1` unsafe or refused (the message names the fix command); `2` usage error or an error with nothing changed; `3` not applicable (no constitution checkout under the root).

## Edge cases

Refuses a symlinked `CLAUDE.md`, a missing full text (never pins to a path that does not exist), no import line, and more than one import line. `undo` refuses when `CLAUDE.md` changed after the recorded operation. The live hook check is provisional until the WP10 hooks exist. `opt-in` was tested on fixtures only.

## Related scripts

`scripts/setup.sh`, `scripts/install_constitution.sh`, `scripts/update.sh`, `scripts/post_update_hook.sh` (STEP 4h), `scripts/gates/cm_canonical_root_clarity.sh`, `docs/scripts/test_consumer_mode.md`.

## Last verified

2026-12-25: evidence under `docs/qa/ctx_wp12/` (RED and GREEN runs, mutation run). PROVISIONAL: independent review owed; no live agent session was run.
