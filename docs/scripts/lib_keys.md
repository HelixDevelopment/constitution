# lib_keys — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T08:22:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Keys-file precedence](#keys-file-precedence)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/jev/lib_keys.sh` (183 lines).
Tests: `tests/jev/`; shared by [`bootstrap`](bootstrap.md), [`jev-probe`](jev-probe.md) and gate
`CM-JEV-DETECTION` "so all three classify a key the same way".

## Overview

Hosted-key discovery helpers. The one rule that governs the whole file (header lines 5-8):

> A key is only ever read **BY VARIABLE NAME inside a subshell**: first the process environment, then
> the operator's keys file. The **VALUE** is classified (or sent to `curl` on STDIN) inside that
> subshell and is never printed, logged, stored or placed on a command line.

That is the §11.4.10 credentials rule implemented as a structural property rather than a promise:
there is no code path outside a subshell that holds the value.

## Keys-file precedence

1. `JEV_API_KEYS_FILE`
2. `CMA_KEYS_FILE` (the claude_toolkit name)
3. `$HOME/api_keys.sh`

Documented in `docs/jev/bootstrap-reference.md`.

## Prerequisites

- `bash`, `curl` (for the send path), `jq` where the caller parses.
- A readable keys file for the operator-key path. A missing file is not an error — it means no key.

## Usage

```sh
. scripts/jev/lib_keys.sh
jev_keys_file                       # prints the resolved keys-file path
```

## Exit codes / failure contract

The helpers report classification; the caller decides. The important contract is the **tri-state**
treatment of a key, which the bootstrap and the gate both encode:

| State | Meaning |
| --- | --- |
| present and non-placeholder | usable — a request may be sent |
| present but a placeholder | **absent** for every purpose (no request) |
| absent / file unreadable | absent — a reasoned-empty record, never a skip and never a pass |

A placeholder must never be treated as "a key is configured but broken": that turns an honest empty
record into a failure the operator cannot see the cause of.

## Edge cases

- A keys file readable by group/others is a permission warning surfaced by the consumer (the
  bootstrap records `kperm`), not a refusal here — the library does not police the operator's
  filesystem, it classifies what it finds.
- `jev_url_host_class` (sourced lazily by [`lib_decide`](lib_decide.md)) classifies a URL's host;
  an unanchored substring test is the defect this avoids, because `evil-127.0.0.1.example` is not
  loopback.
- The value is sent to `curl` on **stdin** so it never appears in `argv`; anything that copies it to
  an argument list breaks the guarantee for every process on the host.

## Internal behaviour

Resolve the keys file by precedence → in a subshell, read the named variable from the environment
then from the file → classify (present / placeholder / absent) → return the classification. The
value never leaves the subshell.

## Related scripts

- [`lib_decide`](lib_decide.md) — consumes `jev_url_host_class`.
- [`jev-probe`](jev-probe.md) — sends a key only to a pinned https origin.
- [`bootstrap`](bootstrap.md) — records key presence and permission warnings.

## Last verified date

2026-12-05 — header rule, precedence list and the tri-state treatment read at this revision. Not
executed.
