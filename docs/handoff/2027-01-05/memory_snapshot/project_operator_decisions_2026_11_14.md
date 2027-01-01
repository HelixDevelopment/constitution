# Memory snapshot: project_operator_decisions_2026_11_14

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: operator-decisions-2026-11-14
description: "Operator decisions and storage setup of 2026-11-14 (guard vehicle parked, new volumes, scratch base)"
metadata:
  node_type: memory
  type: project
  originSessionId: 74ce2b36-bc1b-48fc-b31c-c523fed7b15e
  modified: 2026-11-14T20:04:11.307Z
```

- Guard vehicles (case-alt r4 NO-GO, PE+G1 r3) PARKED for v73.5 after 3 safety-classifier stops in a row (operator choice 2026-11-14). List as a gap in the v73.4 changelog; keep r4 bundle + REVIEW_r4.md (sha 5535bdb1) as evidence.
- New volumes mounted persistently (fstab): /mnt/DATA1TB (nvme, 870G) and /mnt/DATA7TB (7.3T). Work dirs /mnt/DATA*/claude-work/{scratch,tmp,gocache,archive}, mode 0700. New agent scratch + TMPDIR go on /mnt/DATA1TB/claude-work/. Go build cache (80G) copied to /mnt/DATA1TB/claude-work/gocache; old ~/.cache/go-build removed only after switch and no agent uses it.
- Earlier same day: sync-upstreams default on/online/bounded; v73.4 cut with GO vehicles only; review rounds until GO with fresh fixer+reviewer; classifier stops: report and ask each time.

**Why:** root fs was 93% full. **How to apply:** put heavy scratch on the new volumes; never move dirs running agents use.
