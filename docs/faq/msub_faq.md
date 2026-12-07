# pi-msub FAQ

**Revision:** 2
**Last modified:** 2026-12-07T15:43:26Z

| Field | Value |
| --- | --- |
| **Revision** | 1 |
| **Last modified** | 2026-12-08T00:00:00Z |

## Why did my second login overwrite the first?

Pi keys credentials by provider, not by account. A second `/login` for `anthropic` writes the same key.
`/msub capture` copies it to a named slot before the next login can replace it.

## Why is there no `anthropic-account-1`?

Measured in `pi-multi-account` source: the first slot is the BARE key (`anthropic`); numbered slots start
at `-account-2`. A guide telling you to look for `-account-1` is wrong.

## Why do I need to restart Pi after installing an extension?

Pi loads its extension list at session start. An extension installed mid-session has files on disk and a
`settings.json` entry but no live command. This cost two subscriptions before it was understood.

## What does a duplicate identity hash mean?

Two slots hold the same subscription. Failover will look like it is working until both slots hit the SAME
weekly limit at the same moment — because there was only ever one quota.

The hash comes from a **claim that names the account** (`user_id` for Kimi, an account field for a provider
that stores one beside the token), not from the credential itself. Deriving it from the credential would
mean one subscription gets a new hash on every login — two slots, one quota, and a PASS that proves nothing.
That was a real defect: [`docs/findings/msub-identity-defect.md`](../findings/msub-identity-defect.md).

## Why does `verify` say `BLIND`?

Because at least one slot's credential carries **no stable account claim**, so the gate cannot prove that
slot is a different account — and it refuses to report a distinctness it cannot prove. `undetermined=` in
the verdict line says how many slots that is.

`BLIND` is not a failure: nothing was shown to be wrong, and every slot is still usable by `use`/`slots`.
It means **do not count that pool as N subscriptions**. As measured on this host, the Anthropic entry has an
opaque token and no account field, so an Anthropic slot is `UNDETERMINED`; Kimi's token carries `user_id`,
so Kimi slots are determined. A slot marked `LEGACY` predates this rule — one re-capture fixes it.

## Does `/msub verify` prove failover works?

No. A `PASS` proves the pool is populated with distinct subscriptions; it says nothing about whether
failover between them works, which needs a real limit hit. A `BLIND` proves even less — it proves the gate
could not tell. These are different claims and must not be conflated.
