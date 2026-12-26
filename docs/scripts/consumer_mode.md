# scripts/context/consumer_mode.sh — consumer import forms: check, pin-full, opt-in, undo (WP12)

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-25 |
| Last modified | 2026-12-26T12:00:00Z |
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

Manages how a consumer project imports the constitution. `check` is read-only and reports whether the consumer is safe when the constitution's carriers become thin; `pin-full` replaces the thin import with the pinned import of the full carrier under the heading `## INHERITED FROM <path>/CLAUDE.md`; `opt-in` returns to the thin import and is refused unless the hooks are registered and an attestation file is given; `undo` restores the backup. Both layouts (`submodules/constitution` and legacy `constitution`) are handled.

**What `check` calls unsafe (round 2).** A thin import (or setup's `> Base agent rules:` text pointer) is safe only when (a) the constitution's CLAUDE.md is non-empty while the carrier form is `full`, or (b) both SessionStart and PreToolUse in `.claude/settings.json` or `settings.local.json` run a hook command that names an EXISTING file under the marker (`HELIX_CTX_HOOK_MARKER`, default `scripts/context/hooks/`), outside a shell comment, with `disableAllHooks` not true in either file. A carrier form that cannot be read (unreadable table, no CLAUDE.md row, a value other than full/core/cards) is `unknown` = unsafe; an absent table is an old checkout = `full`. Import lines inside fenced code blocks never count; a trailing space or CR, `@./x` and an absolute `@<root>/x` are the same import (as setup accepts them); a symlinked CLAUDE.md is read through but never written. An empty or missing full text makes a pin unsafe. The printed fix command is shell-quoted; with no import line `check` does not suggest `pin-full`.

**Fences and hook commands (round 3).** Fence tracking follows CommonMark: a fence opens with three or more backticks or tildes (up to three spaces of indent, or after a list marker); the closing line must use the same character, at least as many characters as the opening run, and nothing after it but white space; a backtick fence whose info string holds a backtick (an inline span such as ```` ```x``` ````) is not a fence; inside a fence other fence lines do not close it. A hook command is cut at the shell operators `; & | ( ) < >` into simple commands, and a hook counts only when a simple command RUNS the file: the file is its first word, or follows an interpreter word (`bash`, `sh`, `zsh`, `dash`, `python`, `python3`, `node`, `env`, `exec`, `nice`, `sudo`) and its flags, or leading `VAR=value` words. A file that is only an argument (`echo <hook>`) does not count, and no hook counts after a simple command that cannot run it (`true`, `false`, `echo`, `printf`, `exit`, `:`, `test`, `[`), so `true <hook>`, `false && bash <hook>` and `exit 0; bash <hook>` are not ok (fail-safe: unknown is not ok), while `bash <hook>; exit 0`, `bash <hook>||true`, `cd . && bash <hook>` and `bash <hook> >/dev/null 2>&1` are. Limits: the command is split on white space (a path with a space is not understood), and `bash -c '...'`, `eval`, a wrapper script or command substitution are not looked into (not ok). `setup.sh`, `update.sh` and STEP 4h all bound the check with `HELIX_CTX_CHECK_TIMEOUT` (default 60 s).

**Follow-up round (B1, B2, T2, R4, R5; Roadmap-Item CON-PENDING-CTXOPT-WP12-FU).** *Hook commands.* The old recogniser refused ordinary commands that wrap the registered hook. A command now counts when (1) it is byte-for-byte a form the constitution declares in the optional table `config/ctx_hook_commands.tsv` (rows `EVENT<TAB>COMMAND<TAB>FILE`; `{REL}` in COMMAND is the checkout path; FILE is constitution-relative and must exist; an absent table declares nothing; WP10 fills it once the registered command is fixed), or (2) it is cut at `; & | ( ) < >` and one simple command RUNS a hook file and is REACHABLE. A simple command runs the hook when the file is its first word, or follows leading `VAR=value` words (a value holding a slash included) and a chain of known wrappers: `timeout [-k D] [-s S] DURATION`, `nice [-n N]`, `ionice [-c N]`, `env [-i] [-u N] [VAR=v]`, `nohup`, `exec`, `command`, `sudo` (flags only), then an interpreter (`bash sh zsh dash python python3 node`) and its flags. `bash -n` / `sh -n` (syntax check only), `-c`, `python -c` / `-m` and `node -e` / `-p` / `-c` do not run the file (T2). Reachability: after `exit` / `return` nothing is reachable; after `false` the right side of `&&` is not; after `true`, `:`, `echo`, `printf` the right side of `||` is not; `true; bash <hook>`, `[ -f <hook> ] && bash <hook>`, `cd d && bash <hook>` and `false || bash <hook>` are fine. Anything else that names a hook (`bash -c '...'`, `eval`, a wrapper script, an unknown wrapper) stays "not ok": fail-safe, and the fix is to register `bash <hook>` or the declared form. *List-item fences (B2).* A fence opened after a list marker ends where the item ends: a non-blank line indented less than the item content is ordinary content, so a fence line at column 0 opens a NEW block (an import inside it is code) and a never-closed list fence no longer swallows a later real import; a closing line must sit at the item content plus at most 3 spaces; a list-like line indented 4 or more spaces outside a list (indented code, paragraph text) is not a fence. *R4:* a heading inserted before an import that is the last line without a line end now takes the file's own line end (CRLF). *R5:* the project root reaches `awk` through the environment, so a path holding a backslash is no longer mangled and `opt-in` accepts it. Limits unchanged: no `bash -c` parsing, no tab-indented list nesting beyond column arithmetic, no path with a space in a hook command.

**Write safety (F1).** Writes go to a temporary file in the same directory; every write status is checked (including the last command and the flush); the temporary file is verified before the rename (size = head + inserted + tail, the unchanged head and tail byte-compared with the original); the hash-verified backup is under `<git-dir>/helix-consumer-mode/` (directory 0700, files 0600) and the state row is written BEFORE the rename. A failed or short write never replaces CLAUDE.md (exit 2, original untouched, temporary file removed also on INT/TERM). After the rename the result is re-hashed and the import state re-checked; a failed post-check is restored through `undo` (exit 1), and if the restore itself fails the exit is 4 and the message prints the backup path to copy back. Mode, CRLF, a missing final newline and a BOM on the import line are kept byte for byte.

**`opt-in` evidence is an attestation, not proof (F6).** `--live-evidence <file>` must hold a line at column 1 `HELIX-CTX ACTIVE ts=<epoch seconds> project=<canonical project root>`; the project must equal this root, `ts` must be within `HELIX_CTX_EVIDENCE_WINDOW_S` (default 86400 s, future skew at most 300 s) and the file's own mtime must be within the same window. Anyone who can write a file can forge such a line; the residual (proof that a live agent session ran the hooks) is closed only by the live-session proof of WP9. `opt-in` does NOT register hooks (that is the operator's step; this deviates from the plan text that implied it) and on an already thin consumer it returns the result of `check`.

**Timeouts (F10).** Callers (`update.sh`, post-update STEP 4h, `setup.sh`) run `check` under `timeout -k 5 ${HELIX_CTX_CHECK_TIMEOUT:-60}` with stdin detached; a timeout is reported as a warning "check timed out and was skipped" and never fails the caller.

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

`0` ok or done; `1` unsafe or refused, or the post-check failed and the original was restored (the message names the fix command); `2` usage error or an error with nothing changed (including a failed or short write); `3` not applicable (no constitution checkout under the root); `4` renamed in, post-check failed AND the restore failed (the message prints the backup path).

## Edge cases

Refuses `pin-full`/`opt-in`/`undo` writes through a symlinked `CLAUDE.md`, a missing or empty full text (never pins to a path that does not exist), no import line, and more than one import line. `undo` refuses when `CLAUDE.md` changed after the recorded operation or the backup hash differs, and is a no-op when the file already equals the backup. Honest boundary: the tests cover fixtures only (real ENOSPC on a size-limited tmpfs via `bwrap`, failing writers as PATH shims); no live agent session was run; whether Claude Code ignores imports in code fences was taken from its documented behaviour and not re-tested live; the inserted-bytes comparison is defense in depth that no mutation can isolate (the writer is a shell builtin); the post-check after `opt-in` is effectively unreachable defensive code.

## Related scripts

`scripts/setup.sh`, `scripts/install_constitution.sh`, `scripts/update.sh`, `scripts/post_update_hook.sh` (STEP 4h), `scripts/gates/cm_canonical_root_clarity.sh`, `docs/scripts/test_consumer_mode.md`, `docs/scripts/test_consumer_mode_safety.md`, `docs/scripts/test_consumer_hook_step.md`.

## Last verified

2026-12-25: evidence under `docs/qa/ctx_wp12/` (RED and GREEN runs, mutation run). PROVISIONAL: independent review owed; no live agent session was run.
