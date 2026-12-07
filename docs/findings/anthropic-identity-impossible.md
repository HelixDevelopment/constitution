# Anthropic subscriptions cannot be distinguished by credential — the guarantee must be honest

**Revision:** 1
**Last modified:** 2026-12-07T15:51:58Z

| Field | Value |
| --- | --- |
| **Revision** | 1 |
| **Last modified** | 2026-12-08T00:00:00Z |
| **Status** | active — design constraint, not a bug to fix |

## The measurement

`~/.pi/agent/auth.json` for the `anthropic` provider carries **exactly four fields**:

```
type, access, refresh, expires
```

No `email`. No `accountId`. No `login`. No `sub`. **Nothing that identifies the subscription.**

The access token is opaque — `decodeJwtPayload("sk-ant-oat01…")` returns **NO**; it is not a JWT, so it
has no claims to read.

Proven end-to-end on a synthetic, faithfully-built 5-Claude + 2-Kimi pool:

```
VERDICT: BLIND  n=7  determined=2  distinct=2  undetermined=5
```

**All five Claude slots are undetermined.** Filling every login does not change that.

## This is not unique to us

`pi-multi-account` has the same blindness, measured: its `rejectDuplicateLogin` compares
`accountIdentity`, which for Anthropic falls back to `tok:hash(access)` — a **per-token** value. Logging
one subscription into `-2 … -5` passes duplicate rejection every time.

So the upstream tool does not solve it either. Any claim that it does is false.

## What is therefore impossible

**Distinguishing five Claude subscriptions by inspecting their credentials.** No hash, no claim, no
comparison of the four fields can tell subscription A from subscription B, or detect that A was logged
twice.

Kimi is different and fine: its credential carries a `user_id` claim, so `sha256(user_id)` is a genuine
stable identity.

## What we ship instead — and it must be labelled as such

**An operator-declared label, with a warning that distinctness is ASSERTED, not PROVEN.**

```
/msub capture claude-1 --label work
/msub verify            -> PASS for 5 distinct LABELS, and says plainly that labels are operator-asserted
```

`verify` must print the distinction. A PASS that says "5 distinct" without saying "distinct by label, not
by account identity" is the §11.4.1 bluff this programme exists to eliminate — and it is worse than no
gate, because it converts an operator's assumption into what looks like a cryptographic fact.

## Why this matters operationally

The failure mode we were protecting against — logging the **same** subscription twice and believing there
are two quotas — **cannot be detected by the tool for Claude**. It can only be avoided by operator care:
log in a different account each time and confirm it in the browser.

For Kimi, the tool CAN detect it, and does.

## What would make a real guarantee possible

Only an authenticated call to an Anthropic endpoint that returns account identity, using the token.
Untested here: no live call has been made, because that requires operator consent and consumes the very
quota the pool exists to conserve. Recorded as an open question with a named instrument, not a guess.

## Honest boundary

Measured: the four credential fields, the opaque token, the synthetic-pool BLIND result, and upstream's
per-token fallback. **Not** measured: whether an Anthropic identity endpoint exists or what it returns.
