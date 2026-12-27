# Relayed operator decisions, 2026-12-01: making the Jev decision layer active

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-27 |
| Last modified | 2026-12-27T00:00:00Z |
| Status | active; **relayed, not verbatim**; written retroactively from the sources below |

## Table of contents

- [Root causes found that day](#root-causes-found-that-day)
- [Decisions (interactive)](#decisions-interactive)
- [Order of 2026-12-01 22:56 (BACKGROUND, IMPORTANT)](#order-of-2026-12-01-2256-background-important)

**Sources:** the conductor's auto-memory decision notes of that day (outside the repository). Every entry is a decision the operator gave interactively and the conductor relayed; the operator's own
wording is not in this repository except where an entry says **verbatim**. Anything not provable from those sources is marked
`UNCONFIRMED:`. No credential, host login or account name is recorded here (§11.4.10, §11.4.303). This record was backfilled
on 2026-12-27 under Roadmap-Item `CON-PENDING-AUDIT-DOCS` because the decisions had lived only in auto-memory
(audit gap W3-03, §11.4.215, §11.4.66). Binding force is the operator's original answer, not this file.

## Root causes found that day

The hosted decision provider reported out-of-credits (HTTP 402) hidden behind a generic endpoint error; endpoint ranking was static with the main hosted provider last, so a dead endpoint always won; calibration was impossible (gate rows lacked state text, 203041 of 203041 skipped, no timer); there was no periodic status reporting; a local decision model was running but not detected. `UNCONFIRMED:` the figures are the memory note's, not re-measured here.

## Decisions (interactive)

- The TypeSafe.ai endpoint (key read by variable name from the operator key file) is the MAIN Jev provider and must work (HTTP 200 verified live that day).
- Hosted stays shadow-only at the gate (the §11.4.279 clamp is kept); hosted is used for `jev_ask` routing and token saving.
- OpenRouter: classify 402 as out-of-credits, cool down and auto-recover.
- Multi-model cascade by rank: TypeSafe 5, OpenRouter 8, local 10, LAN 20.
- Status reporting: session-start banner, periodic in-session line, alerts on change, daily written report (all four).
- Calibration labeler: the main LLM alias at the lightest capable tier; schedule: daily timer, weekly, sample-size trigger and manual (all four).
- Delivery: hotfix PR first (ranking, 402, failover), then the full bundle; PROVISIONAL pre-release; the agent merges PRs after an independent Opus-xhigh GO and green tests; fast-forward push to all upstreams.

## Order of 2026-12-01 22:56 (BACKGROUND, IMPORTANT)

Build `scripts/update.sh` (recursive fetch and rebase, no push), then `scripts/setup.sh` (curl installer; `install.sh` forwards to it; creates or extends the AGENTS, CLAUDE, QWEN and GEMINI inheritance; CodeGraph init and Lumen index only after verified success). Both PR-merged after exhaustive review, then ONE final Constitution release covering all queued work. Existing scripts are extended, not replaced. Audit status: update.sh and setup.sh exist (row A06 FULLY); live use of the decision layer is unproven (A05 PARTIAL).
