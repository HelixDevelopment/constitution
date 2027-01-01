# Memory snapshot: project_operator_decisions_2026_12_20_pm

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: project_operator_decisions_2026_12_20_pm
description: "2026-12-20 evening operator answers: install.sh refuse on main, allocator +3 rounds, checklist parked, D5 skip GitVerse, engine-written QA record approved, qa-after-tag default"
metadata:
  node_type: memory
  type: project
  originSessionId: 066cc9de-ff92-4078-a7fe-a599e20fe3b3
  modified: 2026-12-20T18:06:49.174Z
```

Answers to AskUserQuestion on 2026-12-20 (relayed):
- CON-650: install.sh refuses on main (exit 68), docs use tag-URL + published digest; release engine writes digest at tag time (owed item).
- Allocator slice 4a: one more round, cap 3 (recorded decision under §11.4.276(H.5)).
- Pre-review checklist: parked until after v74.
- D5: skip the GitVerse release leg for v74.
- Engine-written §11.4.185 QA record: approved under §11.4.66 (approval FILE docs/qa/release-evidence/engine-written-qa-approval.txt still has to be created with real approved-by/decision fields by the operator; agents must not fabricate it).
- Make `--qa-after-tag` the default release path.

**Why:** unblock the v74 tag path. **How to apply:** tag-before-QA engine branch needs the default flipped (small follow-up) after its round-3 review; do not write the approval file myself.
