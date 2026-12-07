# Kimi region is HARDCODED to the mainland endpoint — the operator's subscriptions are global

**Revision:** 1
**Last modified:** 2026-12-07T18:37:33Z

| Field | Value |
|---|---|
| **Revision** | 1 |
| **Last modified** | 2026-12-08T00:00:00Z |
| **Status** | active — upstream defect + applied workaround |

## Operator correction (CRITICAL, verbatim intent)

> "Our Kimi Subscriptions are all on **kimi.ai** not on **kimi.com** !!!"

## The defect

`pi-multi-account/index.ts:3099`:

```ts
const KIMI_BASE_URL = "https://api.kimi.com/coding";   // MAINLAND, hardcoded
```

Used at `:3117` (model definitions) and `:4104` (route building). **There is no env var and no config key
that overrides it** — verified by grepping every `process.env.*` and config read in the file; the only
`PI_MULTI_ACCOUNT_*` knobs are `INDEPENDENT_ROOTS` and `SLOT_PROXY_PORT`.

So every Kimi request the extension makes goes to the **mainland** host, and a `kimi.ai` subscription token
may be rejected there **with the same 401 an expired token produces**. That is an indistinguishable failure:
"wrong region" and "dead credential" look identical to the caller.

## Measured: I could not separate the two causes with the current credential

The same token was sent to both hosts:

```
https://api.kimi.ai/coding/v1/messages   -> HTTP 401 invalid_authentication_error
https://api.kimi.com/coding/v1/messages  -> HTTP 401 invalid_authentication_error
```

**Both fail identically.** The stored token's own `expires` is `2026-10-18 19:56` — 50 days before the test —
so **the token is expired regardless of region**, and that expiry currently masks whichever host would have
worked. A fresh login is required before the region question can be settled empirically.

**This is an honest limit, not a resolved question.** I will not claim the region was the cause of the 401;
the credential is provably expired on its own metadata.

## What I applied — a user-config provider (durable, not a node_modules patch)

Patching `node_modules` is not a fix: it is erased by the next `pi install`, and this programme has already
paid for treating a dependency's file as editable.

Instead, `~/.pi/agent/models.json` now carries a **user-config provider**:

```
kimi-coding-global
  api      anthropic-messages        (same type as the built-in catalog)
  baseUrl  https://api.kimi.ai/coding
  apiKey   "kimi-coding"             <- references the auth.json ENTRY BY NAME, never copies the token
  models   k3, k3-256k, kimi-for-coding, kimi-for-coding-highspeed
```

This survives reinstall because it is configuration, and it targets the GLOBAL endpoint the operator's
subscriptions actually belong to.

## Upstream fix still owed

`KIMI_BASE_URL` should read from configuration (or be auto-detected from the OAuth response) so a `kimi.ai`
subscription is not silently pointed at `kimi.com`. Tracked, not claimed done.

## What unblocks Kimi

1. A fresh Kimi OAuth login (**browser only**) — the current token expired 2026-10-18.
2. After login, verify against BOTH hosts once, to settle empirically which one the Allegretto subscription
   is entitled to. The `kimi-coding-global` provider is already in place for the `.ai` case.
