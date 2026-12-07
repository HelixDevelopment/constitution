# `pi-msub` identity hash is secret-derived — false PASS on Kimi re-login

**Revision:** 2
**Last modified:** 2026-12-07T15:42:35Z

| Field | Value |
| --- | --- |
| **Revision** | 1 |
| **Last modified** | 2026-12-07T00:00:00Z |
| **Status** | FIXED (2026-12-07) — identity is derived from a stable account claim; see [Fix landed](#fix-landed) |

## The defect

`scripts/agent_extensions/pi-msub/index.ts:156-158`:

```ts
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
| --- | --- | --- |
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

**FIXED** (2026-12-07). The fix is described in [Fix landed](#fix-landed) below; the analysis above is kept
as the record of the defect, not as the current behaviour.

## What this meant while it was open

`/msub verify` was **sound for Anthropic** and **unsound for Kimi**: a Kimi PASS from it was not evidence of
two distinct quotas. It is now sound for Kimi (its token carries `user_id`) and **BLIND for Anthropic** on a
host whose blob carries no account field — the honest outcome the "correct identity" section above already
required, and the opposite of a false PASS.

## Fix landed

Landed in `scripts/agent_extensions/pi-msub/index.ts` (slot schema `pi-msub/slot/2`), with the three
requirements of [Fix required](#fix-required) implemented as follows.

**1. A stable claim, then UNDETERMINED.** `deriveIdentity()` reads, in order: an account-identifying field of
the credential entry (`ACCOUNT_FIELDS`: `accountId`, `account_id`, `account`, `email`, `login`, `username` →
basis `entry:<field>`), then an account claim of the token's JWT payload (`ACCOUNT_CLAIMS`: `user_id`,
`sub`, `email` → basis `jwt:<claim>`), then reports **UNDETERMINED**. `PER_TOKEN_CLAIMS` (`jti`,
`token_id`, `iat`, `exp`, `nbf`, `nonce`, `auth_time`, `type`) is a hard denylist and can never be identity.
Every slot records `identity_basis`, and a slot written under the old rule (schema `pi-msub/slot/1`) is
reported `LEGACY` + UNDETERMINED rather than trusted.

**2. Three outcomes.** `verify` now answers PASS (exit 0), FAIL (exit 1), **BLIND (exit 2 — which is also what
an UNDETERMINED slot produces)** or SKIP (exit 3). Undetermined slots are **not** counted as distinct; the
verdict line carries `determined= distinct= undetermined= oauth=` so "unreadable" and "undetermined" are
distinguishable without inventing a fifth exit code.

**3. The paired mutation.** `msub_mutation_test.sh` case **C2b**: two slots with **different** tokens
(asserted different, and asserted to hash differently under the old rule) for the **same** `user_id` must
make `verify` FAIL. C14 (no stable claim ⇒ BLIND, never PASS), C15 (per-token-only JWT ⇒ no identity) and C16
(the entry-field path) cover the rest of the derivation.

### Evidence

**The fix, measured 2026-12-07** (Node 26.8.1): `msub_mutation_test.sh` → `VERDICT: PASS cases=69 failed=0`.
The four polarities, quoted from that run:

```text
clean pool   : VERDICT: PASS  n=2 determined=2 distinct=2 undetermined=0 oauth=2 failures=0 warnings=0
duplicated   : VERDICT: FAIL  n=2 determined=2 distinct=1 undetermined=0 oauth=2 failures=1
re-login     : VERDICT: FAIL  n=2 determined=2 distinct=1 undetermined=0 oauth=2 failures=1
undetermined : VERDICT: BLIND n=2 determined=0 distinct=0 undetermined=2 oauth=2 failures=0 warnings=0
```

**The mutant killed.** The same suite, run against the pre-fix `index.ts` (HEAD before this change), fails 23
cases, including the decisive one:

```text
FAIL C2b a false PASS is not reported | the defect reproduced: one account counted as two
FAIL C2b same account, two logins -> exit 1 FAIL | rc=0: ...
FAIL C14 two undetermined slots -> exit 2 BLIND (never PASS) | rc=0: ...
FAIL C15 a per-token-only JWT has NO identity | a per-token claim was used as identity
FAIL C16 same account field, different tokens -> exit 1 FAIL | rc=0: ...
```

`rc=0` is the defect itself: the old rule returned **PASS** for one account logged in twice. A mutation test
that could not distinguish the two implementations would have been decoration; this one does.

**The claim that grounds the fix is measured, not assumed.** Decoding this host's real Kimi access token
(claim NAMES and equality only; no value was printed, §11.4.10): `user_id` is byte-identical across the
login's access and refresh tokens, and `sub` agreed with it; `jti`, `token_id` and `type` **differ** between
them — which is why those three are in `PER_TOKEN_CLAIMS` and `user_id` leads `ACCOUNT_CLAIMS`.

### What is deliberately NOT claimed

- **The Anthropic entry on this host stays UNDETERMINED.** Measured: its `access` is a 108-character opaque
token (not a JWT) and its credential entry carries no account field, so no stable claim exists to read. The
fix reports that honestly (BLIND) instead of inventing one. Giving it an identity needs a source this
programme does not have — an operator-supplied account label at capture time, or a provider blob that
carries the account id — and that is a separate, bounded piece of work, not an assumption to bury here.
- **`pi-multi-account`'s own duplicate guard still has the same defect.** Only `pi-msub` was fixed. Its
`credentialHash` remains the secret-derived value, so `pi-msub` keeps `credential_hash` in the slot file
solely to look up that tool's optional plan cache — as a credential reference, never as an identity.
- **Two other defects found while proving this were fixed in the same change**: `capture` left a
pre-existing slot directory at whatever mode it already had (`mkdir` applies its mode only on creation), so a
group-readable slot directory kept exposing every credential in it — it is now enforced to 0700 on every
capture (§11.4.10); and the mutation harness silently reported `undefined` for the footer assertion, hiding a
stale expectation, so C13 now asserts the footer value the product actually publishes.

## Cross-references

- `scripts/agent_extensions/pi-msub/index.ts` — the implementation (§11.4.18 in-source block at its head).
- [`docs/scripts/msub.md`](../scripts/msub.md) — the command reference, now documenting the three outcomes.
- [`docs/scripts/msub_mutation_test.md`](../scripts/msub_mutation_test.md) — the paired proof, case by case.
