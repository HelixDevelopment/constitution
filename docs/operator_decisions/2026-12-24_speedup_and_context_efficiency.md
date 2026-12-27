# Relayed operator decisions, 2026-12-24: topology-gap verdict, review speed rules, 10x order, context efficiency

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-27 |
| Last modified | 2026-12-27T00:00:00Z |
| Status | active; **relayed, not verbatim**; written retroactively from the sources below |

## Table of contents

- [Retest verdict and review rules](#retest-verdict-and-review-rules)
- [10x order (about 14:04 CET)](#10x-order-about-1404-cet)
- [Context efficiency (about 18:25 CET)](#context-efficiency-about-1825-cet)

**Sources:** the conductor's auto-memory decision notes of that day (outside the repository). Every entry is a decision the operator gave interactively and the conductor relayed; the operator's own
wording is not in this repository except where an entry says **verbatim**. Anything not provable from those sources is marked
`UNCONFIRMED:`. No credential, host login or account name is recorded here (§11.4.10, §11.4.303). This record was backfilled
on 2026-12-27 under Roadmap-Item `CON-PENDING-AUDIT-DOCS` because the decisions had lived only in auto-memory
(audit gap W3-03, §11.4.215, §11.4.66). Binding force is the operator's original answer, not this file.

## Retest verdict and review rules

- Retest bar for PARTIAL-SKIPS: option D, a reviewed PASS-FULL-WITH-TOPOLOGY-GAPS verdict with a checked-in per-member skip map (§11.4.135). Implemented by PR #133.
- P3 YES: in round 2 or later an `important` finding that concerns only the test safety net (no shipped behaviour, not on data, security, host, gate-verdict or proof-of-batch surfaces) becomes a tracked follow-up with verdict GO-with-follow-ups (resolves the open §11.4.276(H.4) decision).
- P4 YES: hard stop after 3 review rounds without GO: land the slices that hold GO, put the rest into a new smaller item; NO automatic fresh budget. This REVERSES the 2026-12-09 and 2026-12-18 structural-replacement default. A retest-verdict reuse by input hash still needs its own operator decision (§11.4.40, §11.4.66).

## 10x order (about 14:04 CET)

Make dev and delivery cycles at least 10 times faster: research, bottleneck analysis, heavy optimisation, deterministic evidence; fan out subagents; apply the new rules to deliver V74; merge everything via PRs. Measured basis (memory note): the retest is serial (1 of 16 cores, 13.7 h, wasted by a tree-changed abort), 63 percent mutation units, review NO-GO rate 85 percent, the tail waits 59 percent of calendar time. Audit: own estimate 2 to 2.5x, not 10x (W3-21, UNCONFIRMED).

## Context efficiency (about 18:25 CET)

- Order: after the speed-up batch is on `main` and BEFORE V74 finalisation, do the context-efficiency work (thin core, dynamic task-aware router, fail-safe). An all-caps notice to the operator when it is on `main` (still owed).
- Q1 yes: context hooks may be registered in the project `.claude/settings.json` through a reviewed PR with a rollback switch.
- Q2 to Q4: apply operator-config trims (user-scope `CLAUDE.md` anchor list, plugin enablement, hook texts) WITH timestamped backups and an undo command.
- Q5: live before/after runs are allowed on a subscription alias, capped (at least 144 short probes, cheapest eligible tier, no pay-as-you-go keys).
- Q7: FINISH ALL FOUR carriers BEFORE V74 (not only `CLAUDE.md`). Q6 (launcher preflight in the toolkit) still open.
- Requirement: everything fully smart and dynamic. Plan: PR #137, `docs/superpowers/plans/2026-12-24-context-efficiency.md`, WP0 to WP12.
