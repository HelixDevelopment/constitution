# `pi-msub` identity hash is secret-derived — false PASS on Kimi re-login

**Revision:** 1
**Last modified:** 2026-12-07T15:30:11Z

| Field | Value |
|---|---|
| **Revision** | 1 |
| **Last modified** | 2026-12-08T00:00:00Z |
| **Status** | active — DEFECT, fix required before failover validation |

## The defect

`scripts/agent_extensions/pi-msub/index.ts:156-158`:

```
/** sha256(secret)[:12] — the identity hash `pi-multi-account` also computes. */
return createHash("sha256").update(secret).digest("hex").slice(0, IDENTITY_HEX)
```

Identity is derived from the **credential secret**. `/msub verify` asserts "N slots, N distinct identity
hashes". That assertion is only sound if one account always yields one hash.

## Why it is unsound for Kimi

Measured by the Kimi login-procedure agent, citing `pi-multi-account index.ts:2415-2432, :2429, :2456-2472`
and `pi-ai …/oauth/kimi-coding.js:215`:

- Kimi issues a **fresh OAuth token on every login**.
- The credential blob carries **no account identifier**.
- `pi-multi-account` itself falls back to `tok:hash12(access)` for the same reason.

Therefore the **same Kimi subscription logged in twice yields two different secrets and two different
hashes**. `/msub verify` reports PASS for what is actually one account, i.e. one quota.

**This is a false PASS on the gate whose entire purpose is to prevent exactly that.** It is the
§11.4.1 PASS-bluff class, in code written during this session.

## The same defect already exists upstream

`pi-multi-account`'s duplicate guard has it too, per the measurement above. This is not a mistake unique
to `pi-msub`; `pi-msub` copied the convention.

## The correct identity

A **stable claim**, not the secret:

| Family | Stable identity | Basis |
|---|---|---|
| Kimi | `sha256(JWT.user_id)[:12]` | `user_id` is a claim; `jti`, `iat`, `exp` are per-token and must not be used |
| Anthropic | account id or email from the OAuth profile | whichever the blob actually carries |

Where a family exposes **no** stable identifier, `verify` MUST report `UNDETERMINED` for that slot rather
than a hash that looks authoritative. An honest "cannot distinguish" is correct; a hash that changes per
login is a lie with a checksum.

## Fix required

1. Parse the credential for a stable claim first; fall back to the secret hash **only** for families with
   no stable identifier, and mark those slots `UNDETERMINED` in `verify` output.
2. `verify` gains a third outcome: distinct / duplicate / **undetermined**. Undetermined must not count as
   distinct, or the gate reproduces the defect it was built to catch.
3. Paired mutation test: two slots with different secrets but the SAME `user_id` claim must make `verify`
   FAIL. That is the mutant that proves the fix.

## Status

**NOT fixed.** Recorded rather than patched, because rewriting credential-claim parsing without the
provider's real token shape in hand would be guessing — the exact error this programme keeps paying for.
The fix is a tracked, bounded task.

## What this means right now

`/msub verify` is **sound for Anthropic** (subscription OAuth blobs carry account identity) and
**unsound for Kimi** until fixed. Do not use a Kimi PASS from it as evidence of two distinct quotas.
