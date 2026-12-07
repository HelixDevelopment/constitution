# hooks/label-sync-stop.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`label-sync-stop.sh` is the Claude Code **`Stop` hook** — it runs at the end of an assistant turn and does
two things:

1. **Marks the session idle.** The next prompt revives it to running, so "idle" is a fact about the
   moment, not a lifecycle terminal state.
2. **Reaps PENDING subagent registrations** that were never adopted by a `SubagentStart` — dispatches that
   were refused, denied, or never actually started.

The second job is the one that matters. A dispatch registers a pending subagent; if the dispatch is
refused or never runs, nothing ever promotes that registration. Left alone, it becomes a **phantom
"running" subagent** that survives every turn — and a supervisor reading the registry would believe work
is in flight that never began. Reaping at end-of-turn bounds the phantom's lifetime to a single turn
instead of letting it persist until someone notices.

Bounding at the turn boundary is the right granularity: a subagent cannot outlive the turn that spawned it
without a `SubagentStart`, so anything still pending at `Stop` was never adopted.

## Prerequisites

- `bash`, `jq`, `labelctl` (or sources to build it).
- `hooks/label-sync-lib.sh` beside it (sourced).
- Configured in `settings.json` under `hooks.Stop` — normally by
  `scripts/label-sync/install_label_sync.sh`.
- Hook JSON on **stdin**: `{session_id}`.

Environment variables (names only): the `LABEL_SYNC_*` set documented in
`docs/scripts/label-sync-lib.md`.

## Usage examples

```bash
# as wired by install_label_sync.sh — the harness supplies stdin
printf '%s' '{"session_id":"SID"}' | bash scripts/label-sync/hooks/label-sync-stop.sh

# a run where the binary is stale: reap without building
printf '%s' '{"session_id":"SID"}' | LABEL_SYNC_NO_BUILD=1 \
  bash scripts/label-sync/hooks/label-sync-stop.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | **Always.** Explicitly documented: *"ALWAYS 0 (never returns exit 2 / never keeps the turn going)."* |

The `0` is not laziness. A non-zero exit from a `Stop` hook can keep the turn going, so a hook whose only
job is bookkeeping must never fail loudly — a failed reap is a smaller problem than a turn that will not
end.

## Edge cases

- **A refused or denied dispatch.** Its pending registration is reaped here — the intended behaviour.
- **A dispatch that legitimately has not started yet.** Still pending at `Stop` ⇒ reaped. This is the
  conservative choice: a phantom "running" row is worse than a missed registration, which the next
  prompt re-establishes anyway (level-triggered, §11.4.233).
- **No pending directory for the session.** Nothing to do; exits `0`.
- **`labelctl` missing or stale.** With `LABEL_SYNC_NO_BUILD=1` the reap proceeds without a build; without
  it, a detached build is kicked off and the hook continues.
- **Malformed stdin.** Fails soft; the turn still ends.
- **`LABEL_SYNC_DISABLE=1`.** Silent no-op, exit `0`.

## Internal behaviour

1. Sources `label-sync-lib.sh`; `ls_init` returns `1` ⇒ exit `0` silently.
2. `ls_read_payload` — reads `{session_id}` from stdin.
3. Emits the label-sync **update** event marking the session idle.
4. Scans `hooks/pending/<sid>/` and **unregisters** every registration that no `SubagentStart` adopted.
5. Removes the session's pending directory (`ls_drop_pending_dir`).
6. Exits `0`.

## Related scripts

**Sources** `scripts/label-sync/hooks/label-sync-lib.sh`.

**Wired by** `scripts/label-sync/install_label_sync.sh`.

**Counterpart hooks**: `label-sync-agent-register.sh` creates the pending registration (PreToolUse on
`Agent`/`Task`), `label-sync-subagent-start.sh` adopts it. This hook reaps whatever was never adopted.

**Siblings**: `label-sync-session-start.sh`, `label-sync-prompt.sh`, `label-sync-subagent-stop.sh`,
`label-sync-session-end.sh`, `label-sync-model-switch.sh`.

Cross-reference: `docs/label-sync/CONTRACT.md`.

See also `docs/scripts/label-sync-lib.md` and `docs/scripts/label-sync-prompt.md`.

## Last verified

2026-12-04 — `bash -n scripts/label-sync/hooks/label-sync-stop.sh` → exit `0`. Piping
`{"session_id":"SID"}` with `LABEL_SYNC_DISABLE=1` exits `0` and prints nothing.
