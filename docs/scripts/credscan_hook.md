# credscan_hook.md — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T21:39:40Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Outputs](#outputs)
- [Exit codes](#exit-codes)
- [Edge cases — what a reader gets wrong](#edge-cases-what-a-reader-gets-wrong)
- [Side effects](#side-effects)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Source: `scripts/credscan/credscan_hook.py` (a Claude Code HOOK — not a CLI you call by hand).

## Overview

A counts-only Claude Code hook that inspects an event's text for credential shapes and either BLOCKS the prompt
(high-confidence classes, `UserPromptSubmit`, `block` mode) or adds a warning as `additionalContext`. It never
echoes a value — only class names and counts.

Its honest limit is written into the file: the harness cannot redact what has already been persisted, so a block
stops the prompt reaching the model but the text may still have reached the local transcript/history. The hook
says so in the message it emits, and the operator is told to rotate the credential if it was real.

## Prerequisites

- `python3`, and `credscan.py` importable next to it (the hook inserts its own directory on `sys.path`).
- A harness that sends hook JSON on stdin with `hook_event_name` and either `prompt` or `tool_response`.

## Usage examples

Hooks are invoked by the harness, not by people. To exercise it by hand:

```sh
echo '{"hook_event_name":"UserPromptSubmit","prompt":"token ghp_<36 chars>"}' | python3 credscan_hook.py
echo '{"hook_event_name":"PostToolUse","tool_response":{"out":"…"}}' | python3 credscan_hook.py
echo 'not json' | python3 credscan_hook.py; echo "rc=$?"
```

| Env | Meaning |
| --- | --- |
| `CREDSCAN_HOOK_MODE` | `block` (default) or `warn`. `block` applies ONLY to `UserPromptSubmit` and ONLY for high-confidence classes (`github`, `gitlab`, `sk`, `aws`, `pem`) |

## Outputs

- Block decision (stdout JSON): `{"decision":"block","reason":"Credential-shaped value(s) detected in prompt
  (class=n). Prompt not sent. …","hookSpecificOutput":{"hookEventName":"UserPromptSubmit","suppressOriginalPrompt":true}}`
- Otherwise, when something was counted: `{"hookSpecificOutput":{"hookEventName":"<event>","additionalContext":
  "credscan: credential-shaped value(s) present (class=n). Do not repeat them; the local transcript now holds
  them, so rotate if real."}}`
- Nothing at all when the text is clean, and nothing for any other event name.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | ALWAYS (fail-open) — including malformed JSON, an unreadable module, or any unexpected exception |

## Edge cases — what a reader gets wrong

- **The hook fails OPEN by design.** A broken scanner must not block the operator's prompt; that means a crashed
  hook is silent, and a "no warning" result is not proof the text was clean.
- **Only `UserPromptSubmit` can block, and only for the five high-confidence classes.** A `bearer` token or a
  `jev_gateway`-shaped key in a prompt produces a warning, never a block, even in `block` mode.
- **`CREDSCAN_HOOK_MODE=warn` downgrades everything to a warning.** Leaving it set silently removes the block.
- **`PostToolUse` is always warn-only** (the tool already ran; only `additionalContext` is available).
- **`SessionStart` and every other event name exit 0 with no output.**
- **`tool_response` is serialised to JSON first** (`json.dumps`), so the scan sees escaped newlines and backslashes;
  the prompt branch instead replaces a literal `\n` with a real newline. The two branches therefore treat
  multi-line content slightly differently.
- **The block reason names the classes and counts**, never the value — but it does become part of the transcript,
  so a blocked prompt still leaves a trail that a credential was typed.

## Side effects

None: the hook reads stdin, imports the scanner, prints a JSON decision, exits 0. It writes no files (the scanner's
control needle creates and removes one temp file per call).

## Internal behaviour

Insert the script's directory on `sys.path` → import `credscan` → read JSON from stdin → pick the text by event
name → `credscan.scan_text(...)` → if nothing was counted, exit 0 → in `block` mode on `UserPromptSubmit` with any
high-confidence class, print the block decision, else print the `additionalContext` warning → any exception except
`SystemExit` exits 0.

## Related scripts

| File | Relation |
| --- | --- |
| [credscan](credscan.md) | The scanner (`scan_text`, `HIGH_CONF`) this hook imports |
| [credscan_check_timer](credscan_check_timer.md) | The unattended ratchet check — the other half of the same protection |
| [install_timer](install_timer.md) | Installs the timer; it explicitly does NOT install this hook or touch any settings.json |

## Last verified

2026-12-04 (source read in full; the bare `echo | python3` forms above were exercised for the malformed-input path —
exit 0. No harness hook registration was modified or tested).
