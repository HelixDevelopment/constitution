# How to add a second Claude subscription

**Revision:** 1
**Last modified:** 2026-12-07T15:30:11Z

| Field | Value |
|---|---|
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
6. `/msub verify` — must print PASS with 2 distinct identities.

Repeat 4–5 for subscriptions 3, 4 and 5.

## If you already lost one

Nothing is used up. Re-run `/login` with the lost subscription and `/msub capture` it under a new slot
name. `verify` will show two distinct identities once both are captured.

## What "distinct" means

Each slot has a short identity hash. Two slots with the same hash are the same subscription, which means
only one quota exists however many logins you did.
