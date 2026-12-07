# install_label_sync.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [Why the merge is careful](#why-the-merge-is-careful)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Flags](#flags)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`install_label_sync.sh` is the **auto-wiring installer** for the label-sync system
(§11.4.228(D), §11.4.164, §11.4.75).

Its job is that every consumer which pulls the constitution behaves identically **with no hand editing**.
It merges the label-sync hook entries — plus the `statusLine` — into a target Claude Code
`settings.json`:

| Hook event | Script |
| --- | --- |
| `SessionStart` | `hooks/label-sync-session-start.sh` |
| `UserPromptSubmit` | `hooks/label-sync-prompt.sh` |
| `PreToolUse` (`Agent`/`Task`) | `hooks/label-sync-agent-register.sh` |
| `SubagentStart` | `hooks/label-sync-subagent-start.sh` |
| `SubagentStop` | `hooks/label-sync-subagent-stop.sh` |
| `Stop` | `hooks/label-sync-stop.sh` |
| `SessionEnd` | `hooks/label-sync-session-end.sh` |
| `PostModelSwitch` | `hooks/label-sync-model-switch.sh` (opt-in: `--with-model-switch`) |
| `statusLine` | `render/statusline.sh` (skipped with `--no-statusline`) |

### Why the merge is careful

Editing a user's `settings.json` is an operation that can lose someone's configuration, so the guarantees
are explicit:

- the merge is **structural** (via `jq`), never textual;
- it **preserves** every existing key and every existing hook;
- it **never duplicates** — an entry of ours is recognised by its script name, de-duplicated, and
  refreshed in place;
- it is **idempotent** — applying N times yields a byte-identical file and no extra backup;
- it writes a **backup** before the first change;
- it **refuses** a settings file that is not valid JSON rather than overwriting it;
- a **foreign `statusLine` is never clobbered**.

**The default is `--dry-run`**: nothing is written and a unified diff is shown, so the normal first
invocation is a safe look at what would change.

## Prerequisites

- `bash`, `jq`.
- A target `settings.json` (existing, or a directory where one will be created).
- No environment variables are read.

## Usage examples

```bash
# the default: show the diff, write nothing
bash scripts/label-sync/install_label_sync.sh

# inspect a specific project's settings
bash scripts/label-sync/install_label_sync.sh \
  --dry-run --scope project --project-root /abs/path/to/project

# actually wire it
bash scripts/label-sync/install_label_sync.sh --apply --scope project --project-root /abs/path/to/project

# include the opt-in model-switch hook
bash scripts/label-sync/install_label_sync.sh --apply --with-model-switch

# wire every supported platform
bash scripts/label-sync/install_label_sync.sh --apply --platform all

# keep an existing statusLine untouched
bash scripts/label-sync/install_label_sync.sh --apply --no-statusline
```

## Flags

| Flag | Meaning |
| --- | --- |
| `--apply` / `--dry-run` | Write, or show the diff only. **Default is `--dry-run`.** |
| `--platform claude\|all` | Which platform's config to wire. |
| `--scope project\|user` | Project-level or user-level settings. |
| `--project-root DIR` | The project whose settings to edit when `--scope project`. |
| `--with-model-switch` | Also wire the opt-in `PostModelSwitch` hook. |
| `--no-statusline` | Do not touch `statusLine` (keeps a foreign one intact). |
| `--allow-both-scopes` | Permit an operation spanning both scopes; otherwise **refused** (exit `2`). |

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | OK — including "already wired" (nothing to do) and a dry-run. |
| `1` | Refused: the settings file is not valid JSON, or is not a JSON object. |
| `2` | Usage error or precondition failure (for example both scopes without `--allow-both-scopes`). |

Exit `1` and `2` are both refusals but mean different things: `1` is *"your settings file is not
something I can safely edit"*, `2` is *"you asked for something I do not accept"*. Neither overwrites
anything.

## Edge cases

- **A settings file that is not valid JSON.** Refused (`1`); nothing is written. Rewriting it would destroy
  whatever the user had.
- **A settings file that is valid JSON but not an object.** Refused (`1`) — hooks cannot be merged into a
  list or a scalar.
- **A foreign `statusLine` already present.** Left alone. Use `--no-statusline` to skip the key entirely.
- **Running `--apply` twice.** Idempotent: byte-identical result, no second backup.
- **Both scopes requested without `--allow-both-scopes`.** Refused (`2`).
- **Our own hook already wired but stale.** Refreshed in place (recognised by script name), not appended a
  second time.
- **No `settings.json` yet.** Created; the backup step is skipped because there was nothing to back up.

## Internal behaviour

1. Parses flags; `usage()` (exit `2`) on any usage error.
2. Resolves the target settings path from `--scope` / `--project-root`.
3. Reads and validates the existing file as a JSON **object** (`1` if not).
4. Writes a backup before the first change.
5. Builds the desired hook structure and merges it structurally with `jq`: our entries are identified by
   script name, de-duplicated, refreshed in place; every other key and hook is preserved.
6. Merges `statusLine` unless `--no-statusline` or a foreign one is present.
7. `--dry-run`: prints a unified diff and exits `0`. `--apply`: writes atomically and exits `0`.

## Related scripts

**Wires** every script under `scripts/label-sync/hooks/` and `scripts/label-sync/render/statusline.sh`.

**Related**: `scripts/label-sync/adapters/install_adapters.sh` (the same auto-wiring discipline for the
other agent platforms) and `scripts/label-sync/labelctl.sh` (the runtime entry point the wired hooks use).

Cross-reference: `docs/label-sync/CONTRACT.md`.

See also `docs/scripts/install_adapters.md`, `docs/scripts/label-sync-lib.md` and
`docs/scripts/statusline.md`.

## Last verified

2026-12-04 — `bash -n scripts/label-sync/install_label_sync.sh` → exit `0`. `bash
scripts/label-sync/install_label_sync.sh` with no arguments performs a **dry run** and exits `0` (the
default is `--dry-run`, so the bare invocation is safe).
