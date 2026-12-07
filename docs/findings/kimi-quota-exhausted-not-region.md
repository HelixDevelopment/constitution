# Kimi: the region was never the problem — the subscription has hit its weekly limit

**Revision:** 1
**Last modified:** 2026-12-07T18:40:37Z

| Field | Value |
|---|---|
| **Revision** | 1 |
| **Last modified** | 2026-12-08T00:00:00Z |
| **Status** | active — decisive, replaces the region hypothesis |

## What the operator did

Logged in through the `kimi.ai` website and authorised the device code.

## Measured immediately after

| Check | Result |
|---|---|
| `auth.json kimi-coding expires` | **2026-12-07 19:54 — VALID** (fresh) |
| access + refresh present | yes / yes |
| `https://api.kimi.ai/coding/v1/messages` | **HTTP 429** `exceeded_current_quota_error` |
| `https://api.kimi.com/coding/v1/messages` | **HTTP 429** `exceeded_current_quota_error` |

## Two hypotheses settled at once

**1. THE REGION WAS NEVER THE CAUSE.** The same fresh token returns **byte-identical 429 bodies** from
`kimi.ai` and `kimi.com`. If the mainland host rejected a global subscription token we would see 401 there
and 429 here. We see 429 on both. The hardcoded `KIMI_BASE_URL` (`index.ts:3099`) is therefore a latent
defect worth fixing upstream — it just did not cause this failure, and I said earlier I could not separate
the two causes with a dead token. Now it is separated: **not the region.**

**2. THE LOGIN SUCCEEDED.** The token is valid and authorised. The device-flow completion worked.

## The actual blocker — verbatim from Kimi

```json
{"error": {"type": "exceeded_current_quota_error",
  "message": "You've reached your weekly (7-day) usage limit. Your quota will reset when the current
              7-day window ends. To continue now, purchase extra usage or upgrade your plan:
              https://www.kimi.com/settings/subscription?tab=quota"}}
```

**This subscription has consumed its weekly quota.** Nothing is misconfigured. The credential is good; the
allowance is spent.

## This is precisely what the pool exists for

The operator has **two** Kimi subscriptions. One is now logged in and quota-exhausted. The second is a
**fresh weekly allowance** — logging it in is the fix, and it is the exact scenario the multi-account pool
was built for.

Same shape as Claude: one subscription logged in, Opus/Sonnet tiers at their limit, `haiku` still answering
because it draws separate capacity.

## Next action

```
/login  →  Kimi For Coding     (Allegretto subscription #2)
/msub capture kimi-2 --label allegretto-b
```

Then verify against `https://api.kimi.ai/coding` — a 200 there proves the second subscription carries fresh
quota and that Kimi is fully usable.

## Honest boundary

Measured: fresh token validity, identical 429 bodies on both hosts, the verbatim quota message. **Not**
measured: the exact reset timestamp — the body says "when the current 7-day window ends" without a date, and
inventing one would be a guess.
