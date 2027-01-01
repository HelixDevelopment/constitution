# Memory snapshot: project_operator_decisions_2026_11_15

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: operator-decisions-2026-11-15
description: "Operator decisions of 2026-11-15 (waiver gate equivalence, m3w, mutation run, live checkout, Jev rc75, release timing, excluded locks)"
metadata:
  node_type: memory
  type: project
  originSessionId: 74ce2b36-bc1b-48fc-b31c-c523fed7b15e
  modified: 2026-11-16T07:09:06.197Z
```

- Waiver gate R12-2 equivalence: operator answered "All of it!" to NFC / NFKC / NFKC+confusable-skeleton; orchestrator read it as the strictest (NFKC + UTS#39 skeleton) and told the CON-046 fixer; interpretation, not verbatim intent.
- m3w unreachable: release with MIRROR-LAG, ff-only push when reachable.
- Full ~8h release-mutation run (CON-409): before the v73.4 tag, in background.
- Live checkout /home/milosvasic/Projects/constitution: ff-only pull at FINAL wrap-up only (then install pin-gate hook after CON-046 lands).
- Jev R10-3: a refused start (rc 75) never marks the unit constitution-started.
- Release timing: cut when the queue drains. Parked guards (case-alt, PE+G1, idguard r9) stay parked for v73.5.
- Disk: only approved steps (GOCACHE switch + delete old cache; archive verified evidence).
- Excluded lock: multiforge lib.sh row accepted via --accept-excluded-change after review GO; old tracker-intake pack tools (v6/v7 leak_scan_mutations.py, v8 leak_scan_test.py) excluded with recorded reason, accepted after review GO.
- Safety-classifier stop on inline bash -c: resume with measurements via script files.

**Why:** unblock the v73.4 queue. **How to apply:** relay to landers/fixers; list parked items as gaps in the changelog.
