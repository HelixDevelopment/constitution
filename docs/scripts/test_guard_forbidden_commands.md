# test_guard_forbidden_commands — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:35:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Case classes](#case-classes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/hooks/test_guard_forbidden_commands.sh` (288 lines).
Tests under test: [`guard-forbidden-commands`](guard-forbidden-commands.md).

## Overview

The hermetic suite for the `PreToolUse` guard that blocks the forbidden command classes (emulator,
force-push, `--no-verify`, `--no-gpg-sign`, `sudo`/`su`, host power). Its first job, per the header,
is closing a **carrier-versus-invocation false positive** (§11.4.196(D) / §11.4.201(7)(a)) for the
emulator, force-push, `--no-verify` and `--no-gpg-sign` gates: a command that merely *mentions* a
forbidden token must not be refused.

The BOB-099 remediation (2026-08-19) hoisted the `SCRUBBED_COMMAND` projection **above** the
remaining raw-`$COMMAND` checks so every structural-match gate sees the same
quote-/comment-/heredoc-scrubbed view — the sudo/su and host-power gates already routed through it.

## Prerequisites

- `bash`, `jq`.
- The guard as a sibling file.

## Usage

```sh
bash scripts/hooks/test_guard_forbidden_commands.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every case PASSed |
| `1` | at least one case FAILed (each failure names the case) |

## Case classes

The suite is built from four classes, and a suite missing any one of them cannot distinguish a
working guard from a broken one:

1. **golden-TRUE** — the real forbidden invocation must BLOCK (`rc 2`).
2. **golden-FALSE-CARRIER** — text that mentions a trigger but is not an invocation (a comment, a
   grep pattern, a commit message, an echoed string) must ALLOW (`rc 0`).
3. **escape hatch** — `# guardrails:allow <reason>` downgrades an overridable class; the
   host-power class stays blocked.
4. **shape variants** — spaced / glued / =-joined spellings, since the guard matches argv shapes,
   not substrings.

## Edge cases

- Trigger tokens in the suite are assembled from fragments so the file's own command line cannot
  trip the hook while the suite is running.
- The carrier cases are the ones that catch the historical regressions: line 384 of the guard records
  a command *starting with* `push` being refused as a force-push, and line 673 records a sudo-class
  false positive from a substring match inside a quoted list. A suite that only proves blocks would
  have kept both.

## Internal behaviour

Each case is a JSON payload built in the shell and piped to the guard; the observed status is
compared with the expected status; PASS/FAIL lines are printed and a non-zero count yields `exit 1`.

## Related scripts

- [`guard-forbidden-commands`](guard-forbidden-commands.md) — the guard.
- [`test_guard_bypasses`](test_guard_bypasses.md), [`test_guard_nul_regression`](test_guard_nul_regression.md)
  — the sibling suites for the destructive-path guard.
- [`spelling_battery_report`](spelling_battery_report.md) — replays option spellings.

## Last verified date

2026-12-05 — header, case classes and the two cited guard regressions read at this revision. Not
executed.
