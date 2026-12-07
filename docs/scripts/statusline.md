# render/statusline.sh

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

`statusline.sh` is the Claude Code **`statusLine` command**. It reads the status-line JSON on stdin and
prints **one line**: the live §11.4.182 label of *this* session —

```text
(T<N>/<branch> - <alias> - <model> - <effort>)
```

— taken from the label-sync snapshot.

The design commitment is that the status line never lies about its own freshness. A plain label means a
plain live reading; anything else carries an explicit marker:

| Marker | Meaning |
| --- | --- |
| `[stale]` | The entity stopped heartbeating (CONTRACT §6). |
| `[done]` | The session was unregistered. |
| `[no-session]` | State exists but holds no entity for this session. |
| `[no-state]` | No readable snapshot — the bus or state is down. |
| `[derived:<why>]` | Fallback: the label was derived from the live process by the canonical labeler (never guessed). |

With **no data at all** it prints `(T?/? - ? - ? - ?)` plus a marker — the honest-unknown form. It never
invents a value (§11.4.6).

That distinction is the whole point. A status line showing a stale label with no marker is worse than one
showing `?`, because the operator has no way to tell that it stopped being true.

## Prerequisites

- `bash`, `jq`; `render/lib.sh` beside it (sourced).
- `labelctl` (or sources to build it) for the `[derived:…]` fallback.
- A label-sync snapshot in `$LABEL_SYNC_DIR` (usually). Absence is handled, not fatal.
- Status-line JSON on **stdin**.

Environment variables (names only): `LABEL_SYNC_DIR`, `LABEL_SYNC_LABELCTL` (see
`docs/scripts/lib.md`).

## Usage examples

Wired in Claude Code settings:

```json
{
  "statusLine": {
    "type": "command",
    "command": "bash /abs/path/constitution/scripts/label-sync/render/statusline.sh"
  }
}
```

`scripts/label-sync/install_label_sync.sh` writes this entry for you (skipped with `--no-statusline`, and a
foreign `statusLine` is never clobbered).

Exercising it directly:

```bash
printf '%s' '{"session_id":"SID"}' | bash scripts/label-sync/render/statusline.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | A line was printed — including the honest-unknown form. |

A status line is cosmetic and must never break the session, so the command always produces its one line
and exits `0`.

## Edge cases

- **No snapshot at all.** Prints `(T?/? - ? - ? - ?)` with `[no-state]`. Not an error, not a blank.
- **Snapshot present, no entity for this session.** `[no-session]`.
- **Entity present but not heartbeating.** `[stale]` — the label is still shown, but marked.
- **Session unregistered.** `[done]`.
- **The canonical labeler is reachable but the snapshot is not.** `[derived:<why>]`, with the reason
  stated so the operator knows the label came from the live process rather than the bus.
- **A branch name with control characters.** Sanitised by `ls_sanitize` (see `docs/scripts/lib.md`) — a
  status line is an escape-sequence context.
- **`LABEL_SYNC_DIR` unreadable.** Degrades to the honest-unknown form.
- **`jq` missing.** Degrades to the honest-unknown form rather than printing a broken partial label.

## Internal behaviour

1. Sources `render/lib.sh`.
2. Reads the status-line JSON from stdin (session identity).
3. Reads `snapshot.json` from `$LABEL_SYNC_DIR` via `ls_entity_label`.
4. If the snapshot lookup succeeds, renders the label plus any `[stale]` / `[done]` marker.
5. If it fails, attempts the `[derived:<why>]` fallback through the canonical labeler.
6. If everything fails, prints `(T?/? - ? - ? - ?)` with a marker.
7. Prints exactly one line and exits `0`.

## Related scripts

**Sources** `scripts/label-sync/render/lib.sh`.

**Wired by** `scripts/label-sync/install_label_sync.sh` (`statusLine` entry).

**Sibling renderers**: `scripts/label-sync/render/title.sh`,
`scripts/label-sync/render/tmux-status.sh`, `scripts/label-sync/render/shell-hook.sh`,
`scripts/label-sync/render/watch-labels.sh`.

Cross-reference: `docs/label-sync/CONTRACT.md` §6, `docs/label-sync/RENDERERS.md`.

See also `docs/scripts/lib.md`, `docs/scripts/title.md` and `docs/scripts/track_branch_label.md`.

## Last verified

2026-12-04 — `bash -n scripts/label-sync/render/statusline.sh` → exit `0`. Piping
`{"session_id":"SID"}` prints exactly one line beginning `(T` and exits `0`; with no snapshot available the
line carries an honest `?` marker rather than an invented label.
