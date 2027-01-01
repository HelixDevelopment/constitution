# Memory snapshot: project_operator_decisions_2026_11_17

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: project_operator_decisions_2026_11_17
description: "Operator answers 2026-11-17 for the unattended 10-12h window (F6, intake landing, submodule init, checker scope)"
metadata:
  node_type: memory
  type: project
  originSessionId: 74ce2b36-bc1b-48fc-b31c-c523fed7b15e
  modified: 2026-11-17T09:08:47.028Z
```

Decisions (2026-11-17, answered via interactive question):
- Release-machinery CON-516 F6 (push URL option injection): narrow dispatch, allowlist validation, pure validation tests, NO exploit test; stack stays out of v73.4 until reviewed GO.
- Tracker-intake landing: DUP-HEAD CON-536 vs main CON-445 -> link to CON-262 (no new id); mask the 133 identity hits (home path/user name) in round 1/3/4 evidence logs before landing, archive originals to /mnt/DATA7TB/claude-work/archive.
- Retest: authorised submodule init in a SCRATCH clone only (never the live checkout) for a full-topology retest.
- CON-521 checker: pandoc markdown-export reader (CommonMark 0.31.2) IS in scope alongside markdown-it-py; loop to GO with no round cap; non-GO vehicles become v73.5 gaps.

**Why:** unblock agents for an unattended 10-12h window.
**How to apply:** pass these to the lander and fixers; see [[project_operator_decisions_2026_11_16_night]].
