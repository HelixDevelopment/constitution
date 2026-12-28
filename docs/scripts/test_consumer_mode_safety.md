# tests/context/test_consumer_mode_safety.sh — data-safety and check-verdict suite for consumer_mode (WP12 round 2)

| Field | Value |
| --- | --- |
| Revision | 4 |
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

Test-first suite for the round-1 review findings of PR 143: failing and short writes (PATH shims for head, tail, cp, mv), a real size-limited tmpfs swept over the free space (`bwrap --size`), backup and restore failures (exit 4 with the backup path), the `check` verdicts for a comment-only hook, `disableAllHooks`, a missing or unreadable carrier-form row, an import in a code fence and an empty full text, exact BOM preservation, the opt-in attestation (project, timestamp, window), the import forms setup accepts and the quoted fix command. Every case runs on a throwaway fixture with `env -i` and a temporary HOME.

Follow-up round (CON-PENDING-CTXOPT-WP12-FU): the section `FU` adds 40 cases: ordinary wrappers around the registered hook (`timeout`, `nice`, `ionice`, `env`, `nohup`, `[ -f H ] &&`, `true;`, `FOO=/opt/x`) are accepted; `bash -n`, `sh -n`, `bash -c`, `python3 -c`, `true || bash H`, `false && ( bash H )`, `exit 0; bash H` and wrappers around `echo`/`true` are refused; the exact declared form (`config/ctx_hook_commands.tsv`) is accepted byte for byte and refused with one character changed or with the hook file missing; eight list-item fence shapes (column-0 close, never closed then dedented, 5-space list-like lines, 4+ space closing line, nested and numbered items, blank line inside); the CRLF heading (R4); a backslash in the project path (R5).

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

Round 2 of the follow-up (CON-PENDING-CTXOPT-WP12-FU): the hook cases use the closed list (`bash $REL/scripts/context/hooks/...`, project-relative paths; constitution-relative paths are refused, F2). The `FU B1` block now holds accept cases for `timeout 10`, `timeout 1.5s sh` and the quoted/unquoted `$CLAUDE_PROJECT_DIR` forms and about 25 refusals (flags, wrappers, two-line commands, `command -v`, interpreter mismatch). The exhaustive shape table is in `test_consumer_mode_shapes.sh`.
