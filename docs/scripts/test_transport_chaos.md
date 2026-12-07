# `test_transport_chaos.py` — the transport error-identity chaos suite

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T00:10:40Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases covered](#edge-cases-covered)
- [Internal behaviour](#internal-behaviour)
- [Honest limits](#honest-limits)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

Proves the error-handling contract of `scripts/issue_sync/adapters/base.py` against a **real loopback TLS stub
server** and the **real `urllib` stack**. There is no fake opener and no mocked socket, so a branch cannot pass
because the stub always answers the happy path.

What is proved: `non_https_refused` with no request at all, `redirect_refused` with the redirect never followed,
retry on 429 (always) and on 403 **only** when `Retry-After` allows it, `network_ambiguous_write` on a POST whose
send state is unknown **with no retry**, `malformed_body` on a 2xx that is not JSON **with no retry**, the bounded
retry budget ending in the distinct `rate_limited` identity, and 5xx returned as a status rather than retried.

## Prerequisites

Python 3 (standard library only) and the `openssl` binary, which generates the stub's self-signed certificate.
Without `openssl` the module reports **SKIP**, never PASS. No network beyond loopback, no real credential.

## Usage examples

```bash
python3 scripts/issue_sync/tests/test_transport_chaos.py          # one run
python3 scripts/issue_sync/tests/test_transport_chaos.py -v       # per-case names
bash scripts/run_full_suite.sh --only 'test_transport_chaos'      # through the suite
```

## Edge cases covered

Connection refused, timeout mid-request, connection closed mid-request, a truncated body (a declared
`Content-Length` the server never satisfies), a garbage status line that is not HTTP at all, 3xx including a
redirect loop, 429 with and without `Retry-After`, 403 with and without it, and 502. Every negative case asserts the
exact `AdapterError.code` **and** that no retry happened where a retry would be wrong (`hits == 1`).

## Internal behaviour

Each test declares a per-hit "plan"; the handler answers the step belonging to that hit, so a retry is visible as a
second hit. `SSL_CERT_FILE` points at the generated certificate for this process only and verification stays ON (a
`CERT_NONE` leg would prove nothing about the token's path). The retry policy's sleeps are injected and recorded, so
`Retry-After` handling is asserted without waiting. `test_token_needle_is_live_on_the_https_path` is the control
needle (§11.4.273): it proves the header assertion can see the token on a request that really goes out.

## Honest limits

GATE-LOGIC evidence (§11.4.289(C)(2)): it proves what this package decides given a reply, never that a live provider
answers. TLS trust is exercised through a self-signed CA, not a public CA. Wall-clock bounds are avoided except where
a timeout is the stimulus itself.

## Related scripts

`scripts/issue_sync/tests/test_transport_chaos_mutation.py` (paired §1.1 mutations), `docs/scripts/base.md`,
`docs/scripts/test_adapters.md`.

## Last verified date

2026-12-05 — 19 cases green against `base.py` on branch `feat/con-643-fallback-error-proof`.
