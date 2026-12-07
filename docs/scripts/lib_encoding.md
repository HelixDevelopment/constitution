# `scripts/net/lib_encoding.sh`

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
- [Environment](#environment)
- [Outputs and exit codes](#outputs-and-exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Shell client-side transport power features (Brotli / Zstandard / HTTP-3) that
**degrade, never fail**.

## Overview

CON-646. This library decides two things and refuses to guess either:

1. **Which content codings to advertise** — only those this `curl` can actually
   *decode*. Advertising `br` to a curl without brotli support turns every 200
   into an unreadable body: the request succeeds and the caller cannot use the
   result.
2. **Whether an HTTP/3 attempt is legal** — only when the Features line of
   `curl -V` contains `HTTP3`. Emitting `--http3` on a curl without it is a hard
   usage error (curl exits before the request: *"the installed libcurl version
   does not support this"*), which converts a working request into a failure
   caused solely by an optimisation.

`helix_fetch` then applies them with a fallback ladder.

## Prerequisites

- POSIX `sh`, `curl`. No `jq`, no Python.
- Brotli/zstd columns are meaningful only if the local curl has those features.

## Usage examples

```sh
. scripts/net/lib_encoding.sh

helix_curl_features        # one feature per line, lowercased
helix_curl_has brotli      # 0 yes / 1 no
helix_accept_encoding      # e.g. "br, zstd, gzip"
helix_h3_available         # 0 = this curl can speak HTTP/3
helix_h3_flags             # "--http3" or "" (never an illegal flag)
helix_fetch "$URL"         # degrade-to-working fetch
helix_fetch "$URL" -X POST -d '{"q":1}' -H 'Authorization: Bearer …'
helix_fetch_report "$URL"  # one-line negotiation report (debug/measurement)
```

## Environment

| variable | default | meaning |
| --- | --- | --- |
| `HELIX_CURL` | `curl` | curl binary to interrogate and use |
| `HELIX_ENC_DISABLE` | unset | space-separated codings to suppress, e.g. `"br zstd"` |
| `HELIX_H3_MODE` | `auto` | `auto` = h3 only when supported; `off` = never; `force` = always (measurement only) |

## Outputs and exit codes

Functions print one value to stdout. `helix_curl_has` / `helix_encoding_usable`
use `0`/`1`. `helix_h3_flags` returns `2` on an unknown `HELIX_H3_MODE`.
`helix_fetch` returns curl's exit code from the attempt that produced an answer.

## Edge cases

- **`HELIX_H3_MODE=auto` on a curl without HTTP/3** emits nothing and is not an
  error — that is the whole point.
- **A 4xx/5xx is not a transport failure.** `helix_fetch` returns it rather than
  retrying, because the request reached a real server; retrying a POST that was
  already processed would be a duplicate side effect (§11.4.253).
- **A QUIC/transport failure** (blocked UDP, silent drop, handshake timeout)
  falls through to HTTP/2-or-lower. Only a transport failure retries.
- **No decodable coding at all** yields `identity` so the server never sends a
  body the client cannot inflate.
- An empty stdout from `helix_curl_features` means curl is absent or printed no
  Features line: callers must treat that as *nothing is known*, not as *all
  supported*.

## Internal behaviour

Capability is read from the `Features:` line of `curl -V`, which is the only
authoritative statement of what that binary can speak. A `brotli/1.2.0` token in
the version banner means the library was **linked**; `brotli` in Features means
the transfer path can use it. The library reads Features, never the banner.

## Related scripts

- `scripts/net/py_encoding.py` — the Python twin (used by the git transport).
- `scripts/net/capability_matrix.sh` — measures the server side.
- `tests/net/test_lib_encoding.sh` — 17 unit assertions.

## Last verified

2026-12-04 — `tests/net/test_lib_encoding.sh` 17/17, identical across 3 runs.
