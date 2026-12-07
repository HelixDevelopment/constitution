# tmux-status — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:05:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/label-sync/render/tmux-status.sh` (49 lines).
Tests: `scripts/label-sync/render/tests/test_render.sh`.

## Overview

Prints the live label for tmux `status-right` / `status-left`. Meant to be called by tmux's `#(...)`
every `status-interval` seconds — it is a **pure snapshot read** (one `jq` fork), so the cost is
negligible.

## Prerequisites

- `bash`, `jq`, a readable label state dir.
- A tmux config line such as `set -g status-right '#(…/tmux-status.sh --pane-pid #{pane_pid})'`.

## Usage

```sh
tmux-status.sh --pane-pid PID [--kind shell|command|...]
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | printed a label, or printed nothing when no entity matches the pid |

**Printing nothing is a valid success.** A tmux `#()` substitution renders stdout directly into the
status bar, so an error message or a stray warning would appear as garbage in the operator's status
line. Every diagnostic must go to stderr (or nowhere) and the exit status must stay 0.

## Edge cases

- The pane pid is matched against the registered shell/command entities; a pane whose shell was never
  registered prints nothing rather than "unknown". An "unknown" string repeated in every pane is
  noise, and it hides the real case (a missing registration).
- `--kind` narrows which entity's label is shown; with several entities in one pane the kind is what
  disambiguates them.
- Because it is polled, this script must never write to the state dir — a poll that mutates would
  turn a 5-second read into a 5-second write on the operator's machine.
- Latency matters even here: a slow poll blocks `status-interval` refreshes and makes the whole status
  bar lag behind the clock.

## Internal behaviour

Parse `--pane-pid` / `--kind` → read the snapshot from the state dir with one `jq` invocation →
select the matching entity → print its label (or nothing) → exit 0.

## Related scripts

- [`watch-labels`](watch-labels.md) — the full multi-entity view (not for a status line).
- [`shell-hook`](shell-hook.md) — registers the entities this reads.
- [`shell-integration.bash`](shell-integration.bash.md) — the terminal title, the non-tmux surface.

## Last verified date

2026-12-05 — the whole file (49 lines) header and usage read at this revision. Not executed.
