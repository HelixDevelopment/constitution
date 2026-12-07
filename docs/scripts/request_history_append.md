# hooks/request_history_append.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [Opt-in only](#opt-in-only)
  - [Secrets are redacted before the append (§11.4.10)](#secrets-are-redacted-before-the-append-11410)
  - [Large prompts, and why they never travel as an argument](#large-prompts-and-why-they-never-travel-as-an-argument)
  - [Exactly-once, with a stated limit](#exactly-once-with-a-stated-limit)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [`prompt_kind` values](#prompt_kind-values)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`request_history_append.sh` appends **one** operator-request row to the project-local §11.4.208
request-history ledger. It is the auto-capture seam that
`hooks/label-sync-prompt.sh` (`UserPromptSubmit`) calls for every prompt.

The row is a JSONL object, newest **last**, append-only under `flock`:

```text
{accepted, timezone, session_id, prompt, prompt_kind, prompt_bytes,
 prompt_sha256, redactions, track, alias, model, effort, cwd, source}
```

`accepted` is ISO-8601 **with a numeric UTC offset**; `timezone` is the zone abbreviation. Unrecoverable
fields are the literal string `UNKNOWN` — §11.4.208(A): never invented.

### Opt-in only

The ledger exists **only** where `LABEL_SYNC_REQUEST_LEDGER` names it (or where
`install_label_sync.sh --request-ledger PATH` wrote that into `settings.json`'s `env`). An existing
`docs/requests/` directory does **not** auto-create one (`review finding 7`). Nothing is captured silently.

### Secrets are redacted before the append (§11.4.10)

Before writing, the text is redacted for: GitHub tokens (`ghp_`/`gho_`/`ghu_`/`ghs_`/`ghr_`/`github_pat_`),
GitLab (`glpat-`), Slack (`xox?-`), AWS key ids (`AKIA`/`ASIA`), `sk-…` API keys, **PEM private key
blocks**, and `password` / `secret` / `token` / `api_key` `= value` pairs. The number of redactions is
recorded in the `redactions` field.

### Large prompts, and why they never travel as an argument

The text **never** travels as a command argument: there is a 128 KiB per-argument limit and exceeding it
fails with `E2BIG`. Instead it is written to a `0600` temp file in the state dir and read by **one** `perl`
process that does redact + sha256 + dedupe + row + Markdown twin in a single pass.

If the append fails anyway, a `lost` row is written instead (sha256 and byte count, **no text**),
`ledger-failures.count` is incremented, and with `LABEL_SYNC_DEBUG=1` or `LABEL_SYNC_HOOK_DEBUG=1` a line
goes to stderr. A lost row is an honest record of a failure, not a silent gap.

### Exactly-once, with a stated limit

The same `(session, prompt-sha256)` arriving twice within `LABEL_SYNC_LEDGER_DEDUPE_MS` (default `2000`)
is treated as the **same event delivered twice** — which happens when hooks are wired in two settings files
— and is not re-appended. The dedupe state stores the hash, never the text.

**Limit (§11.4.6):** `UserPromptSubmit` carries no prompt id (the 2.1.296 binary supplies only
`{prompt, session_title}`), so a *genuinely* identical prompt that the operator re-sends inside the window
is also dropped. That is a known and documented consequence of the dedupe, not a bug being hidden.

## Prerequisites

- `bash`, `jq`, `perl`.
- `LABEL_SYNC_REQUEST_LEDGER` set, or `--request-ledger` recorded in settings by the installer. Without it
  nothing is captured.
- A writable state dir (`$LABEL_SYNC_DIR`).
- The prompt text, from stdin or the prompt payload.

Environment variables (names only): `LABEL_SYNC_REQUEST_LEDGER`, `LABEL_SYNC_LEDGER_MAX_BYTES`,
`LABEL_SYNC_LEDGER_DEDUPE_MS`, `LABEL_SYNC_DIR`, `LABEL_SYNC_DEBUG`, `LABEL_SYNC_HOOK_DEBUG`.

## Usage examples

```bash
# normally called by label-sync-prompt.sh, not by hand
printf '%s' '{"session_id":"SID","prompt":"fix the parser"}' \
  | LABEL_SYNC_REQUEST_LEDGER=docs/requests/history.md \
    bash scripts/label-sync/hooks/request_history_append.sh

# enable the ledger at install time
bash scripts/label-sync/install_label_sync.sh --apply --request-ledger docs/requests/history.md
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Appended. |
| `0` | **Deduped** — the same event within the window; deliberately not an error. |
| `0` | **No ledger configured** — nothing is captured, and that is not a failure. |

Internally the `perl` worker uses `3` to signal *duplicate (not appended)*, and `1` for an open/print/close
failure. Those are translated by the wrapper: a duplicate becomes the `0 deduped` outcome, and a write
failure becomes a `lost` row plus a non-fatal outcome. The hook never fails a prompt.

## `prompt_kind` values

| Value | Meaning |
| --- | --- |
| `verbatim` | Stored as received. |
| `verbatim-redacted` | Stored after redaction (`redactions` > 0). |
| `oversize` | Exceeded `LABEL_SYNC_LEDGER_MAX_BYTES`; **text not stored**, size and hash are. |
| `lost` | The append failed; **text not stored**, sha256 and byte count are. |
| `withheld` | No redactor was available — the text is **never** written unredacted. |

`withheld` is the important one: when the redactor is unavailable the tool refuses to store the prompt
rather than storing it raw. Refusing to record is the safe direction.

## Edge cases

- **No `LABEL_SYNC_REQUEST_LEDGER`.** Nothing is captured (`0`). An existing `docs/requests/` does not
  implicitly opt you in.
- **Hooks wired in two settings files.** The second delivery is deduped, not appended.
- **An identical prompt re-sent within the dedupe window.** Also dropped — the documented limit above.
- **A prompt over `LABEL_SYNC_LEDGER_MAX_BYTES`.** An `oversize` row: hash and byte count, no text.
- **A failed append.** A `lost` row, `ledger-failures.count` incremented, stderr diagnostics when enabled.
- **No redactor available.** `withheld` — text never stored unredacted.
- **A `<ledger dir>/history.md` that exists.** The optional human-readable twin is maintained alongside the
  JSONL.
- **Concurrent prompts.** Serialised by `flock`, so rows are not interleaved.

## Internal behaviour

1. Resolves the ledger path; absent ⇒ exit `0` with nothing captured.
2. Writes the prompt text to a `0600` temp file in the state dir (never as an argument).
3. One `perl` pass: read raw → redact → sha256 → dedupe check → build the JSONL row → append under
   `flock` → update the Markdown twin when present.
4. Records `redactions`, `prompt_kind`, `prompt_bytes`, `prompt_sha256`, `accepted`, `timezone`, plus the
   label fields (`track`, `alias`, `model`, `effort`) and `cwd`, `source`.
5. On failure writes a `lost` row and bumps `ledger-failures.count`.
6. Exits `0` in every case.

## Related scripts

**Called by** `scripts/label-sync/hooks/label-sync-prompt.sh` (the `UserPromptSubmit` hook).

Cross-reference: §11.4.208 (operator-request history), §11.4.10 (credentials/redaction).

See also `docs/scripts/label-sync-prompt.md`, `docs/scripts/label-sync-lib.md` and
`docs/scripts/install_label_sync.md`.

## Last verified

2026-12-04 — `bash -n scripts/label-sync/hooks/request_history_append.sh` → exit `0`. Running it with
**no** `LABEL_SYNC_REQUEST_LEDGER` set exits `0` and appends nothing (opt-in semantics).
