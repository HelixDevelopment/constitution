# shell-integration.bash — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:01:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Sharp edges](#sharp-edges)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/label-sync/render/shell-integration.bash` (232 lines).
Tests: `scripts/label-sync/render/tests/test_render.sh`.

## Overview

The Bash integration for label-sync. **Source** it from an interactive shell:

```sh
source /path/to/scripts/label-sync/render/shell-integration.bash
```

On each **prompt** it refreshes the terminal title (and the optional `PS1` prefix) from the live
label, and it registers/heartbeats the shell entity through [`shell-hook`](shell-hook.md).

Nothing here edits any rc file — the header says "instructions only". Installing is the operator's
`source` line; the file never writes to `~/.bashrc`.

## Prerequisites

- `bash` (interactive), `jq`, a running `label-busd` or a readable state dir.
- Sourced **after** any prompt framework that overwrites `PROMPT_COMMAND`.

## Usage

```sh
source .../shell-integration.bash
# then, per prompt: the title and optional PS1 prefix update by themselves
```

## Exit codes / failure contract

Sourcing returns nothing meaningful; every hook path is best-effort and exits 0. A failure to read
the label must leave the prompt **untouched**, not broken — that is the whole reason the label is
rendered into the title (recoverable) and only optionally into `PS1`.

## Sharp edges

- **The command TEXT never leaves this shell.** Only `argv0` is handed to `shell-hook.sh`. This file
  is where that promise is kept: it must not be changed to pass `"$BASH_COMMAND"`.
- **Prompt cost is the contract.** A `PROMPT_COMMAND` that forks a subshell plus `jq` on every Enter
  is noticeable; the integration batches and short-circuits (no bus ⇒ no work). Adding a synchronous
  network or `git` call here is a regression even when it "works".
- **`PROMPT_COMMAND` is shared state.** Other frameworks (virtualenv, direnv, distro prompts) append
  to it. Prepending rather than assigning, and preserving the previous value, is what keeps a
  sourced integration from silently disabling the operator's existing prompt hook.
- A `PS1` prefix is optional on purpose: rewriting `PS1` uninvited breaks themes.

## Internal behaviour

On source: capture and preserve the existing `PROMPT_COMMAND`, append the refresh function, register
the shell entity. On each prompt: read the label snapshot cheaply, write the terminal title via the
correct escape sequence, optionally rebuild a cached `PS1` prefix, heartbeat the entity.

## Related scripts

- [`shell-hook`](shell-hook.md) — the worker that owns what may be recorded.
- [`shell-integration.zsh`](shell-integration.zsh.md) — the zsh counterpart with the same contract.
- [`tmux-status`](tmux-status.md) — the same label, rendered in tmux.
- [`watch-labels`](watch-labels.md) — the multi-entity operator view.

## Last verified date

2026-12-05 — header purpose, the argv0-only rule and the prompt-cost model read at this revision.
Not executed.
