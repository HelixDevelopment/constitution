# Relayed operator decisions, 2026-12-08 (with the 2026-12-09 addenda): V74 pickup

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-27 |
| Last modified | 2026-12-27T00:00:00Z |
| Status | active; **relayed, not verbatim**; written retroactively from the sources below |

## Table of contents

- [Decisions of 2026-12-08](#decisions-of-2026-12-08)
- [Addenda of 2026-12-09](#addenda-of-2026-12-09)

**Sources:** the conductor's auto-memory decision notes of that day (outside the repository). Every entry is a decision the operator gave interactively and the conductor relayed; the operator's own
wording is not in this repository except where an entry says **verbatim**. Anything not provable from those sources is marked
`UNCONFIRMED:`. No credential, host login or account name is recorded here (§11.4.10, §11.4.303). This record was backfilled
on 2026-12-27 under Roadmap-Item `CON-PENDING-AUDIT-DOCS` because the decisions had lived only in auto-memory
(audit gap W3-03, §11.4.215, §11.4.66). Binding force is the operator's original answer, not this file.

## Decisions of 2026-12-08

- Register: structural replacement (a new vehicle with a fresh 5-round budget). SKILL.md: re-scope as a structural item. Lumen: bounded wait plus a `/proc` executable check. Round budget: per item, fresh for structural re-scopes (REVERSED on 2026-12-24 by decision P4, see the 2026-12-24 record).
- Commit trailer: `Claude Sonnet 5.5` (agents that ran on Opus wrote Opus truthfully; no history rewrite).
- Walk-up G3: real path first; D9: safe default (report missing).
- D20 wins until the operator lifts it: never run `claude` or `claude1..5`; live Claude tests stay BLOCKED.
- Landing: hold until each item has its Opus GO, then one PR per item, merge commit, per-upstream read-back.
- Model spend: none without per-run approval.
- Release class for V74: PRODUCTION-class ("must achieve this FOR REAL").

## Addenda of 2026-12-09

- The operator lifted D20 and the no-spend rule for ONE named test window (the five Claude aliases, Kimi Code, OpenCode, Pi, DeepSeek flash, a 20 USD cap, about 20:50 to 00:50 CET). The window closed with no live run (the harness never reached GO). Outside a window D20 and no-spend apply.
- Walk-up: after a round-5 NO-GO one bounded fix round, then diff-only review; no waiver.
- Agent cap raised to 12 (bounded by §12.6 and §12.12). Audit row A14: the value lives in memory only, not in canon or config.
- Pre-release order (weekly limit near): publish a PRE-RELEASE v74 ASAP, then continue to full production. Scope answer: ALL vehicles merged to `main` via the PR mechanism (§11.4.297), PROVISIONAL class, open findings listed in the changelog. Publish approved: push `main` and the tag to all upstreams, fast-forward only, per-upstream read-back, never force.
- Six old live-window files were quarantined on 2026-12-09 on operator approval (backup kept).
