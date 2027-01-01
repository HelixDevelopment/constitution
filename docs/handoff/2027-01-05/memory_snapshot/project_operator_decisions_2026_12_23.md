# Memory snapshot: project_operator_decisions_2026_12_23

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: operator-decisions-2026-12-23
description: "Operator answers 2026-12-23 on 800 B2 test, env passthrough, CON-668, huge-blockers file"
metadata:
  node_type: memory
  type: project
  originSessionId: e6360c57-1676-4907-adef-c06e287136dc
  modified: 2026-12-23T15:18:12.863Z
```

Genuine answers (2026-12-23 ~16:20):
- 800 B2: update the test to expect relinking (CON-655 behaviour stays).
- Env-only retest failures: add env passthrough to the retest launch (not SKIP).
- CON-668: NOT an L7 invariant; provisional class, listed in changelog.
- huge_blockers.tsv: operator states no huge blocker is open; write header-only file via PR.

**Why:** unblock V74 retest and tag. **How to apply:** PR task/v74-operator-decisions-1223 carries them; still open: tokens, CON-574 rotation, remint test, landing_drift allowlist, helper modules.
