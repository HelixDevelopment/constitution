# Memory snapshot: project_operator_decisions_2026_11_17_night

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: project_operator_decisions_2026_11_17_night
description: "Operator answers 2026-11-17 ~19:05: comment GO is PR gate, disable squash/rebase, cut v73.4 now from main, keep load policy"
metadata:
  node_type: memory
  type: project
```

Decisions (2026-11-17 night, interactive):
- PR approval: agent review comment with GO for the exact head is the gate (GitHub refuses self-approval); no second account.
- Repo settings: disable squash and rebase merges on HelixDevelopment/constitution (merge commit only), read back with gh api.
- v73.4 scope: cut PROVISIONAL from current main plus only PRs that get a GO within a few hours; rest becomes v73.5.
- Load policy unchanged: pause >50, stop >60, reviews and fixers only.

**How to apply:** see [[project_operator_decisions_2026_11_17_evening]].
