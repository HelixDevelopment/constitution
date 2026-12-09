# LIVE model availability matrix — Opus is rate-limited, not broken

**Revision:** 2
**Last modified:** 2026-12-07T18:42:10Z

| Field | Value |
|---|---|
| **Revision** | 1 |
| **Last modified** | 2026-12-08T00:00:00Z |
| **Status** | active — defines what the operator can use today |

## Measured, one call per model, live

| Model | HTTP | Verdict |
|---|---|---|
| `claude-haiku-4-5` | **200** | **WORKS** — returned text `OK` |
| `claude-sonnet-4-6` | **429** | `rate_limit_error` |
| `claude-sonnet-4-5` | **404** | `not_found_error` — this id does not exist at the API |
| `claude-opus-5` | **429** | `rate_limit_error` |
| `claude-opus-4-8` | **429** | `rate_limit_error` |
| `claude-opus-4-5` | **429** | `rate_limit_error` |

## What this means — three distinct states, not one failure

1. **`claude-sonnet-4-5` is a PHANTOM ID.** It appears in `models.json` but the API answers 404. It should
   be removed from the provider list: offering a model that does not exist is a configuration defect, and a
   user selecting it gets a confusing error instead of a missing option.
2. **Every Opus id and `sonnet-4-6` are RATE-LIMITED (429).** They are correctly configured and reach
   Anthropic — the 429 carries a real `request_id`. The subscription has consumed its quota for those tiers.
3. **`claude-haiku-4-5` works.** It evidently draws on separate capacity from the Opus/Sonnet tiers.

## Why this is exactly the pool's job

One subscription is logged in. That one subscription's Opus/Sonnet quota is exhausted, so **there is nowhere
for failover to go** — a 429 with one account is a hard stop; a 429 with five accounts is a rotation event.

**The fix is not a configuration change. It is the four remaining logins.** Each adds an independent
quota that the pool can rotate onto when another is capped.

## Session reality check

This session ran on **`deepseek-flash`** for 5,154 model turns, with `claude-opus-5-5` appearing **once**
(the failed attempt). So the operator's report "we could not use Opus too" is accurate and now explained:
the attempt reached Anthropic, and Anthropic answered 429.

## Honest boundary

Measured: one live call per model, the status code and error type for each, and the session's own model
history. **Not** measured: the precise reset time of the Opus quota — the 429 body does not carry a
`resetsAt` for this endpoint, and inferring one would be a guess.

## UPDATE — full matrix, both providers, after the Kimi login

| Provider | Model | HTTP | Result |
|---|---|---|---|
| Claude | **`claude-haiku-4-5`** | **200** | **WORKS — text `OK`** |
| Claude | `claude-sonnet-4-6` | 429 | `rate_limit_error` |
| Claude | `claude-opus-5` | 429 | `rate_limit_error` |
| Kimi | `k3` | 429 | `exceeded_current_quota_error` |
| Kimi | `kimi-for-coding` | 429 | `exceeded_current_quota_error` |
| Kimi | `k3-256k` | 429 | `exceeded_current_quota_error` |
| Kimi | `kimi-for-coding-highspeed` | 429 | `exceeded_current_quota_error` |

**Seven of eight models fail on quota. `claude-haiku-4-5` is the only usable model across both providers.**

The operator asked to "stay on Claude Sonnet once validated". **Sonnet does not validate** — it returns 429 on
every call. Staying on it would mean every turn failing. The instruction cannot be honoured as given, and
saying so is more useful than appearing to comply.

**Both providers are correctly configured.** Every 429 carries a provider-side quota error, not an
authentication, routing or region error. The constraint is allowance, on ONE subscription per provider —
which is exactly the condition multi-account pooling removes.
