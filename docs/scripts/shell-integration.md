# shell-integration — bash and zsh prompt integration for label-sync

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:32:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Two files, one behaviour: `shell-integration.bash` and `shell-integration.zsh` wire label-sync into an
interactive shell so the terminal title (and an optional `PS1` segment) always shows the live
`(track/branch - alias - model - effort)` label, and so the shell registers itself and its commands in
the label bus.

Both are **sourced**, and neither edits any rc file — the operator adds the `source` line. Both operate
only on their own shell: the command **text** never leaves the shell. Only `argv0` is handed to
`shell-hook.sh`, and only when the shell can resolve it as a command.

## Prerequisites

`bash` (the `.bash` file) or `zsh` ≥ 5.0 (the `.zsh` file), `jq` via `title.sh`, and `labelctl.sh` in
`$LABEL_SYNC_DIR`. Both files honour `LABEL_SYNC_DIR`, `LABEL_SYNC_LABELCTL`, `LABEL_SYNC_TITLE_SINK`,
`LABEL_SYNC_CMD_MIN_INTERVAL` and `LABEL_SYNC_HEARTBEAT`.

## Usage examples

```bash
source /path/to/scripts/label-sync/render/shell-integration.bash   # in ~/.bashrc
source /path/to/scripts/label-sync/render/shell-integration.zsh    # in ~/.zshrc
```

## Edge cases

**The prompt must never feel slower, and the cost model is stated.** Every prompt performs one builtin
`read` of the tiny `seq` file plus a string compare — no fork — and nothing else while `seq` is unchanged.
Only when `seq` changes does a single `jq` fork (~10 ms) run, and the title is rewritten only if the
label text actually changed. Every prompt also compares `$PWD` and reads the repository's `HEAD` file
(found once per directory change by a pure-bash walk up to the nearest `.git`), so a `cd` or a
`git checkout` triggers one background `shell-refresh`. Nothing forks while neither changed.

**Registration never blocks the prompt.** Registration, heartbeat and unregister run in a detached
background process (`( … & )`, `setsid` when present), so the prompt waits for nothing.

**A change is visible at the NEXT prompt.** An alias switch during a long-running command shows up when
that command ends — that is the documented behaviour, not a lag to be fixed.

**The zsh file is `UNCONFIRMED`.** It was written against the zsh hook API but never executed, because
zsh is not installed on the host that built it. Validate with `zsh -n` and a manual prompt cycle before
relying on it. The file says so in its own header; nothing in the bash file should be read as evidence
for the zsh one.

**Command registration is rate-capped.** `LABEL_SYNC_CMD_MIN_INTERVAL` (default 1 s) prevents a command
loop from flooding the bus.

**The hooks never fail the prompt.** Sourcing returns 0 and a failing hook is swallowed — a broken label
bus must not make a shell unusable.

## Internal behaviour

Bash uses `PROMPT_COMMAND` plus a `DEBUG` trap for command registration; zsh uses `add-zsh-hook precmd`
(for the `seq` compare and title refresh), `preexec` (command registration) and `zshexit` (unregister).
Both keep one id per shell and reap the previous command entity when the next is registered, and both
export exactly one variable — `LABEL_SYNC_SHELL_ID` — and nothing secret.

## Related scripts

`shell-hook.sh` (receives `argv0`) · `title.sh` (`--entity <this shell>`) · `labelctl.sh` (the label
bus) · `scripts/label-sync/*` and `docs/label-sync/RENDERERS.md`.

## Last verified

2026-11-04 (bash); zsh UNCONFIRMED, never executed.
