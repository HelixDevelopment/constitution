# Memory snapshot: project_operator_decisions_2026_12_08

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: operator-decisions-2026-12-08
description: "v74 decisions - structural replacements, Lumen bounded wait, walk-up G3/D9, D20 wins, hold landing, no model spend, production-class release"
metadata:
  node_type: memory
  type: project
  originSessionId: 58b0bce6-e979-48f1-9455-0a63c15f18dd
  modified: 2026-12-08T19:48:20.762Z
```

Decisions given 2026-12-08 in the v74 pickup session:
- Register: structural replacement (new vehicle, fresh 5-round budget). SKILL.md: option (a) re-scope as structural item. Lumen: bounded wait (+ /proc exe check). Round budget: per item, fresh for structural re-scopes.
- Commit trailer: Claude Sonnet 5.5 (agents that ran on Opus wrote Opus truthfully; no history rewrite).
- Walk-up G3: realPath first; D9: safe default (report missing).
- D20 wins until the operator lifts it: never run claude/claude1..5; live Claude tests stay BLOCKED.
- Landing: hold until each item has its Opus GO, then one PR per item, merge commit, per-upstream read-back. Local main (6 ahead) not pushed yet.
- Model spend: none without per-run approval.
- Release class for v74: PRODUCTION-class ("must achieve this FOR REAL").

**Why:** user answered interactive questions.
**How to apply:** production-class needs every scope production-ready, full retest, manual QA; this conflicts with D20 and no-spend for live Claude/model evidence, so surface that conflict rather than faking evidence ([[operator-decisions-2026-11-17]] style rules still apply).

## Addendum 2026-12-09
- User lifted D20 and no-spend for a named test window (claude1-5, Kimi Code, OpenCode, Pi, DeepSeek flash, $20 cap, ~20:50 CET to ~00:50 CET 2026-12-09). Window has closed; no live run happened (harness never reached GO). Outside a window D20 and no-spend apply.
- Walk-up: after R5 NO-GO the user chose one bounded fix round (NEW-A/B/C/E + env-key pin test), then diff-only review; no waiver.
- Agent cap raised to 12 (bounded by §12.6 and §12.12).

## Addendum 2026-12-09 (pre-release order)
- Operator (weekly token limit near): publish PRE-RELEASE v74 ASAP, then continue to full production v74. Scope answer: ALL vehicles merged to main via the PR mechanism (§11.4.297), PROVISIONAL class, open findings listed in changelog. Publish approved: push main + tag (proposed helixconstitution-v74-pre-1) to all upstreams, ff-only, per-upstream read-back, never force.
- Six old live-window files were quarantined 2026-12-09 on operator approval (backup kept).
