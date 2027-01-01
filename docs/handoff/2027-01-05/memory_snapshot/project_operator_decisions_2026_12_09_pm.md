# Memory snapshot: project_operator_decisions_2026_12_09_pm

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: project-operator-decisions-2026-12-09-pm
description: "Operator answers 2026-12-09 afternoon — -pre-N tag grammar, CodeGraph rebuild, QA/Phase 7 order, remote branches"
metadata:
  node_type: memory
  type: project
  originSessionId: 15d4a2e7-5938-4e16-9a2c-8c10e8eee763
  modified: 2026-12-09T14:30:11.851Z
```

Operator answers (AskUserQuestion, 2026-12-09 ~15:30 CET):
- Release engine MUST accept `<release>-pre-<N>` tags (published helixconstitution-v74-pre-1 stays untouched); own reviewed PR.
- CodeGraph: full rebuild approved via codegraph_safe.sh after a fresh §9.2 backup, only when host load is low and the investigator's root-cause report is in; then verify and ask user to /mcp reconnect.
- Order: user does §11.4.185 manual QA -> tag helixconstitution-v74 -> Phase 7 LLM Catalog loop (update.sh from released v74, live rounds until no issue, both repos via PRs).
- 332 merged remote branches: leave, document; no remote deletions.
- Id handling not asked (4-question cap): default conservative, link collisions, never renumber.

**Why:** unblock autonomous work. **How to apply:** see [[project-operator-decisions-2026-12-09]].

## Later answers (2026-12-09 ~15:55)
- Version scheme: tag helixconstitution-v74, next cycle v75 (engine behaviour kept).
- Round limit: structural replacement with fresh 5-round budget applies AUTOMATICALLY to every future NO-GO at round 5; report afterwards.
- Ids: confirm defaults (link CON-681/CON-652 collisions, never renumber, next free id CON-2021, allocator N4 conservative default kept).
- CodeGraph full rebuild: wait for low load and the dynamic-limits fix, keep working, do not block the release on it.
