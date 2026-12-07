# jev-probe — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T08:12:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Security contract (the sharp edge)](#security-contract-the-sharp-edge)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/jev/jev-probe.sh` (57 lines).
Tests: `tests/jev/` (gate-logic); consumed by gate `CM-JEV-DETECTION` as `JEV_PROBE_CMD`.

## Overview

A replayable reachability probe for one decision endpoint: `jev-probe.sh <endpoint-id> <url>`. It
exists so a detection record's "this endpoint works" claim is a measurement that can be re-run, not
a value someone typed.

## Prerequisites

- `bash`, `curl`. `curl` absent ⇒ exit `2` (cannot determine), never a pass.
- For a keyed hosted endpoint: the key variable named by that provider's pin, resolvable by
  [`lib_keys`](lib_keys.md).

## Usage

```sh
jev-probe.sh <endpoint-id> <url>
```

Path probed: `<url>/healthz` for local `llmctl` endpoints, `<url>` itself otherwise.

## Exit codes / failure contract

| Code | Meaning |
| --- | --- |
| `0` | the endpoint **answered an HTTP request** |
| `1` | no answer (refused, timeout, TLS failure), or a **non-2xx answer from a keyed** hosted endpoint |
| `2` | cannot determine — `curl` absent, key send refused, or a URL that is neither loopback (anchored parse) nor a provider pin |

The 2026-11-12 S3 rule is the load-bearing one: for a **keyed hosted** endpoint only a **2xx** answer
counts. A 401/402/403/429 proves the server exists but **not** that it serves decisions, so it exits
`1` exactly like no answer. An **unkeyed local** probe still counts any status: a local gateway
answering 404 is a live gateway.

Exit `2` is never a pass (§11.4.279(G)). "Cannot determine" is reported as such so the caller can
record `usable=unknown` rather than either `true` or `false`.

## Security contract (the sharp edge)

- **A credential is sent ONLY to an https origin that matches a provider pin, and only that pin's
  own key variable.** A record that names a different endpoint cannot make this script mail a key
  somewhere else.
- **The record's `id` is not trusted.** The URL is re-parsed and re-classified; the id is metadata.
- **CA file policy:** a request that carries a **key** uses system trust or the *operator's*
  `JEV_CA_FILE` only. The detection record is untrusted input, and its `ca_file` field is honoured
  **solely** for unkeyed local `llmctl-*` probes.
- The key value is placed on a subshell-local variable and never printed, logged, or placed on a
  command line (§11.4.10).

## Edge cases

- A loopback URL is recognised by an **anchored** parse, so a hostname that merely contains
  `127.0.0.1` later in the string is not loopback.
- A pinned provider whose key variable is unset is "key send refused" ⇒ exit `2`, not `1`: the
  script cannot tell whether the endpoint is broken or merely uncredentialed.
- A TLS failure is exit `1` (no answer), not `2`: the transport was attempted and failed.

## Internal behaviour

Parse `<url>` → classify it (loopback / provider pin / neither) → decide whether a key may be sent
and which trust store to use → `curl` the health path or the URL with a bounded timeout → map the
result to `0`/`1`/`2`.

## Related scripts

- [`bootstrap`](bootstrap.md) — the wizard whose stage 3 records the probe result.
- [`lib_keys`](lib_keys.md) — key discovery by variable name inside a subshell.
- [`lib_decide`](lib_decide.md) — the shared usable-capacity classifier.
- `scripts/gates/cm_jev_detection.sh` — the gate that runs this as `JEV_PROBE_CMD`.

## Last verified date

2026-12-05 — the whole file's header contract, the 2xx rule and the CA/key scoping read at this
revision. Not executed.
