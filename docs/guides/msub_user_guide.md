# How to add a second Claude subscription

**Revision:** 2
**Last modified:** 2026-12-07T15:43:26Z

| Field | Value |
| --- | --- |
| **Revision** | 1 |
| **Last modified** | 2026-12-08T00:00:00Z |

## Goal: two subscriptions, not one

**Why this guide exists:** Pi replaces the credential in a slot when you log in again. Without capturing
first, five logins leave you with ONE subscription and you will not notice until a limit.

## Steps

1. Install and RESTART Pi (an extension installed mid-session does not load).
2. `/login` — sign in with **subscription 1**.
3. `/msub capture claude-1`
4. `/login` — sign in with **subscription 2**.
5. `/msub capture claude-2`
6. `/msub verify` — must print PASS with 2 distinct account identities.

Repeat 4–5 for subscriptions 3, 4 and 5.

**If step 6 prints `BLIND` instead of `PASS`, read [What "distinct" means](#what-distinct-means) before
concluding anything.** BLIND is not a failure and not a pass: it means the gate could not tell whether two
slots are two accounts.

## If you already lost one

Nothing is used up. Re-run `/login` with the lost subscription and `/msub capture` it under a new slot
name. `verify` will show two distinct identities once both are captured.

## What "distinct" means

Each slot has a short identity hash, and the hash comes from a **claim that names the account** — the
`user_id` claim of the token for Kimi, or an account field the provider stores beside the token. It is
NOT derived from the credential itself, because a provider that issues a fresh token on every login would
then give one subscription a new hash every time you logged in: two slots, one quota, and a PASS that
proves nothing.

So `verify` has three answers:

| Answer | What it means for you |
| --- | --- |
| `PASS` | every slot's account is known, and they are all different — you really do hold that many quotas |
| `FAIL` | two slots are the SAME account, or a slot is not a subscription credential — you hold fewer quotas than you think |
| `BLIND` | the gate could not tell: at least one slot's credential names no account, so it will not claim distinctness it cannot prove |

A `BLIND` pool is still usable — `use` and `slots` work on every slot — but do not count it as N
subscriptions. As measured on this host, the Anthropic entry is such a credential: its token is opaque and
carries no account field, so an Anthropic slot stays `UNDETERMINED`. Kimi's token does carry `user_id`, so
Kimi slots are determined.

A slot captured before this rule is reported `LEGACY` and needs one re-capture (`/login`, then
`/msub capture <same slot> --force`) to get a verifiable identity.
