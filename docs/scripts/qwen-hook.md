# qwen-hook — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:29:00Z |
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

Source: `constitution/scripts/label-sync/adapters/qwen/qwen-hook.sh` (20 lines).
Tests: [`test_real_agents`](test_real_agents.md).

## Overview

The Qwen Code hook → label bus adapter, implemented as a **delegation shim**. Qwen Code is a
Gemini-CLI fork and is treated as hook-compatible: this script sets the agent name and hands control
to [`gemini-hook`](gemini-hook.md).

```sh
exec "$(dirname "$0")/../gemini/gemini-hook.sh"   # with LABEL_SYNC_HOOK_AGENT=qwen
```

## Prerequisites

- `bash`, `jq`, a label state dir / bus.
- Hooks declared under `hooks` in `~/.qwen/settings.json` (written by `install_adapters.sh`).

## Usage

Invoked by Qwen Code per hook event. stdin is passed through unchanged to the Gemini adapter.

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | always — inherited from the Gemini adapter |

`exec` is the right primitive here, not a subshell: it replaces the process, so the hook's exit
status is the Gemini adapter's status with no intermediate status to mishandle.

## Edge cases

- **The agent name is the only difference.** Setting `LABEL_SYNC_HOOK_AGENT=qwen` before delegating
  is what makes every Qwen row identifiable; without it, Qwen sessions appear as `gemini`.
- A **copy** of the Gemini adapter for Qwen would be the defect this file avoids: two copies of one
  event mapping drift, and the drift shows up as "the same agent behaves differently depending on
  which wrapper started it".
- Because it delegates, a Qwen-specific payload quirk belongs in the Gemini adapter (shared), not
  here — unless it would break Gemini, in which case the branch belongs in the shared file with a
  comment naming both agents.
- The `dirname`-relative resolution means the two directories must keep their relative layout; moving
  one without the other breaks Qwen silently (exit 0 via the shell's command-not-found is not
  possible with `exec`, which fails loudly — that is deliberate).

## Internal behaviour

Export `LABEL_SYNC_HOOK_AGENT=qwen` → `exec` the Gemini adapter with the inherited stdin and
arguments.

## Related scripts

- [`gemini-hook`](gemini-hook.md) — the implementation.
- [`_edit_config`](_edit_config.md) — the installer's config editor.
- [`test_real_agents`](test_real_agents.md) — real-run evidence.

## Last verified date

2026-12-05 — the whole file (20 lines) read at this revision. Not executed.
