# `scripts/net/capability_matrix.sh`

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
- [Outputs](#outputs)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Measures, per endpoint, whether HTTP/3 is **usable** (not merely advertised) and
whether Brotli / Zstandard / gzip are **honoured** (not merely tolerated), with
median latency for HTTP/2 and HTTP/3. Produces a human table plus `MATRIX|…`
machine lines for diffing two runs.

## Overview

CON-646. The operator mandate was to use HTTP/3 and Brotli "if provider and API
do support it (endpoints)". This script is the measurement that settles it. It
stores nothing itself unless `EVIDENCE_DIR` is set; the raw transcripts it writes
there are the evidence, and every response header named in its redaction rule is
masked before anything reaches disk.

The one design decision worth knowing: **an advertisement is not a capability.**
`alt-svc: h3=":443"` is printed in its own column and the `h3 usable` column
comes from a real QUIC handshake performed by `scripts/net/h3_probe.py`. A host
can advertise h3 and have UDP/443 unreachable, and the matrix must not read that
as support.

## Prerequisites

- `bash`, `curl`, `awk`, `sed`.
- For a meaningful `br` column the local curl must be built with brotli
  (`curl -V | grep Features` contains `brotli`). It usually is.
- For the `h3 usable` column: a QUIC client. Either a curl whose Features line
  contains `HTTP3`, or `python3` + `aioquic` (see `h3_probe.md`). Without one the
  column reports `unmeasured` — which is **not** the same as `no`.

## Usage examples

```bash
# default endpoint set (the ones this repo actually calls)
scripts/net/capability_matrix.sh

# explicit endpoints
scripts/net/capability_matrix.sh https://api.github.com/events?per_page=100

# from a list file: "<url>|<path>" or "<url> <path>" per line, # comments ok
ENDPOINTS_FILE=/tmp/eps.txt scripts/net/capability_matrix.sh

# with evidence (this is the form that produced docs/qa/http3_brotli_2026-12-04/)
EVIDENCE_DIR=$PWD/docs/qa/http3_brotli_$(date -u +%F) RUNS=5 \
  H3_PYTHONPATH=/path/with/aioquic bash scripts/net/capability_matrix.sh

# machine-readable only
scripts/net/capability_matrix.sh | grep '^MATRIX|'
```

## Environment

| variable | default | meaning |
| --- | --- | --- |
| `ENDPOINTS_FILE` | built-in list | newline-separated endpoints |
| `EVIDENCE_DIR` | unset (no files) | where raw transcripts are written |
| `RUNS` | `5` | latency repetitions per protocol; median + spread reported |
| `TIMEOUT_S` | `20` | per-request timeout |
| `HELIX_CURL` | `curl` | curl binary to interrogate and use |
| `H3_PYTHONPATH` | unset | PYTHONPATH holding `aioquic` for the QUIC probe |
| `H3_PROBE_ALL` | `0` | `1` = probe h3 even where it is not advertised |

## Outputs

A header (client build, Features line, what it can decode, whether a QUIC probe
exists), the table, a legend, then one `MATRIX|` line per endpoint with every
measured field. Evidence files are `<slug>.meta`, `.latency.tsv`,
`.h2/.br/.gz/.zstd.headers`, `.h3.json`, where `<slug>` is the URL with
non-alphanumerics replaced by `_`.

## Exit codes

- `0` — matrix produced. A negative cell is **data**, not a failure.
- `2` — usage/setup error: curl missing, probe missing, no endpoints.

## Edge cases

- **A tiny body makes the compression columns meaningless.** A 31-byte error
  envelope is never compressed by any sane server. The default endpoint list
  therefore probes the largest *public* body on each origin, and the README
  records where that was impossible. Never conclude "no br support" from a body
  under a few hundred bytes.
- **Cached variants.** A CDN can serve a previously-cached gzip variant to a `br`
  request. Confirm with `cf-cache-status` or a cache-buster before declaring br
  unsupported.
- **Non-URL lines** are skipped with a message rather than becoming phantom rows.
- **Unadvertised h3** still gets one bounded attempt (`no(not-adv)` records the
  *basis*), because a few hosts serve h3 without advertising it.
- A loopback endpoint is probed with `-k` (self-signed TLS is normal for a local
  gateway).

## Internal behaviour

Per endpoint it issues: one advertisement probe (headers + `http_version`), four
coding probes (`identity`, `br`, `gzip`, `zstd`) comparing `content-encoding` and
`size_download`, `RUNS` timed requests for the h2 median, and `RUNS` QUIC
attempts. Latency is reported as **median and max−min spread** over N samples,
never a single reading.

## Related scripts

- `scripts/net/h3_probe.py` — the QUIC probe this drives.
- `scripts/net/lib_encoding.sh` — client-side coding/transport selection.
- `scripts/net/py_encoding.py` — the Python twin, used by the git transport.
- `tests/net/test_capability_matrix.sh` — behaviour and chaos tests.
- `docs/qa/http3_brotli_2026-12-04/` — the measured evidence this produced.

## Last verified

2026-12-04 — matrix produced for 7 endpoints; `tests/net/test_capability_matrix.sh`
19/19 with `aioquic`, 17 pass + 2 honest skips without it.
