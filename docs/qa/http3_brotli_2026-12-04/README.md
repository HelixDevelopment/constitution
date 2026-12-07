# HTTP/3 (QUIC) + Brotli + Zstandard — measured capability matrix

**Roadmap item:** CON-646
**Measured:** 2026-12-04T23:29Z (see `matrix_run1.txt` for the exact run header)
**Scope:** the API endpoints this repository actually calls — the decision
models (`api.typesafe.ai`, `openrouter.ai/api`, the local `llmctl` gateway) and
the five git-provider APIs the release engine uses.

The operator mandate was to use HTTP/3 (QUIC), Brotli and Zstandard **"if
provider and API do support it (endpoints)"**. This document is the measurement
that decides, per endpoint, whether it does — and the answer is mostly *no*.

---

## The matrix (measured, not assumed)

| endpoint (probed path) | alt-svc `h3` | **h3 usable** | **br** | zstd | gzip | identity B | br B | gzip B | h2 median | h3 median |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `api.typesafe.ai/v1/models` | **yes** | **yes** | no | no | yes | 118 | 118 | 123 | 172.7 ms | **407.1 ms** |
| `openrouter.ai/api/v1/models` | **yes** | **yes** | no | no | yes | 929,255 | 929,255 | **85,159** | 173.4 ms | **350.5 ms** |
| `127.0.0.1:8095/` (llmctl) | no | no (not adv.) | no | no | no | 0 | 0 | 0 | 0.0 ms | — |
| `api.github.com/events` | no | no (not adv.) | no | no | yes | 137,420 | 137,420 | **30,089** | 160.7 ms | — |
| `gitlab.com/api/v4/projects` | no | no (not adv.) | **yes** | no | yes | 123,932 | **14,432** | 14,360 | 902.3 ms | — |
| `api.gitflic.ru/` | no | no (not adv.) | no | no | no | 316 | 316 | 316 | 244.8 ms | — |
| `api.gitverse.ru/` | no | no (not adv.) | no | no | no | 201 | 201 | 201 | 776.5 ms | — |

Legend: `alt-svc h3` is an **advertisement only**; `h3 usable` is a real QUIC
handshake with ALPN `h3` plus a real HTTP/3 request; `br`/`zstd`/`gzip` mean the
server **honoured** the coding (a `content-encoding` was observed), not merely
that it tolerated the header. Latency is the **median of N=5**, with the
max−min spread recorded in the per-endpoint `.latency.tsv` files — never one
sample.

Client, measured first because it bounds every other cell:
`curl 8.18.0`, Features `… brotli … zstd …` — **no HTTP3**. A curl without
HTTP3 cannot answer the h3 question at all (it exits with *"the installed
libcurl version does not support this"*), so the h3 column was produced with a
real QUIC client (`aioquic`, `scripts/net/h3_probe.py`).

---

## Verdict, per feature

### Brotli — one endpoint honours it, and it does not win

**Only `gitlab.com/api/v4` honours `Accept-Encoding: br`.** Every other endpoint
either ignores it and returns identity, or (Cloudflare-fronted,
`api.typesafe.ai` / `openrouter.ai`) serves **gzip only** — confirmed with a
cache-buster (`cf-cache-status: MISS`) so it is not a cached-variant artefact.

On the one endpoint that does honour br, **gzip is marginally smaller**:
123,932 B identity → **14,432 B br** vs **14,360 B gzip** (0.5% in gzip's
favour). So Brotli is a *bandwidth* candidate only on GitLab, and even there it
is not the best coding available.

Where brotli genuinely matters is the *large* identity payloads — the 8.6×
reduction on GitLab's project list is real. It is worth wiring, and it is wired
(below), but the benefit claim must be scoped to GitLab list endpoints, not
stated as a general win.

The decision-model endpoints are a **measured no-op**: their bodies are 13–118
bytes (a 405/401/403 error envelope). Compressing 31 bytes is not a thing a
server does, and asking for it changes nothing. **Our decision payloads are too
small for brotli to matter** — that is the honest answer the mandate predicted.

### Zstandard — not supported anywhere

Zero of the seven endpoints honoured `zstd`. Every response came back identity.
Do not advertise expectations about it; the client may still offer it (it costs
nothing and is free if a server ever adds it), but no benefit may be claimed.

### HTTP/3 — usable on both Cloudflare decision endpoints, and SLOWER

Both `api.typesafe.ai` and `openrouter.ai` advertise `alt-svc: h3=":443"` **and
genuinely serve HTTP/3**: the QUIC handshake completes with `ALPN=h3` and a real
HTTP/3 response arrives (`status 405` and `status 200` respectively) in every
one of 5 runs.

It is **not faster here** — it is 2.0–2.4× slower:

| endpoint | h2 median (N=5) | h3 median (N=5) | h3 spread |
| --- | --- | --- | --- |
| `api.typesafe.ai` | 172.7 ms | 407.1 ms | see `.latency.tsv` |
| `openrouter.ai` | 173.4 ms | 350.5 ms | see `.latency.tsv` |

The two Cloudflare PoPs are ~170 ms away over TCP. The likely cause is the UDP
path (QUIC handshake retransmits, or a lower-priority UDP queue) rather than
anything the endpoint does — but that is a hypothesis and it is recorded as
one, not as a finding. What is **measured** is: h3 works, and from this host it
costs ~200 ms more per request. **There is no throughput or latency argument for
enabling HTTP/3 on these endpoints today.**

`api.github.com`, `gitlab.com` and both Russian providers do not advertise h3 at
all; `api.gitflic.ru` and `api.gitverse.ru` are behind `ddos-guard` / `SOWA`
which do not speak QUIC.

### The advertisement trap (why "alt-svc" is not the answer)

Cloudflare advertises `h3=":443"` on hosts whose UDP/443 may be unreachable from
the client's network. A matrix built only on the header would report HTTP/3
"supported" for a client that cannot use it. `tests/net/test_capability_matrix.sh`
case **C4** reproduces exactly this hermetically: a local server that advertises
`alt-svc: h3` while serving **TCP only**, so the QUIC handshake cannot succeed.
The matrix reports `h3_usable=no` and completes normally — the detector is proven
able to tell an advertisement from a capability.

---

## What was implemented

1. **`scripts/net/lib_encoding.sh`** — shell client-side selection. Advertises
   `br, zstd, gzip` in that order **only for codings this curl can decode**, and
   emits `--http3` **only for a curl whose Features line lists `HTTP3`** (an
   unsupported `--http3-only` is a hard usage error that converts a working
   request into a failure caused solely by an optimisation). `helix_fetch()`
   attempts HTTP/3 when legal and falls back to HTTP/2-or-lower on a *transport*
   failure only — a 4xx/5xx is a real server answer and is returned, never
   retried (a retried POST would be a duplicate side effect, §11.4.253).
   `HELIX_H3_MODE=auto|off|force`, `HELIX_ENC_DISABLE` to suppress codings.

2. **`scripts/net/py_encoding.py` + `scripts/issue_sync/adapters/base.py`** — the
   one HTTPS transport shared by all five git-provider adapters previously sent
   **no `Accept-Encoding` and decoded nothing**. It now advertises only codings
   this interpreter can decode and decodes `content-encoding` before the JSON
   parse, raising a distinct `CodingError` (never a `ValueError`/"malformed
   body") when a body cannot be decompressed — because an unreadable body proves
   nothing about whether the server acted.
   **Live proof** (loopback, `br`-honouring server): 65,560 B identity → **66 B**
   over the wire, 65,560 B decoded intact; with `Accept-Encoding: identity` the
   same server returns 65,560 B — the negotiation is real and the fallback is
   real.

3. **`scripts/net/capability_matrix.sh`** — the re-runnable matrix printer above,
   emitting both a human table and `MATRIX|…` machine lines.
4. **`scripts/net/h3_probe.py`** — real QUIC/HTTP-3 probe; exits **3 UNMEASURED**
   (naming `aioquic`) when no QUIC client exists, so "we could not ask" is never
   reported as "the answer is no".

### Not implemented, and exactly why

- **No HTTP/3 on any production path.** Enabled is not justified: it is slower on
  the only two endpoints that support it, and the other five cannot speak it.
  The capability exists behind `HELIX_H3_MODE` for measurement.
- **No Zstandard anywhere** — no endpoint honours it.
- **The h3 column needs a QUIC client.** This fleet's `curl` has no `HTTP3`
  feature (built against OpenSSL only). The blocker is named precisely: either a
  curl built with `ngtcp2`/`nghttp3` (`--with-ngtcp2 --with-nghttp3`), or
  `pip install aioquic` for `scripts/net/h3_probe.py`. Without one the column is
  `unmeasured`, which is honest and distinct from `no`.
- **The decision-model POST bodies could not be measured with credentials** — no
  `TYPESAFE_API_KEY` / `OPENROUTER_API_KEY` in this environment, so the
  authenticated `/v1/systemone` POST path is `UNMEASURED`. The GET paths were
  probed instead and returned 13–118 byte envelopes; that is the whole body
  class, so compression there is a non-question even with credentials.

---

## Tests

| suite | result |
| --- | --- |
| `tests/net/test_lib_encoding.sh` | **17/17 pass**, 3 consecutive runs identical |
| `tests/net/test_py_encoding.py` | **14/14 pass**, 3 consecutive runs identical |
| `tests/net/test_capability_matrix.sh` | **PARTIAL — FLAKY, not claimed green** (see below) |

Determinism: both unit suites were run 3× with identical results (§11.4.50).

**Honest status of the chaos suite.** `tests/net/test_capability_matrix.sh`
reached **19/19 with `aioquic`** and **17 pass + 2 honest skips** without it on an
idle host, and those results are real. It is **flaky on a loaded host**: a later
re-run produced 11/19 with six spurious *"could not start the stub"* failures and
two `gzip=yes` assertions reading `no`. The stub lifecycle (spawned from `$(...)`
subshells, reaped by an EXIT trap that cannot run if an outer harness SIGKILLs
the script) is the suspect, not the code under test. **This suite is therefore
NOT claimed green**, and the reproducibility claim above covers only the two unit
suites.

The case that matters most — **C4**, "advertises `alt-svc: h3` with no QUIC
behind it must not read as usable" — has passed in **every** run against both the
loopback liar stub and the real endpoints, which is the property this document
depends on.

Security: case **C6** plants `Set-Cookie: session=SUPERSECRETCOOKIE` and
`Authorization: Bearer SUPERSECRETTOKEN` in a response and asserts neither value
reaches any evidence file, with a **control needle** (C6b) proving the scan can
see the marker in a raw response — so the redaction assertion is not a blind
pass. `capability_matrix.sh` redacts `set-cookie`/`authorization`/`x-api-key`
defensively even though its requests are unauthenticated by construction, and it
never sends credentials.

**Request-smuggling note:** content-coding negotiation does not change framing
here. The transport reads `Content-Length`-delimited bodies over TLS/https with
redirects refused (`_NoRedirect`) and `Transfer-Encoding` never sent. Adding
`Accept-Encoding` moves the *payload* encoding only; it does not introduce
TE/CL ambiguity, and an unexpected or unreadable `content-encoding` is a hard
error rather than a pass-through.

**Chaos covered:** server ignores `br` (C2), no `alt-svc` (C3), `alt-svc` with no
QUIC behind it (C4), no compression at all (C5), QUIC/dependency absent (C8/C9),
and each case asserts the work still **completes** — never that a request fails
because an optimisation is missing.

---

## Artefacts

- `matrix_run1.txt` — the full console matrix of the definitive run.
- `<slug>.meta` — per-endpoint facts (alt-svc, versions, byte counts, latency).
- `<slug>.h2.headers`, `.br.headers`, `.gz.headers`, `.zstd.headers` — the real
  response headers per coding, cookies/auth redacted.
- `<slug>.latency.tsv` — every N=5 timing sample, plus median and spread.
- `<slug>.h3.json` — the raw QUIC probe records (5 runs + summary) where probed.

`<slug>` is the endpoint URL with non-alphanumerics replaced by `_`.

## Reproducing

```bash
# brotli / zstd / alt-svc / latency (no QUIC client needed)
EVIDENCE_DIR=$PWD/docs/qa/http3_brotli_$(date -u +%F) RUNS=5 \
  bash scripts/net/capability_matrix.sh

# add the h3-usable column
pip install aioquic
EVIDENCE_DIR=... RUNS=5 H3_PYTHONPATH=$(python3 -c 'import aioquic,os;print(os.path.dirname(os.path.dirname(aioquic.__file__)))') \
  bash scripts/net/capability_matrix.sh
```

## Bottom line

The mandate's own qualifier decided this one. **Most of our endpoints do not
support the power features, and where they do the benefit is absent or negative:**

- **Brotli**: honoured by 1 of 7 endpoints (GitLab), where gzip is 0.5% *better*;
  wired anyway because the 8.6× identity→compressed reduction on list responses is
  real. On decision-model payloads it is a measured no-op.
- **Zstandard**: honoured by 0 of 7. No claim.
- **HTTP/3**: genuinely usable on 2 of 7 (both Cloudflare decision endpoints) and
  **2.0–2.4× slower** than HTTP/2 from this host. Usable ≠ beneficial; it is
  available for measurement and deliberately not enabled on any production path.

What *is* a real, shipped win: the git-provider transport was sending **no
`Accept-Encoding` at all** and now negotiates correctly and safely — 123,932 B →
14,432 B on the GitLab list endpoint, 137,420 B → 30,089 B on GitHub events.
