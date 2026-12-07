# shell-integration.zsh — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:03:00Z |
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

Source: `constitution/scripts/label-sync/render/shell-integration.zsh` (88 lines).
Tests: `scripts/label-sync/render/tests/test_render.sh`.

## Overview

The zsh integration — the zsh counterpart of
[`shell-integration.bash`](shell-integration.bash.md): "same behaviour, same cost model, same secret
policy: the command TEXT never leaves this shell; only argv0 is handed to `shell-hook.sh`, and only
if `whence` resolves it" (header, lines 3-6).

Source it; the file edits no rc file.

## Prerequisites

- `zsh` (interactive), `jq`, a label state dir / bus.
- Sourced in `.zshrc` **before** any framework that replaces `precmd_functions`.

## Usage

```sh
source .../shell-integration.zsh
```

## Exit codes / failure contract

Sourcing returns nothing; every hook path is best-effort and exits 0. A missing label leaves the
prompt exactly as it was.

## Sharp edges

- **`whence` gates the argv0 handoff.** If `argv0` does not resolve to a real command, nothing is
  handed over — a typo or an alias shadow is not recorded as a command entity. That check is a
  deliberate filter, not a bug: recording unresolvable names produces entity rows that can never be
  correlated with anything.
- **`precmd_functions` is an array, not a string.** Appending by assignment (`precmd_functions=…`)
  wipes other frameworks' hooks; zsh users typically have several. Append, never replace.
- The hook is a **zsh function hook**, so it does not spawn a subshell per prompt the way a
  `PROMPT_COMMAND` string does. That is the zsh-specific reason this file is 88 lines rather than a
  copy of the 232-line bash one: the cheaper mechanism replaces the batching the bash version needs.
- `shellcheck disable=all` at the top is deliberate: shellcheck does not parse zsh, so the guard
  would produce noise rather than findings. The tests are the check for this file.

## Internal behaviour

Register a `precmd` function → read the label snapshot → write the terminal title (and optional
`PROMPT` prefix) → hand `argv0` to `shell-hook.sh` only when `whence` resolves it.

## Related scripts

- [`shell-integration.bash`](shell-integration.bash.md) — the bash counterpart.
- [`shell-hook`](shell-hook.md) — the worker both call.
- [`tmux-status`](tmux-status.md), [`watch-labels`](watch-labels.md) — the renderers.

## Last verified date

2026-12-05 — header contract, the `whence` gate and the `precmd_functions` note read at this
revision. Not executed.
