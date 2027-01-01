# Memory snapshot: feedback_review_loop_speed

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: feedback-review-loop-speed
description: Operator order 2026-12-28 22:30 - review/gate/mutation loops must shrink delivery time 10x; stop endless rounds
metadata:
  type: feedback
```

Operator (CRITICAL, 2026-12-28 22:30): endless review rounds with many gates and mutation checks make delivery inefficient; delivery time MUST drop at least 10x.

**Why:** PRs #148-#161 each ran 4-7 rounds, mutation harnesses ~2 h per round.
**How to apply:** hard stop at 3 review rounds (P4), no extra-round questions for non-critical items; land GO-with-follow-ups; full mutation harness runs after landing in background, not as a landing gate (per-mutant MUT_ONLY for changed code only); one reviewer pass per round with a fixed rubric; fixers batch all findings in one pass; prefer shrinking scope (land the GO'd slices) over another round.

**Operator decisions 2026-12-28 22:55 (genuine AskUserQuestion answers):** full package approved (tiers T0-T3, protocol v3, background mutation, fragments, twins at tag); Sonnet OK for T0 doc-only review; timing = wave 1 (S0 metrics, S3 pre-review check, S5 twins-at-tag) now, rest after V74 tag; structural replacement INHERITS used rounds (no fresh budget); T2 may land with long mutation families running in background (never for tag); reviewers 1 for T0-T2, 2 for T3; keep GO across clean base merge for non-T3. Plan: /mnt/DATA7TB/claude-tmp/reviews/speedstudy/PLAN_v3.md. Honest estimate 2-3x median, 3-5x for 4+ round items; 10x only as throughput.
