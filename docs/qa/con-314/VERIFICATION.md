# CON-314 verification — RED then GREEN captured in-session

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T16:57:43Z |
| Status | active |

## Table of contents

- [The item](#the-item)
- [What was found while verifying it](#what-was-found-while-verifying-it)
- [Captured evidence — BOTH polarities, this session](#captured-evidence-both-polarities-this-session)
- [Why the canary mattered](#why-the-canary-mattered)
- [Non-claims](#non-claims)

## The item

uutils `timeout` SIGTTIN/SIGTTOU behaviour. Surface: **host-only**.

## What was found while verifying it

The suite's 24 functional cases (GNU and uutils drivers, each with a control needle) pass. The single failure was a
DIFFERENT defect the run exposed: the suite's own CENSUS CANARY —
"every timeout site reachable from the four entry scripts is classified (new sites must be added here)" —
because ten reachable timeout sites had appeared without classification (including
`scripts/release/tag_and_release.sh` and `scripts/sync/verify_upstream_parity.sh`, both added this cycle).

## Captured evidence — BOTH polarities, this session

RED (before the fix), verbatim from `docs/qa/con-314/red-run.log`:

```
timeout_tty: PASS 24 FAIL 1
```

GREEN (after classifying all ten sites from the code, with a reason each):

```
timeout_tty: PASS 25 FAIL 0
```

## Why the canary mattered

It is the mechanism that notices a NEW unbounded timeout site appearing in an entry script. It had rotted because
sites were appended as bare strings without the justification paragraph, so nobody could tell whether a site was
safe — only that the test wanted it added. The justification block now opens by stating that a `no` line must NAME
its closed path.

## Non-claims

The 24 functional assertions verify the uutils/GNU timeout drivers on THIS host. They do not prove behaviour under a
real interactive terminal. The census canary is restored to working order, not proven exhaustive for every future
script.
