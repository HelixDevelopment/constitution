# msub — command reference

**Revision:** 1
**Last modified:** 2026-12-07T15:30:11Z

| Field | Value |
|---|---|
| **Revision** | 1 |
| **Last modified** | 2026-12-08T00:00:00Z |

## Purpose

`pi-msub` captures each Claude/Kimi subscription credential into a durable named slot AFTER login, so a
second login can never overwrite the first.

## Usage

```
/msub capture <slot>    move the current credential into a named slot
/msub slots             list slots with identity hash; flag duplicates
/msub use <slot>        place a slot back into the live key for a re-login
/msub verify            the gate: N slots, N distinct identities, all oauth
```

## Exit codes (`/msub verify`)

| Code | Meaning |
|---|---|
| 0 | PASS — every slot distinct and oauth |
| 1 | FAIL — duplicate identity or non-oauth entry |
| 2 | BLIND — slot storage unreadable |
| 3 | SKIP — no slots captured yet |

## Internal behaviour

Slots live at `~/.pi/agent/msub-slots/<slot>.json`, mode 0600, written atomically (temp then rename).
Credential values are never printed or logged — only a short identity hash.
