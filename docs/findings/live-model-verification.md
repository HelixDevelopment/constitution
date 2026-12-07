# LIVE model verification — Claude works, Kimi does not, and my earlier diagnosis was wrong

**Revision:** 1
**Last modified:** 2026-12-07T18:26:53Z

| Field | Value |
|---|---|
| **Revision** | 2 |
| **Last modified** | 2026-12-08T00:00:00Z |
| **Status** | active |

## CORRECTION TO THE PREVIOUS DOCUMENT

`docs/findings/claude-api-failure-root-cause.md` concluded "zero slots are published" and that the
proxy had nothing to serve. **That conclusion was wrong**, and the error was mine: I tested the proxy
with `curl` sending **no auth header at all**, so `presentedCredential()` returned undefined and admission
correctly failed with 401. The 401 was a refusal of *my unauthenticated probe*, not evidence of an
empty pool.

The proof that the route EXISTS is in the status codes: a missing slot returns **404 "unknown slot"**,
while we received **401 "serves published slots only"**. Different code, different cause.

## What actually happens

The proxy accepts exactly three fixed placeholder constants (`slot-proxy.ts:72-75`):

```
PROXY_PLACEHOLDER_KEY            = "pi-multi-account-proxy"
ANTHROPIC_PROXY_PLACEHOLDER_KEY  = "sk-ant-oat01-pi-multi-account-proxy"
PROXY_PLACEHOLDER_JWT            = [a synthetic unsigned JWT]
```

`models.json` already holds `ANTHROPIC_PROXY_PLACEHOLDER_KEY` **exactly** — verified by string equality
(len 35, identical). It is not a leaked real token; it is the published placeholder, byte for byte.

## LIVE PROOF — Claude

| Call | Result |
|---|---|
| `POST /anthropic/v1/messages` with **no** auth | 401 — my invalid probe |
| with `x-api-key: <placeholder>`, empty body | **400 "model: Field required"** + real `request_id` → **reached Anthropic** |
| `claude-sonnet-4-6`, 24 tokens | **429 rate_limit_error** + `request_id` → real limit, not misconfiguration |
| **`claude-haiku-4-5`, 3 consecutive runs** | **HTTP 200, text `OK` all 3** → **deterministic PASS (§11.4.50)** |

**Claude is functional and can be used now.** `claude-haiku-4-5` answers reliably. `claude-sonnet-4-6`
is rate-limited on the current subscription — which is precisely the condition the pool exists to survive,
and why the remaining four subscriptions matter.

## LIVE PROOF — Kimi

| Check | Result |
|---|---|
| `auth.json` has `kimi-coding` | yes, `type=oauth`, access present |
| `models.json` has a kimi provider | **NO — unprovisioned** |
| `POST :41977/kimi-coding/v1/messages` | **404** |
| `POST :38917/kimi-coding/v1/messages` | **404** |

**Kimi is authenticated but not provisioned.** The credential exists; no provider entry and no proxy
route exist for it, so no Kimi model can be selected or reached. That is a different defect from Claude's
and needs provisioning, not a login.

## Answering the operator's question precisely

- **Claude: YES.** Switch to `claude-haiku-4-5` now — verified live, 3/3 deterministic.
- **Kimi: NO.** Not until `kimi-coding` is provisioned into `models.json` with a route.

## Honest boundary

Measured: placeholder equality, both status-code families, a real text response from haiku, the 429 from
sonnet, the 404s for kimi, and the absence of a kimi provider entry. **Not** measured: whether
`/multi-account rediscover` alone provisions kimi, or whether the missing route requires an explicit
provider registration.
