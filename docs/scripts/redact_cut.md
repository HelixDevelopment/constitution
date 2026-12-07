# redact_cut — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:08:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Why a class word instead of a truncated message](#why-a-class-word-instead-of-a-truncated-message)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/release/redact_cut.sh` (490 lines).
Tests: `tests/release/`; channel census in `tests/release/channels.tsv` and the threat models under
`docs/qa/con227_234_2026_11_11/round5/`, `round6/`, `round7/`.

## Overview

The **output controls** of the release scripts for text that comes from an external command or from
the caller (CON-234 class, §11.4.10). Sourced, never executed.

Round 5 was a structural redesign against a written threat model; round 6 added the directory
resolution detail; round 7 added environment reconstruction. That history is in the header because
each round closed a measured leak channel, and the census file enumerates the channels.

## Prerequisites

- `bash` 4+.
- Sourced early: the header notes the sourcing form uses a **parameter expansion** for the directory
  so that "no external command runs before `rc_env_lockdown`" — a `$(dirname …)` before the lockdown
  would itself run a binary with the untrusted environment.

## Usage

Seven public functions. The four primary controls plus `rc_env_lockdown`, `rc_url_has_userinfo`,
`rc_env_clean`:

| Function | Contract |
| --- | --- |
| `rc_err_class` | stdin → stdout. **The primary control for network commands** (`git fetch`, `git push`, `curl`): their stderr is never printed; it becomes ONE word of a closed set (`no-message`, `url-invalid`, `tls-error`, `auth-failed`, `ref-error`, `repository-not-found`, `rejected-non-fast-forward`, `remote-rejected`, `rejected`, …) |
| `rc_url_has_userinfo` | detects a URL carrying credentials, so a caller can refuse or redact it |
| `rc_env_lockdown` | drops the untrusted inherited environment before any child runs |
| `rc_env_clean` | re-executes the script with an empty environment and rebuilds it from an allow-list, so **every child gets a positively built environment** |

## Exit codes / failure contract

The functions are filters: their product is what they print. `rc_err_class` maps an **unknown** stderr
to a generic class word rather than passing it through — an unmapped message is still not printed,
because the closed set exists precisely so that a new (possibly credential-bearing) message cannot
slip out as "unclassified".

## Why a class word instead of a truncated message

Truncating stderr still leaks: a token can appear in the first 40 characters, and a URL with userinfo
is exactly that shape. A closed vocabulary makes the output **inspectable and comparable** — a CI log
can say `rejected-non-fast-forward` and be both honest and safe.

## Edge cases

- The closed set must be extended **deliberately**. Adding a passthrough branch "just for debugging"
  reopens the channel the census was written to close.
- `rc_env_clean` rebuilds the environment positively, so a variable nobody allow-listed is absent, not
  empty. Code that relied on an inherited `HOME` or `PATH` will notice — that is the intended outcome,
  and the allow-list is where such a dependency is declared.
- `rc_url_has_userinfo` is used to *refuse or redact*, not to sanitise in place: silently stripping
  userinfo from a URL makes the command fail with `url-invalid` instead of `auth-failed`, which sends
  the operator looking in the wrong place.
- Sourcing order matters (`rc_env_lockdown` before any child), so a script that sources this late has
  already leaked.

## Internal behaviour

Pattern-match the incoming text against the closed vocabulary → print the class word → the caller
prints the word and never the original. The environment helpers build a minimal environment from an
allow-list and then `exec` the script again.

## Related scripts

- [`tag_and_release`](tag_and_release.md) — the primary consumer (network commands).
- [`land_vehicle`](land_vehicle.md) — opens with `set +x +v` for the same class of leak.
- [`pr_landing_check`](pr_landing_check.md) — sources the same library family.
- §11.4.10 — the credentials rule the whole file implements.

## Last verified date

2026-12-05 — header redesign history, the function list and the closed-set rationale read at this
revision. Not executed.
