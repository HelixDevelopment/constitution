# Memory snapshot: project_operator_decisions_2026_12_16

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: project-operator-decisions-2026-12-16
description: "Operator answers 2026-12-16 unblocking v74 — allocator in v74, 98-item bar, SLSA L2 precondition, PSI policy, P1, delivery, cleanup"
metadata:
  node_type: memory
  type: project
  originSessionId: 60300401-bd79-48f6-8844-a0d73733af50
  modified: 2026-12-16T04:34:19.414Z
```

Answers given 2026-12-16 (AskUserQuestion):
- id allocator ships in v74 (lands first, then re-key hand-minted ids, file owed items, land task/release-accept-pre-n).
- Production-class bar = 98 items (SCOPE_DECISION.md), not 34.
- CON-641 (SLSA L2) stays a precondition of the v74 production tag.
- Scheduler on unreadable PSI/loadavg: fail CLOSED on memory ceiling, log-and-continue for others.
- Calibration promotion rule (P1, §11.4.285) = own critical item, fixed in v74 before the tag.
- PR delivery always; disable the Auto-commit mechanism for main.
- Remove 3 empty paired_*.norm files and docs/workable_items.db.bak-con678 via PR; demote the 31 stale In-progress rows to Queued.

**Why:** unblock everything after "how close are we to release".
**How to apply:** treat as standing decisions; the 98-item bar and SLSA L2 mean the production tag is far off.
