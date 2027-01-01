# Memory snapshot: project_operator_decisions_2026_12_24

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: operator-decisions-2026-12-24
description: "Operator answers 2026-12-24: topology-gap retest verdict (option D), speed-up process rules P3 and P4, 10x speed-up order"
metadata:
  node_type: memory
  type: project
  originSessionId: e6360c57-1676-4907-adef-c06e287136dc
  modified: 2026-12-24T13:21:18.676Z
```

2026-12-24 genuine operator answers:
- Retest bar for PARTIAL-SKIPS: option D, reviewed PASS-FULL-WITH-TOPOLOGY-GAPS verdict with a checked-in per-member skip map (§11.4.135). Implemented by PR #133.
- 14:04 order: make dev/delivery cycles at least 10x faster (research, bottleneck analysis, heavy optimisation, deterministic evidence), fan out subagents, apply new rules to deliver V74, merge all via PRs. Reports in /mnt/DATA7TB/claude-tmp/reviews/speedup/.
- P3 YES: in round 2 or later, an `important` finding that concerns only the test safety net (no shipped behaviour, not on data/security/host/gate-verdict/proof-of-batch surfaces) becomes a tracked follow-up, verdict GO-with-follow-ups (resolves the open §11.4.276(H.4) decision).
- P4 YES: hard stop after 3 review rounds without GO: land the slices that hold GO, put the rest into a new smaller item; NO automatic fresh budget (reverses the 2026-12-18 default).

**Why:** measured: retest is serial (1 of 16 cores, 13.7 h, wasted by tree-changed abort), 63% mutation units; review NO-GO rate 85%; tail waits 59% of calendar time.
**How to apply:** use P3/P4 in reviews now; amendment text goes in via PR; a retest-verdict reuse by input hash still needs a separate operator decision (§11.4.40/§11.4.66).

## Context-efficiency decisions (2026-12-24 ~18:25, genuine AskUserQuestion answers)
- Order: after the speed-up batch is on main and BEFORE V74 finalization, do context-efficiency work (thin core, dynamic task-aware router, fail-safe). All-caps notice to user when on main.
- Q1 yes: may register context hooks in project .claude/settings.json (via reviewed PR, rollback switch kept).
- Q5: live before/after runs allowed on a subscription alias, capped (>=144 short probes, cheapest eligible tier, no pay-as-you-go keys).
- Q7: FINISH ALL four carriers BEFORE V74 (not just CLAUDE.md).
- Q2-Q4: apply operator-config trims (user-scope CLAUDE.md anchor list, plugin enablement, hook texts) WITH timestamped backups and an undo command.
- Plan: PR #137 docs/superpowers/plans/2026-12-24-context-efficiency.md, WP0..WP9; Q6 (launcher preflight in claude_toolkit) still open.
- Requirement: everything fully smart and dynamic.

## Update 2026-12-27 — context-efficiency PR decisions and prompt-history order
- Q8: "Yes, labelled static-proof" (context claims backed by static proof are allowed when labelled as such).
- Q9: "Yes, up to 260" live runs: subscription alias, capped, cheapest eligible tier; the harness is never run with --live by agents.
- #137: "Fix, then land on author check".
- Extra review rounds granted for #127, #135, #142, #146, #147, #148, #149.
- Land with follow-ups: #143, #144.
- #146: "Regenerate exports, then land".
- #147: "Structural replacement" (-> #152).
- #148 round 5: "Structural replacement" (-> #156).
- #149: "Structural fix, fresh budget".
- #151: "Structural fix, fresh budget".
- #155: "One-cell fix, narrow check".
- #135: PARKED, unmerged.
- Order 2026-12-27: go through two months of prompt history and fully incorporate the gaps with machine evidence (audit register docs/audit/prompt_history_gaps_2026_12_27.md).
- Landed: #153 5f94a90ce, #154 5fe68ab88, #155 90664857, #157 66ca0b9bc. Main head 66ca0b9bc.
