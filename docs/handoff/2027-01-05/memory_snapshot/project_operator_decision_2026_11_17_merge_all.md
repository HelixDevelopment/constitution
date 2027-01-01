# Memory snapshot: project_operator_decision_2026_11_17_merge_all

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: operator-decision-2026-11-17-merge-all
description: "Operator chose to merge all open PRs (#14-#23) as PROVISIONAL with findings listed, then cut v73.4"
metadata:
  node_type: memory
  type: project
  originSessionId: 74ce2b36-bc1b-48fc-b31c-c523fed7b15e
  modified: 2026-11-17T20:06:18.927Z
```

2026-11-17 ~21:05 (interactive answer): merge ALL open PRs via merge commits as PROVISIONAL, every unresolved finding filed as a tracked follow-up (dedupe first, §11.4.214). Overrides the "non-minor findings block merge" rule for this release only. Stopped fixers' staged scratch work is committed only if gates pass; otherwise listed as owed. After merge, cut v73.4 PROVISIONAL from the new main. All background jobs must be stopped before session end.

**Why:** operator wants everything on main tonight and to leave the session.
**How to apply:** lander agent merges serially with `gh pr merge --merge`, changelog lists known gaps (CON-456 data-loss class first).
