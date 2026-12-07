# multitrack_fallback_monitor.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Why a transcript tail, and not an exit code](#why-a-transcript-tail-and-not-an-exit-code)
- [The signature and its sub-classification](#the-signature-and-its-sub-classification)
- [Usage](#usage)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.187 / §11.4.101 / §11.4.128 / §11.4.6
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/multitrack_fallback_monitor.sh`

## Overview

A side-effect-free background monitor that tails **one** Claude Code session
transcript (JSONL) for a rate-limit signature and, only on a genuine
quota-exhausted limit, invokes
[`multitrack_alias_orchestrator.sh`](multitrack_alias_orchestrator.md)
`fallback --track T` so that alias's track moves to a healthy alias.

## Why a transcript tail, and not an exit code

The native interactive account path (`CLAUDE_CONFIG_DIR=… cma_run`) never goes
through a router, and a hard usage-limit 429 does **not** make the interactive
process exit — the session continues with new turns. The only real-time signal is
the persisted transcript, where Claude Code writes an API-error line. This is a
transcript-signature approximation, not photon-level detection, and the header
says so.

## The signature and its sub-classification

Structural match: a JSONL line carrying **both** `"apiErrorStatus":429` and
`"isApiErrorMessage":true`. The text is then sub-classified:

- **quota-exhausted** — also carries a reset/weekly-limit marker ⇒ ACT.
- **transient** — carries a not-your-usage-limit / retryable marker ⇒ NO-OP.
- **unclassified 429** — structural match with neither marker ⇒ **NO-OP**. This
  is the deliberate safe default: never fire without positive quota evidence.
- no structural match ⇒ ignore.

## Usage

```text
multitrack_fallback_monitor.sh --daemon --alias A --track T --transcript P
multitrack_fallback_monitor.sh --once   --alias A --track T --transcript P
multitrack_fallback_monitor.sh --help
```

`--alias`, `--track` and `--transcript` are all REQUIRED. Optional: `--route R`
(when the worker is headless, a rate-limit signature also calls
`mt_balance_mark_fail` so the route drops out of rotation) and `--config PATH`
(else `$MT_CONFIG`, else the built-in signature defaults).

## Edge cases and failure modes

- **`--daemon` runs until killed** (or until `MT_MONITOR_MAX_SECONDS`, default 0 =
  unbounded). Always start it detached with its output redirected; a foreground
  daemon looks like a hang.
- **The transcript is opened READ-ONLY.** Nothing writes, truncates or locks it.
  The only write is one tiny epoch-integer idempotency file under
  `MT_MONITOR_STATE_DIR`, plus whatever log the launcher redirects.
- **An unclassified 429 is the silent-looking case.** It emits a decision line but
  takes no action; if you are debugging "why didn't the fallback fire", read the
  classification, not just the absence of a rebind.
- `--once` is the deterministic entry for tests and probes; it starts at
  `MT_MONITOR_FROM_LINE` (default 1).
- Signature overrides: `MT_MONITOR_QUOTA_MARKERS` /
  `MT_MONITOR_TRANSIENT_MARKERS`, or `fallback.signatures:` in the host config.

## Related scripts

- [`multitrack_alias_orchestrator.sh`](multitrack_alias_orchestrator.md) — the
  `fallback` CLI it invokes.
- [`multitrack_conductor_monitor_autoarm.sh`](multitrack_conductor_monitor_autoarm.md)
  — arms one monitor for the conductor session at `SessionStart`.
- [`multitrack_cwd_hook.sh`](multitrack_cwd_hook.md) — arms one per track worker.
- [`multitrack_balance.sh`](multitrack_balance.md) — receives `mark_fail` on a
  headless route.

## Last verified

2026-12-04 — options, the signature/sub-classification rules and defaults re-read
from the working tree.
