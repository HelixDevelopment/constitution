# Memory snapshot: project_operator_decisions_2026_11_11

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: operator-decisions-2026-11-11
description: "Interactive answers of 2026-11-11 unblocking rounds, disk reclaim, release class, QA waiver, lock acceptance, hook install"
metadata:
  node_type: memory
  type: project
  originSessionId: 74ce2b36-bc1b-48fc-b31c-c523fed7b15e
  modified: 2026-11-11T14:37:43.687Z
```

Operator answered interactive questions on 2026-11-11 (genuine user input):
- Review rounds past R_max: keep running until GO, each round past 5 STRUCTURAL (CON-030/033/046).
- Disk: approved deleting 12 old scratch clones, podman image prune, podman volume prune, tiny temp files; user runs `sudo journalctl --vacuum-size=500M` themself.
- CON-146/147/158 -> In progress. CON-172 closed as duplicate of CON-211 (2026-11-06 instruction confirmed as the §11.4.66 decision).
- v73.4: PROVISIONAL pre-release; retest default tier then --include-heavy on final main BEFORE tagging; skip vasic-digital GitHub release (404) and record gap; §11.4.271 waiver authoriser milosvasic, 30 days, recorded only after work lands; one consolidated CHANGELOG entry at release.
- CON-235: fail closed on symlinked lock. CON-033 lock rows: agent may run --accept-excluded-change after reviewer GO. Pin-gate hook: agent installs in live checkout after CON-046 landing. Live checkout: ff-only pull when settled and clean.
- Codegraph vendor/ undecidable ownership: allow and log. PR mode stays direct ff-only. Register dash-run item and SKIP-pin items.

**Why:** unblock all operator-blocked items. **How to apply:** treat as recorded decisions; landers record them in tracker (docs/operator_decisions/2026-11-11_relayed_decisions.md).
