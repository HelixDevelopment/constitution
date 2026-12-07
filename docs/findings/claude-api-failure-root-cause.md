# Claude API failure — root cause: no slot is published, so every route returns 401

**Revision:** 1
**Last modified:** 2026-12-07T18:21:49Z

| Field | Value |
|---|---|
| **Revision** | 1 |
| **Last modified** | 2026-12-08T00:00:00Z |
| **Status** | active — BLOCKER for Stream 2 |

## Symptom

Operator: "We have tried to use Claude model(s) and API is failing!"

## Measured chain

| Step | Result |
|---|---|
| OAuth token | **VALID** — expires 2026-12-07 23:41, 4h remaining at test time. Not an expiry problem. |
| Provider entry | `api: anthropic-messages`, `baseUrl: http://127.0.0.1:41977/anthropic`, `apiKey` len 35 (`sk-ant-o…`) |
| Proxy listening | **YES** — `127.0.0.1:41977`, owned by pi pid 2070867 (this session's parent) |
| Request to the proxy | **HTTP 401 in 0.015 s** |
| Proxy's error body | `{"error":{"message":"this route serves published slots only"}}` |
| Published slots | **0** — `/anthropic/v1/messages` and `/anthropic/v1/models` both 401 |

**The failure is not credentials, not network, not models.** Every Claude model resolves through a local
loopback proxy that serves **published slots**, and **no slot has been published.**

## The important implication for the operator's FIRST question

"Is Claude Sonnet now active?" — **No.** `claude-sonnet-4-6` and `claude-sonnet-4-5` are both present in
the provider's model list, but selecting either produces the same 401, because model selection never
reaches Anthropic: it reaches a proxy with nothing to serve.

## Why zero slots are published

This session established earlier that `pi-multi-account` registers a credential slot **at `/login` time
through its picker**. The picker never rendered a numbered slot on Pi 1.8.0, so the three logins performed
so far each **overwrote** `anthropic` rather than creating `anthropic-account-2..5` — verified by identity
hash changing (`68ae111d` → `8ac648ff`) with the slot count stuck at 1.

A pool with one slot that is then overwritten is indistinguishable, to the proxy, from a pool that was
never configured. Hence: nothing published, 401 on every route.

## What must happen

1. **Logins that actually create slots.** Capture-after (`/msub capture claude-N`) preserves a credential
   once obtained, but it does not make the proxy publish it — publication is the login's job.
2. **Then confirm publication**, not just credential presence: a request through
   `127.0.0.1:41977/anthropic/v1/messages` must stop returning `serves published slots only`.
3. Select `claude-sonnet-4-6` only AFTER step 2 passes.

## What this is NOT

Not an Anthropic outage, not a billing problem, not a model-availability problem, and not an expired token.
Those were the four plausible causes and each is excluded by the measurements above.

## Honest boundary

Measured: token validity, provider wiring, listener presence, the 401 and its body, and that both message
and models routes 401. **Not** measured: the proxy's internal publication logic — that would require
reading `pi-multi-account`'s server implementation rather than its client side.
