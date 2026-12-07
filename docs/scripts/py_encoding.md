# `scripts/net/py_encoding.py`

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
- [API](#api)
- [Environment](#environment)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Content-coding negotiation for the Python HTTP clients. Advertises a coding only
when the decoder is present, and decodes before the JSON parse.

## Overview

CON-646. `scripts/issue_sync/adapters/base.py` is the single HTTPS transport
shared by all five git-provider adapters, and it is built on `urllib`, which
sends **no `Accept-Encoding` header and decodes nothing**. Every issue list was
therefore downloaded as raw identity bytes. Measured 2026-12-04: GitLab's project
list is 123,932 B identity → **14,432 B** when `br` is honoured; GitHub events are
137,420 B → **30,089 B** with gzip.

This module exists as a separate tested unit rather than an inline header string
because advertising a coding has two sharp edges:

- **Advertise only what you can decode.** Advertising `br` with no brotli module
  turns every 200 into an exception, or worse, into a JSON parse error on
  compressed bytes — an outage caused by an optimisation (§11.4.291).
- **Fail loudly on an unreadable body.** A body that could not be decompressed
  proves nothing about whether the server acted. It must never surface as
  "malformed body", which a caller may read as a completed write and therefore
  must not retry (§11.4.253).

## Prerequisites

- `python3` ≥ 3.9 (stdlib `gzip`, `zlib`).
- Optional: `brotli` (or `brotlicffi`) for `br`; `zstandard` for `zstd`.
  Absent decoders simply do not get advertised.

## Usage examples

```python
from scripts.net.py_encoding import accept_encoding, decode_body, CodingError

headers = {}
value = accept_encoding()          # e.g. "br, gzip"; "" means send no header
if value:
    headers["Accept-Encoding"] = value

try:
    body = decode_body(raw, response.headers.get("Content-Encoding"))
except CodingError as exc:
    ...                            # unreadable body: NOT a malformed JSON body
```

## API

- `accept_encoding() -> str` — preference order `br, zstd, gzip`, filtered to
  decodable and not-suppressed codings. Returns `""` when nothing is available;
  the caller must then omit the header entirely (an empty `Accept-Encoding` is
  invalid and some servers reject the request).
- `decode_body(raw, content_encoding) -> bytes` — decodes `identity`, `gzip`,
  `x-gzip`, `deflate`, `br`, `zstd`, and comma-chained values (applied left to
  right). Raises `CodingError` on an unknown coding or any decode failure.
- `decoder_available(coding) -> bool`.
- `CodingError` — deliberately **not** a `ValueError` subclass, so callers can
  distinguish "the body was not JSON" from "we could not read the body".

## Environment

| variable | default | meaning |
| --- | --- | --- |
| `HELIX_ENC_DISABLE` | unset | space-separated codings to suppress, read at call time |

## Edge cases

- `HELIX_ENC_DISABLE="br zstd gzip"` → `""` (identity).
- A corrupt gzip body raises `CodingError`, never a `JSONDecodeError`.
- An unknown coding raises rather than passing bytes through — passing compressed
  bytes to `json.loads` produces a "malformed body" that hides the real cause.
- `deflate` is tried both zlib-wrapped and raw.

## Related scripts

- `scripts/net/lib_encoding.sh` — the shell twin.
- `scripts/issue_sync/adapters/base.py` — the transport that calls this.
- `tests/net/test_py_encoding.py` — 14 unit assertions.

## Last verified

2026-12-04 — `tests/net/test_py_encoding.py` 14/14, identical across 3 runs;
live loopback proof 65,560 B identity → 66 B over `br`, decoded intact.
