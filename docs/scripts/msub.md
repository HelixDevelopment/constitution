# msub — command reference

**Revision:** 2
**Last modified:** 2026-12-07T15:42:34Z

## Purpose

`pi-msub` captures each Claude/Kimi subscription credential into a durable named slot AFTER login, so a
second login can never overwrite the first.

## Usage

```text
/msub capture <slot>    move the current credential into a named slot
/msub slots             list slots with identity and basis; flag duplicates
/msub use <slot>        place a slot back into the live key for a re-login
/msub verify            the gate: N slots, N distinct ACCOUNT identities, all oauth
```

## Identity: a claim of the account, never the secret

`verify` asserts "N slots, N distinct identities". That assertion is sound only if **one account always
yields one identity**. Deriving it from the credential secret breaks exactly that: a provider that issues a
fresh token on every login turns one subscription into as many identities as it has logins, so the gate
reports PASS for one quota wearing two slot names. That was the defect recorded in
[`docs/findings/msub-identity-defect.md`](../findings/msub-identity-defect.md), and it is fixed.

Identity is now derived from a **stable account claim**, in this order:

| Order | Source | Basis label | Measured |
| --- | --- | --- | --- |
| 1 | an account-identifying field of the credential entry (`accountId`, `account_id`, `account`, `email`, `login`, `username`) | `entry:<field>` | the Anthropic OAuth blob shape, when the provider states the account beside the token |
| 2 | an account claim of the token's JWT payload (`user_id`, `sub`, `email`) | `jwt:<claim>` | a real Kimi access token carries `user_id`, byte-identical across that login's access and refresh tokens |
| 3 | nothing stable ⇒ **UNDETERMINED** | `undetermined` | this host's Anthropic entry: a 108-character opaque token, no account field |

`jti`, `token_id`, `iat`, `exp`, `nbf`, `nonce`, `auth_time` and `type` are **per-token** and are never
used as identity (measured: `jti`, `token_id` and `type` differ between one login's access and refresh
tokens). Recorded in the source as `PER_TOKEN_CLAIMS`.

Every slot file records **which** claim produced its identity (`identity_basis`), so a wrong choice is
auditable rather than buried.

## Exit codes (`/msub verify`) — three outcomes, not two

| Code | Verdict | Meaning |
| --- | --- | --- |
| 0 | PASS | every slot is `oauth` and every slot's account identity is known and distinct |
| 1 | FAIL | a duplicate account identity, a non-`oauth` slot, or a slot file whose stored identity disagrees with its credential |
| 2 | BLIND | something could not be determined — an unreadable slot **or a slot whose identity is UNDETERMINED** |
| 3 | SKIP | no slots captured yet |

**UNDETERMINED never counts as distinct.** A pool holding a slot with no stable account claim cannot be
shown to hold N separate subscriptions, so the gate is BLIND — "cannot certify", which is not the same as
"certifies". The verdict line carries `determined=`, `distinct=`, `undetermined=` and `oauth=` so the two
BLIND causes are distinguishable without adding a fifth exit code.

A slot file written before this rule (schema `pi-msub/slot/1`) stored a credential-derived identity. It
stays readable, is reported `UNDETERMINED` with a `LEGACY` note, and is named for re-capture: its stored
value can neither be trusted nor recomputed.

## Internal behaviour

Slots live at `~/.pi/agent/msub-slots/<slot>.json`, mode 0600, written atomically (temp then rename), and
the slot **directory is enforced to 0700 on every capture** — `mkdir` applies its mode only when it creates
the directory, so a directory left group-readable would otherwise keep exposing every credential in it
(§11.4.10).

Credential values are never printed or logged. Two values derived from a credential are written to the slot
file and neither is reversible: `identity` (sha256 of the account claim, truncated to 12 hex) and
`credential_hash` (sha256 of the secret, truncated) — the latter exists only to look up `pi-multi-account`'s
optional plan cache, which is keyed by it. It is a credential reference, never an identity.

`slots` is read-only and shows each slot's identity **and its basis**; it reports `distinct=` over
determined identities only and names the undetermined ones separately.

## Verifying this document

The behaviour above is proved by the paired mutation test,
[`docs/scripts/msub_mutation_test.md`](msub_mutation_test.md) (`scripts/agent_extensions/pi-msub/msub_mutation_test.sh`).
Its C2b case is the mutant that matters: two slots with **different** tokens for the **same** `user_id`
must make `verify` FAIL. Against the pre-fix secret-derived identity that case reproduces the false PASS.

## Related

- [`docs/findings/msub-identity-defect.md`](../findings/msub-identity-defect.md) — the defect and its fix.
- `scripts/agent_extensions/pi-msub/index.ts` — the implementation (§11.4.18 in-source block at its head).
- §11.4.10 (no credential leakage), §11.4.201 (a gate that cannot be BLIND is not a gate),
  §11.4.289 (the slots are the real credential, not a stand-in).
