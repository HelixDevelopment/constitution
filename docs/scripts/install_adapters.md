# adapters/install_adapters.sh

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
- [Flags](#flags)
- [Config files touched](#config-files-touched)
- [Output](#output)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`install_adapters.sh` is the **idempotent installer** of the label-sync CLI-agent adapters into every
**detected** agent's own configuration (§11.4.228(D): detect platforms, wire, self-validate, idempotent,
dry-run-capable).

Per agent it edits **exactly one** config file, through `_edit_config.py`, which:

- refuses invalid JSON / TOML / YAML,
- never clobbers a user's own setting,
- backs up before every change,
- writes atomically.

That combination is why this is safe to run on someone's real home directory: a config it cannot parse is
a refusal, not a rewrite.

**Claude Code is not handled here.** Its hooks are installed by `install_label_sync.sh` (the HOOKS
stream); this tool covers the other agents.

## Prerequisites

- `bash`, `python3` **and PyYAML** (absent `python3`/PyYAML ⇒ exit `2`).
- `adapters/_edit_config.py` present (a broken adapters dir ⇒ exit `2`).
- No files are needed beyond the agents' own config paths.

Environment variables (names only): `HOME`, `XDG_CONFIG_HOME`, `KIMI_CODE_HOME` — all **ignored** when
`--home` is given.

## Usage examples

```bash
# the default: show what would change, write nothing
bash scripts/label-sync/adapters/install_adapters.sh

# print the detection table and exit
bash scripts/label-sync/adapters/install_adapters.sh --list

# wire every detected agent
bash scripts/label-sync/adapters/install_adapters.sh --apply

# wire named agents even if not detected
bash scripts/label-sync/adapters/install_adapters.sh --apply --agents kimi,opencode,crush

# resolve every path under a scratch home (test mode — cannot touch the real home)
bash scripts/label-sync/adapters/install_adapters.sh --apply --home /tmp/fake-home

# roll back the managed wiring
bash scripts/label-sync/adapters/install_adapters.sh --apply --remove
```

## Flags

| Flag | Meaning |
| --- | --- |
| `--dry-run` / `--apply` | Show, or write. **Default is `--dry-run`.** |
| `--remove` | With `--apply`, strips the managed wiring (rollback). |
| `--home DIR` | Resolve **every** path under `DIR`, ignoring `HOME`/`XDG_*`/`KIMI_CODE_HOME`. Test mode: a run with `--home` can never touch the real home. |
| `--agents auto\|list` | `auto` (default) detects via `command -v <bin>` or an existing config dir; an explicit comma list is wired even when not detected. |
| `--list` | Print the detection table and exit. |
| `--quiet` | Suppress per-agent status lines. |

## Config files touched

| Agent | File | Mechanism | Status |
| --- | --- | --- | --- |
| `kimi` | `.kimi-code/config.toml` | `[[hooks]]` ×6 events | Confirmed |
| `opencode` | `.config/opencode/opencode.json` | plugin `file://` URL (module file for 1.x; the `opencode/` **directory** for ≥ 2) | Confirmed |
| `crush` | `.config/crush/crush.json` | `hooks.PreToolUse` | Confirmed |
| `aider` | `.aider.conf.yml` | `notifications-command` | Confirmed |
| `codex` | `.codex/config.toml` | `notify` | **UNCONFIRMED** |
| `gemini` | `.gemini/settings.json` | `hooks` | **UNCONFIRMED** |
| `qwen` | `.qwen/settings.json` | `hooks` | **UNCONFIRMED** |

The three `UNCONFIRMED` rows are marked as such in the script's own header — the file/mechanism is what the
installer assumes, but it has not been verified against those agents' current releases. Treat a silent
success there as unproven.

## Output

One status line per agent on stdout:

```text
<agent> <status> <path> [detail]
```

`status` is one of `created`, `updated`, `unchanged`, `removed`, `absent`, `would-created`,
`would-updated`, `would-removed`, `conflict`, `invalid`, `skip`, `not-detected`.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All requested agents OK — **`not-detected` agents are NOT failures**. |
| `1` | At least one agent **REFUSED** (invalid existing config, or a conflict). That file is untouched. |
| `2` | Cannot determine: `python3`/PyYAML missing, adapters dir broken, or a usage error. **`2` is never a pass.** |

Exit `1` is the important refusal: an agent whose config could not be safely parsed or which conflicts
with the wiring is left exactly as it was, and reported. Nothing is force-merged.

## Edge cases

- **An agent not installed.** `not-detected`, exit `0`. Not installing an adapter for an absent agent is
  not a failure.
- **An existing config that fails to parse.** `invalid` → exit `1`, file untouched.
- **A user's own conflicting setting.** `conflict` → exit `1`, never clobbered.
- **`--home` given.** Every path resolves under it, so a test run cannot reach the real home.
- **Running `--apply` twice.** `unchanged` — idempotent.
- **`--remove`.** Strips only the managed wiring (`removed`), leaving user entries intact.
- **`opencode` version differences.** 1.x takes a module `file://` URL; ≥ 2 takes the directory. Getting
  this wrong is the visible failure mode to check first.
- **An explicit `--agents` list naming an undetected agent.** It is wired anyway (that is the documented
  meaning of an explicit list).

## Internal behaviour

1. Parses flags; `--list` prints the detection table and exits.
2. Detects agents (`command -v`, or an existing config dir under the resolved home) unless `--agents` names
   them explicitly.
3. For each agent, locates its single config file under the resolved home.
4. Delegates the edit to `_edit_config.py`, which validates, backs up, and writes atomically; a parse
   failure or conflict returns `invalid` / `conflict`.
5. Prints one status line per agent plus a summary.
6. Exits `0` / `1` / `2` per the table.

## Related scripts

**Calls** `scripts/label-sync/adapters/_edit_config.py`.

**Wires** the adapters under `scripts/label-sync/adapters/{kimi,opencode,crush,aider,codex,gemini,qwen,generic}/`,
which source `scripts/label-sync/adapters/lib/adapter_lib.sh` or call
`scripts/label-sync/adapters/lib/label-adapter-event.sh`.

**Companion installer** for Claude Code: `scripts/label-sync/install_label_sync.sh`.

Cross-reference: `docs/label-sync/CONTRACT.md`.

See also `docs/scripts/adapter_lib.md`, `docs/scripts/label-adapter-event.md` and
`docs/scripts/install_label_sync.md`.

## Last verified

2026-12-04 — `bash -n scripts/label-sync/adapters/install_adapters.sh` → exit `0`. `bash
scripts/label-sync/adapters/install_adapters.sh --list` prints the detection table and exits `0`; the bare
invocation defaults to `--dry-run`, so it writes nothing.
