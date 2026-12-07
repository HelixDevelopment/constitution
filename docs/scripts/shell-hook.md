# shell-hook — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T08:59:00Z |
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

Source: `constitution/scripts/label-sync/render/shell-hook.sh` (174 lines).
Tests: `scripts/label-sync/render/tests/test_render.sh`.

## Overview

The fire-and-forget worker behind the shell integrations (bash / zsh / fish). It registers,
heartbeats and unregisters the interactive **shell** as a `shell` entity and each **command** as a
`command` entity — and it is **the ONE place that decides what may be recorded about a command**.

That last sentence is the security contract. The shell integrations hand this script **argv0 only**;
the command *text* never leaves the shell. `shell-hook.sh` enforces the same rule on its own side, so
a future integration that passes more cannot silently start storing what the operator typed.

## Prerequisites

- `bash`, `jq`, the label-sync state dir / bus.
- Called by [`shell-integration.bash`](shell-integration.bash.md),
  [`shell-integration.zsh`](shell-integration.zsh.md) or the fish equivalent — never by hand except
  when testing.

## Usage

```sh
shell-hook.sh shell-start    --id ID --pid PID --cwd DIR [--parent P]
shell-hook.sh shell-beat     --id ID
shell-hook.sh shell-stop     --id ID
shell-hook.sh command-start  --id ID …      # argv0 only
shell-hook.sh command-end    --id ID --status N
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | best effort — always 0 in the shell-integration path |

This is **fire-and-forget**: it runs inside `PROMPT_COMMAND`/`precmd` on every prompt, so a slow or
failing hook would make the operator's shell feel broken. Every failure is swallowed, and the state
is designed so a missed beat is a stale row rather than a corrupt one.

## Sharp edges

- **The command text never leaves the shell.** Recording the full command line in a bus that renders
  to a statusline (and may be exported) is how a credential ends up on screen — a `curl` with a token
  in `argv` would be published verbatim. Only `argv0` is accepted.
- **A missed heartbeat is not an error.** A shell that closes without a `shell-stop` leaves a row
  that goes stale; staleness is rendered as `[stale]` by
  [`watch-labels`](watch-labels.md), never silently deleted, so the operator can see that something
  ended abnormally.
- **Cost per prompt is the contract.** A hook that forks `jq` three times on every prompt is a hook
  the operator disables. The batched write path exists for this reason; adding a per-prompt call is a
  design regression even if "correct".

## Internal behaviour

Subcommand dispatch → read the label-sync state dir → write or refresh the entity (batched/atomic) →
return. No network in the prompt path.

## Related scripts

- [`shell-integration.bash`](shell-integration.bash.md) / [`shell-integration.zsh`](shell-integration.zsh.md)
  — the callers.
- [`watch-labels`](watch-labels.md) — renders staleness.
- [`tmux-status`](tmux-status.md) — the tmux consumer of the same entities.
- `docs/label-sync/` — the state contract.

## Last verified date

2026-12-05 — header purpose, the argv0-only rule and the usage forms read at this revision. Not
executed.
