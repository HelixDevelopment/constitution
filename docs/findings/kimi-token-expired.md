# Kimi is unusable because its stored token EXPIRED 50 days ago

**Revision:** 1
**Last modified:** 2026-12-07T18:35:14Z

| Field | Value |
|---|---|
| **Revision** | 1 |
| **Last modified** | 2026-12-08T00:00:00Z |
| **Status** | active — BLOCKER for Stream 2, Kimi half |

## Measured

| Fact | Value |
|---|---|
| `auth.json kimi-coding` fields | `type, access, expires, refresh` |
| `expires` | **2026-10-18 19:56** |
| now | **2026-12-07 19:35** |
| Status | **EXPIRED — 50 days ago** |
| Live API call to `https://api.kimi.com/coding/v1/messages` | **HTTP 401** |
| Error body | `The API Key appears to be invalid or may have expired` |
| Refresh token present | yes |

## What I got wrong first, and the correction

I reported Kimi as "authenticated but unprovisioned" because `models.json` had no kimi entry and the
proxy 404'd on `/kimi-coding/...`. **That was the wrong frame.**

Kimi does not need the proxy at all with a single account. The built-in `pi-ai` catalog
(`providers/data/kimi-coding.json`) declares four models, all with `api: anthropic-messages` — the SAME
api type as Claude — pointing **directly** at `https://api.kimi.com/coding`:

```
k3, k3-256k, kimi-for-coding, kimi-for-coding-highspeed
```

So the absence from `models.json` is normal, and the proxy 404 was a route that correctly does not exist.
The real defect is one layer down: **the credential is dead.**

## Consequence

**No Kimi model can work until the operator re-logs in.** The refresh token is present but the provider
returned `invalid_authentication_error`, not an expiry-specific refusal, so a silent refresh did not
recover it — consistent with a refresh token that has itself aged out.

## What unblocks it

A fresh Kimi OAuth login in Pi (`/login` → Kimi For Coding), with the browser Google account for one
Allegretto subscription. Then `/msub capture kimi-1 --label allegretto-a`, and repeat for the second.

**This is browser-only. No agent can do it.**

## Honest boundary

Measured: the expiry timestamp, the live 401 and its body, the presence of a refresh token, and the
built-in catalog's four model ids with their api type and baseUrl. **Not** measured: whether Pi would
attempt a refresh on next use and succeed — the direct API call took the raw token without Pi's refresh
path, so Pi may still recover it. That uncertainty is why the test above is reported as "the token as
stored is rejected", not "Kimi is permanently broken".
