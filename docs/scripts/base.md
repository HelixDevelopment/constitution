# `base.py` — the adapter contract and the real HTTPS transport

**Revision:** 1
**Last modified:** 2026-12-04T22:25:00Z

## Overview

`scripts/issue_sync/adapters/base.py` defines three things:

1. **The normalised issue**: `{number, url, title, body, state: open|closed, labels: [str]}` — the one shape
   every provider adapter must return and the only shape the engine understands.
2. **The capability flags**: `can_list`, `can_create`, `can_update`, `can_close`, `can_reopen`, `can_label`,
   `not_planned`. A verb whose behaviour has **not** been proven on a live create plus read-back is `False`,
   so the leg is reported `UNCONFIRMED` rather than counted as in sync (§11.4.300(G)).
3. **`HttpTransport`**: the only place in this package that puts a token on the wire.

`Adapter.write_capabilities` declares what a provider is documented to support; those verbs are enabled
**only** when `proven=True`, which `registry.load_proven()` grants from
`config/forge/issue_sync_proven.tsv` — a row naming an evidence file that exists under the root and whose
own line records a live create and a read-back for that host.

## Caller contract

Library, no CLI, no arguments from a command line.

```python
from issue_sync.adapters.base import Adapter, HttpTransport, AdapterError

tr = HttpTransport(token, min_interval=1.0, max_retries=4, timeout=30, auth_header=None)
ad = SomeAdapter(tr, api_base="https://host/api/v1", proven=False)
info = ad.repo_info("owner", "repo")   # {'exists', 'private', 'issues_enabled'}
```

`HttpTransport.__call__(method, url, headers, body) -> (status, headers, json_or_None)`. `auth_header` lets a
provider swap the scheme — GitFlic sends `Authorization: token <t>` instead of `Bearer`.

## Edge cases

- A non-`https://` URL is refused with `non_https_refused` before any bytes move.
- A redirect is **refused** (`redirect_refused`), never followed: following it would carry the auth header to
  an origin `hosts.tsv` never authorised.
- A `POST` that fails **after** the request may have left is `network_ambiguous_write` and is never
  blind-retried — the issue may already exist. Only a provably pre-send failure
  (`ConnectionRefusedError`, `socket.gaierror`) is retried.
- A 2xx whose body is not JSON is `malformed_body` for the same reason: a write may have happened, so it is
  neither a success nor something to retry.
- `Retry-After` (delta-seconds or HTTP-date) is honoured on 429 and on a 403 that carries it, clamped to
  0..120 s; after the retries are spent the error is `rate_limited`.

## BLIND vs PASS

An `AdapterError` code is a *named* outcome; it is never a pass. The absence of an error, on its own, proves
only that this call returned 2xx — whether the verb is *supported* is decided by the capability flags, not by
a successful attempt.

## Related documents

`docs/scripts/issue_sync.md`, `docs/scripts/registry.md`, `docs/scripts/issue_sync.md` provider notes,
`Constitution.md` §11.4.300(C), §11.4.300(G), §11.4.10, §11.4.289.
