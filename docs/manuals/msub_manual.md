# pi-msub user manual

**Revision:** 1
**Last modified:** 2026-12-07T15:30:11Z

| Field | Value |
| --- | --- |
| **Revision** | 1 |
| **Last modified** | 2026-12-08T00:00:00Z |

## What it is for

Pi stores one credential per provider key. Logging in a second subscription to the same key REPLACES the
first. `pi-msub` fixes that by copying the credential into a named slot immediately after each login.

## Prerequisites

Pi with the `pi-msub` extension installed and registered (`pi install <repo>/scripts/agent_extensions/pi-msub`).
A Pi RESTART after install: a mid-session install is invisible to the running session.

## Worked example

```
/login                       # sign in with subscription 1
/msub capture claude-1       # slot it before the next login can touch it
/login                       # subscription 2
/msub capture claude-2
/msub verify                 # expect PASS with 2 distinct identities
```

## Failure modes

| Symptom | Meaning |
| --- | --- |
| `verify` FAILS with duplicate identity | the same subscription was logged twice — one quota, not two |
| no slot appears after capture | the login did not write a credential; re-run `/login` |
| `verify` BLIND | slot directory unreadable (permissions) |
