# scripts/net — transport capability component (HTTP/3, Brotli, Zstandard)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-27 |
| Last modified | 2026-12-27T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Entry points](#entry-points)
- [Usage](#usage)
- [Inputs and outputs](#inputs-and-outputs)
- [Tests](#tests)
- [Honest limits](#honest-limits)
- [Related guides](#related-guides)

## Overview

`scripts/net/` supports CON-646: use HTTP/3 and Brotli only where an endpoint really supports them, and never
let a missing optimisation break a request (§11.4.291, §11.4.289). It has a measuring side, which produces
evidence per endpoint, and a client side, which decides what is safe to advertise.

## Entry points

| File | Role |
| --- | --- |
| `capability_matrix.sh` | probes each endpoint and prints a matrix ([guide](capability_matrix.md)) |
| `h3_probe.py` | a real QUIC handshake with ALPN `h3` and a real HTTP/3 request ([guide](h3_probe.md)) |
| `lib_encoding.sh` | sourced POSIX-sh library: coding and HTTP/3 selection and a degrading fetch ([guide](lib_encoding.md)) |
| `py_encoding.py` | the Python twin: `accept_encoding()` and `decode_body()` ([guide](py_encoding.md)) |

## Usage

```bash
scripts/net/capability_matrix.sh [url[|path]]...            # or ENDPOINTS_FILE=..., EVIDENCE_DIR=..., RUNS=5
python3 scripts/net/h3_probe.py HOST[:PORT] [PATH] [--runs N] [--timeout S] [--json] [--insecure]
. scripts/net/lib_encoding.sh; helix_accept_encoding; helix_h3_flags; helix_fetch <url> [curl args...]
```

Other environment variables of `capability_matrix.sh`: `TIMEOUT_S` (per-request seconds, default 20),
`HELIX_CURL` (curl binary), `H3_PYTHONPATH` (a PYTHONPATH holding `aioquic` for the QUIC probe) and
`H3_PROBE_ALL=1` (probe HTTP/3 even when `alt-svc` does not advertise it). Quote a `url|path` argument in a
shell, since `|` is a pipe.

`lib_encoding.sh` also exposes `helix_curl_features`, `helix_curl_has`, `helix_h3_available` and
`helix_fetch_report`. `HELIX_ENC_DISABLE` suppresses codings; `HELIX_H3_MODE` is `auto`, `off` or `force`.

## Inputs and outputs

- The matrix prints a human table plus one `MATRIX|...` line per endpoint and can write raw transcripts to
  `$EVIDENCE_DIR`. It exits 0 when a matrix was produced even if cells are negative, 2 on a usage or setup
  error. Requests are unauthenticated GETs; response header lines matching its redaction pattern
  (`set-cookie`, `authorization`, `x-auth-token`, `x-api-key`, `proxy-authorization`, `cookie`) are removed,
  not masked, before anything is written.
- `h3_probe.py` exits 0 h3 usable, 1 unusable, 2 usage error, 3 UNMEASURED when `aioquic` is absent.
- `py_encoding.decode_body` raises `CodingError` on any decode failure, so a corrupt compressed body is never
  mistaken for malformed JSON.

## Tests

Under `tests/net/`: `test_lib_encoding.sh`, `test_capability_matrix.sh`, `test_py_encoding.py` and the helper
`stub_servers.py`. The stub servers are fixture servers for these unit-class tests and are not evidence about
any real endpoint (§11.4.289(C)).

## Honest limits

- An `alt-svc` header is only an advertisement; a usable HTTP/3 path needs the QUIC probe, which needs
  `aioquic` (the system `curl` may lack HTTP/3). Without it the column is UNMEASURED, not "no".
- The measured percentages quoted in the script headers come from a 2026-12-04 run; this guide did not repeat
  them.
- Brotli decoding in Python needs the `brotli` or `brotlicffi` module; without it `br` is not advertised.

## Related guides

- [capability_matrix](capability_matrix.md), [h3_probe](h3_probe.md), [lib_encoding](lib_encoding.md),
  [py_encoding](py_encoding.md), [Script guides index](README.md)
