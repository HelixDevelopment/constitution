# hooks/label-sync-prompt.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-24T19:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Output](#output)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`label-sync-prompt.sh` is the Claude Code **`UserPromptSubmit` hook**. It does three things on every
prompt, in one pass:

1. **Heartbeat + live refresh** of the session entity. Branch, model and effort may have changed since the
   last prompt, so they are re-derived; and if the entity is missing it is re-registered. This is
   deliberately **level-triggered** rather than edge-triggered (§11.4.233): the hook asserts the state it
   needs to be true, rather than trusting that an earlier event set it. A missed `SessionStart` therefore
   self-heals on the next prompt instead of producing a permanently unlabelled session.
2. **Appends the §11.4.208 request-history ledger row exactly once**, by calling
   `request_history_append.sh`. "Exactly once" is the load-bearing word — a hook that fires more than once
   per prompt must not duplicate history.
3. **Emits the live (effective) label** as `additionalContext` — only when it differs from the last label
   emitted in this session (delta-only, WP6; state file `hooks/lastctx/<sid>`, one line, 0600, per session).
   `SessionStart` (start, resume, compaction) always emits and records its label, so the model sees the
   current track / alias / model / effort at those points and again whenever it changes. A missing,
   empty, unreadable or symlinked record means emit. Note it emits the session's **own (pinned)** binding,
   re-asserted in the single update — not the operator-global active alias. The ledger row of step 2 is
   written on every prompt regardless.

## Prerequisites

- `bash`, `jq`, `labelctl` (or sources to build it).
- `hooks/label-sync-lib.sh` and `hooks/request_history_append.sh` beside it.
- Configured in `settings.json` under `hooks.UserPromptSubmit` — normally by
  `scripts/label-sync/install_label_sync.sh`.
- Hook JSON on **stdin**: `{session_id, cwd, prompt}`.

Environment variables (names only): `CLAUDE_CONFIG_DIR`, `LABEL_SYNC_REQUEST_LEDGER` (the ledger path),
plus the `LABEL_SYNC_*` set documented in `docs/scripts/label-sync-lib.md`.

## Usage examples

```bash
# as wired by install_label_sync.sh — the harness supplies stdin
printf '%s' '{"session_id":"SID","cwd":"/abs/path","prompt":"fix the parser"}' \
  | bash scripts/label-sync/hooks/label-sync-prompt.sh

# point the ledger somewhere explicit
printf '%s' '{"session_id":"SID","prompt":"hello"}' \
  | LABEL_SYNC_REQUEST_LEDGER=/tmp/requests.md \
    bash scripts/label-sync/hooks/label-sync-prompt.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | **Always.** Hooks are fail-soft — a label-sync or ledger fault must never block a prompt. |

Ledger failures are reported on **stderr** (visible with `LABEL_SYNC_DEBUG=1`) rather than by a non-zero
exit, because a non-zero exit from a `UserPromptSubmit` hook would interfere with the prompt itself.

## Output

`additionalContext` JSON on stdout carrying the live label when it changed since the last emission in the
session (always on the first prompt of a session that has no record); otherwise nothing.

## Edge cases

- **Session entity missing.** Re-registered on this prompt — the level-triggered behaviour. A missed
  `SessionStart` is not fatal.
- **Branch/model/effort changed since the last prompt.** The refresh picks it up; the emitted label is
  current, not stale.
- **A prompt whose text is oversized.** The ledger row records `prompt_kind: oversize` and does **not**
  store the text (see `request_history_append.sh`).
- **The ledger append fails.** Recorded as `prompt_kind: lost` — the sha256 and byte count survive, the
  text does not. Never silently dropped, never silently duplicated.
- **`LABEL_SYNC_DISABLE=1`.** Silent no-op, exit `0`.
- **Hook fires more than once for one prompt.** The ledger row is appended **exactly once** by design.
- **Malformed stdin.** Fails soft, exit `0`.

## Internal behaviour

1. Sources `label-sync-lib.sh`; `ls_init` returns `1` ⇒ exit `0` silently.
2. `ls_read_payload` — reads the hook JSON once.
3. Heartbeat: refreshes the session entity; re-registers it if missing.
4. Calls `request_history_append.sh` to write the single ledger row for this prompt.
5. `ls_ctx_changed` compares the label with the session record; if unchanged, return silently. Otherwise
   `ls_ctx_record` stores it and `ls_emit_context` prints the `additionalContext` live label.
6. Exits `0`.

## Related scripts

**Sources** `scripts/label-sync/hooks/label-sync-lib.sh`.

**Calls** `scripts/label-sync/hooks/request_history_append.sh` — the auto-capture seam for §11.4.208.

**Wired by** `scripts/label-sync/install_label_sync.sh`.

**Sibling hooks**: `label-sync-session-start.sh` (registration and alias pinning),
`label-sync-stop.sh` (idle marking and pending reap), the subagent lifecycle hooks, and the opt-in
`label-sync-model-switch.sh`.

Cross-reference: `docs/label-sync/CONTRACT.md`.

See also `docs/scripts/label-sync-lib.md`, `docs/scripts/request_history_append.md` and
`docs/scripts/label-sync-session-start.md`.

## Last verified

2026-12-04 — `bash -n scripts/label-sync/hooks/label-sync-prompt.sh` → exit `0`. Piping a minimal
`{"session_id":"SID","prompt":"x"}` payload with `LABEL_SYNC_DISABLE=1` exits `0` and prints nothing (kill
switch is a silent no-op).
