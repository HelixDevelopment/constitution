# hooks/label-sync-session-start.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-24T19:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [The pinning rule (CONTRACT §4.2)](#the-pinning-rule-contract-42)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Output](#output)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`label-sync-session-start.sh` is the Claude Code **`SessionStart` hook**. It registers — or re-asserts —
the SESSION entity in label-sync state, and emits the live label so the model can see it.

For each session it records:

- the `session_id`;
- the owning `claude` pid (for liveness);
- the `cwd`;
- track / branch / alias / model / effort, **derived by the canonical labeler**.

### The pinning rule (CONTRACT §4.2)

A session whose alias is derived from this process's `CLAUDE_CONFIG_DIR` is **pinned** to it. Two terminals
running on two different aliases each keep their own label, whatever the operator-global "active alias"
happens to be. Without that pin, a second terminal would silently relabel the first one's work — the
labels would describe the operator's current focus rather than the work in each shell.

A session **resumed under a different alias** is re-registered with the new alias, and the core
re-renders the whole subtree (CONTRACT §4.3), so a resumed session does not keep a stale label.

The hook **never writes `active.json`** — it reports, it does not decide the global active alias.

## Prerequisites

- `bash`, `jq`, `labelctl` (or sources to build it).
- `hooks/label-sync-lib.sh` beside it (sourced).
- Configured in `settings.json` under `hooks.SessionStart` — normally by
  `scripts/label-sync/install_label_sync.sh`.
- The hook JSON on **stdin**.

Environment variables (names only): `LABEL_SYNC_DIR`, `LABEL_SYNC_BIN`, `LABEL_SYNC_LABELER`,
`CLAUDE_CONFIG_DIR`, `LABEL_SYNC_DISABLE`, `LABEL_SYNC_NO_BUILD`. See
`docs/scripts/label-sync-lib.md` for the full set.

## Usage examples

```bash
# as wired by install_label_sync.sh — the harness supplies stdin
echo '{"session_id":"SID","cwd":"/abs/path","hook_event_name":"SessionStart"}' \
  | bash scripts/label-sync/hooks/label-sync-session-start.sh

# temporary kill switch
echo '{"session_id":"SID"}' | LABEL_SYNC_DISABLE=1 \
  bash scripts/label-sync/hooks/label-sync-session-start.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | **Always.** Hooks are fail-soft: a label-sync fault must never block a session from starting. |

There is no failure code by design. If you need to know whether registration worked, inspect the state
under `$LABEL_SYNC_DIR` or enable `LABEL_SYNC_HOOK_DEBUG=1`.

## Output

Emits the live label as **`additionalContext`** JSON on stdout, so the model itself sees its current
track / branch / alias / model / effort.

## Edge cases

- **Delta record dropped first (WP6).** Right after the payload is read, the hook deletes
  `hooks/lastctx/<sid>`, before the binary check and the registration. A start, resume or compaction
  that then fails (no `labelctl`, state lock busy) therefore leaves the next prompt emitting the label
  instead of staying silent on a stale record.

- **`LABEL_SYNC_DISABLE=1`.** Silent no-op, exit `0`.
- **`labelctl` missing or stale.** A single detached build is kicked off; the hook proceeds without it
  rather than blocking the session start.
- **A resumed session with a different alias.** Re-registered under the new alias; the subtree is
  re-rendered (§4.3).
- **`CLAUDE_CONFIG_DIR` unset.** No per-process alias to pin to; the canonical derivation applies.
- **Malformed stdin JSON.** Fails soft, exit `0` — never a blocked session.
- **Two terminals, two aliases.** Each keeps its own label because of the pin; this is the behaviour the
  hook exists to guarantee.

## Internal behaviour

1. Sources `label-sync-lib.sh`.
2. `ls_init` — resolves state; returns `1` ⇒ exit `0` silently.
3. `ls_read_payload` — reads the hook JSON from stdin once.
4. `ls_claude_pid` — discovers the owning `claude` pid (or takes `LABEL_SYNC_CLAUDE_PID`).
5. `ls_derive` — derives track/branch/alias/model/effort via the canonical labeler.
6. Registers or re-asserts the session entity, including the alias pin taken from `CLAUDE_CONFIG_DIR`.
7. `ls_emit_context` — prints the `additionalContext` label for the model.
8. Exits `0`.

It never writes `active.json`.

## Related scripts

**Sources** `scripts/label-sync/hooks/label-sync-lib.sh`.

**Wired by** `scripts/label-sync/install_label_sync.sh`.

**Sibling hooks**: `label-sync-prompt.sh` (heartbeat and refresh on each prompt),
`label-sync-stop.sh` (marks the session idle), `label-sync-session-end.sh` (teardown),
`label-sync-agent-register.sh` / `label-sync-subagent-start.sh` / `label-sync-subagent-stop.sh`
(dispatch/subagent lifecycle), `label-sync-model-switch.sh` (opt-in model switch).

Cross-reference: `docs/label-sync/CONTRACT.md` §4.2, §4.3.

See also `docs/scripts/label-sync-lib.md`, `docs/scripts/label-sync-prompt.md` and
`docs/scripts/labelctl.md`.

## Last verified

2026-12-04 — `bash -n scripts/label-sync/hooks/label-sync-session-start.sh` → exit `0`. Piping a minimal
`{"session_id":"SID"}` payload with `LABEL_SYNC_DISABLE=1` exits `0` and prints nothing (the kill switch
makes it a silent no-op).
