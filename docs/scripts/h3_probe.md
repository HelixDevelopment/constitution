# `scripts/net/h3_probe.py`

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T00:34:24Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Arguments](#arguments)
- [Outputs and exit codes](#outputs-and-exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Measures whether an endpoint **really serves HTTP/3** — a real QUIC handshake
with ALPN `h3` plus a real HTTP/3 request — rather than whether it advertises h3.

## Overview

CON-646. `alt-svc: h3=":443"` is an advertisement. It is emitted by CDN edges
whose UDP/443 may be blocked, rate-limited or blackholed from the client's
network, so a matrix built on the header alone will claim HTTP/3 support for a
client that cannot use it. This probe performs the handshake, so the answer is a
measured fact.

It needs a QUIC-capable client. This fleet's `curl` has no `HTTP3` feature
(OpenSSL-only build), so curl cannot answer the question at all; the available
stack is `aioquic`. **When aioquic is missing the probe exits 3 `UNMEASURED` and
names the package — it never reports an inability to connect as "no HTTP/3
support"**, because a blind instrument's silence and a clean negative are
different facts.

## Prerequisites

- `python3` ≥ 3.9 and `aioquic` (`pip install aioquic`).
- Outbound UDP/443 to the target (QUIC is UDP).

## Usage examples

```bash
pip install aioquic

python3 scripts/net/h3_probe.py api.typesafe.ai /v1/systemone
python3 scripts/net/h3_probe.py --runs 5 --timeout 15 openrouter.ai /api/v1/models
python3 scripts/net/h3_probe.py --json api.github.com / | grep summary
python3 scripts/net/h3_probe.py --insecure 127.0.0.1:8095 /   # self-signed local gateway
```

## Arguments

- `target` — `host[:port]`, port defaults to 443 (UDP).
- `path` — request path, default `/`.
- `--runs N` — repetitions, default 1; use ≥ 5 for a median.
- `--timeout S` — per-attempt budget, default 15, applied to **handshake and
  request together**.
- `--json` — one JSON object per run, then a `{"summary": …}` line.
- `--insecure` — skip certificate verification (self-signed local gateways only).

## Outputs and exit codes

- `0` — h3 usable (handshake + response succeeded).
- `1` — h3 unusable.
- `2` — usage error.
- `3` — **UNMEASURED**: no QUIC client library present.

## Edge cases

- **The timeout bounds the handshake, not just the response.** Bounding only the
  response wait lets a blackholed UDP path consume the library's internal
  retransmit budget (~60 s per run, measured). This was a real defect during
  development and it produced a *false negative on every endpoint* — the failure
  mode where a broken instrument's silence reads as a clean result.
- **`connect()` is an async context manager**, not an awaitable. Wrapping it in
  `asyncio.wait_for` raises `TypeError` instead of timing out; the probe wraps
  the whole exchange coroutine instead.
- A target that refuses QUIC but answers TCP will time out here — that is the
  correct answer to the question this probe asks.

## Internal behaviour

One UDP flow per run. `QuicConfiguration` with `alpn_protocols=H3_ALPN`, a single
HTTP/3 GET on a fresh stream, status/headers/byte-count captured from
`HeadersReceived` / `DataReceived` events. Nothing is written to disk; the caller
(`capability_matrix.sh`) decides how to persist the records.

## Related scripts

- `scripts/net/capability_matrix.sh` — drives this probe per endpoint.
- `tests/net/test_capability_matrix.sh` — includes the "advertised h3 with no
  QUIC behind it" case that proves the detector can tell the two apart.

## Last verified

2026-12-04 — `aioquic 1.9.2`; `api.typesafe.ai` 5/5 usable (`ALPN=h3`, 405),
`openrouter.ai` 5/5 usable (`ALPN=h3`, 200); `api.github.com`, `gitlab.com`
correctly unusable.
