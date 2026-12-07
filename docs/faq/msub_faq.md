# pi-msub FAQ

**Revision:** 1
**Last modified:** 2026-12-07T15:30:11Z

| Field | Value |
|---|---|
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

## Does `/msub verify` prove failover works?

No. It proves the pool is populated with distinct subscriptions. Proving failover needs a real limit hit.
These are different claims and must not be conflated.
