# Memory snapshot: project_operator_decisions_2026_11_17_evening

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: project_operator_decisions_2026_11_17_evening
description: "Operator answers 2026-11-17 ~16:10: cut v73.4 without CON-456, retest owed + PARTIAL-TOPOLOGY, load policy, SIGTERM old run"
metadata:
  node_type: memory
  type: project
```

Decisions (2026-11-17 evening, interactive):
- v73.4 cut WITHOUT CON-456; CON-456 data-loss class listed as a known gap first in the changelog, becomes v73.5.
- §11.4.40 retest: list as owed in the release entry, attach the full-topology PARTIAL-TOPOLOGY verdict; no engine closure_date vehicle before the cut.
- Load policy: reviews and fixers first; CON-409 mutation run resumes below load 50 (pause >50, stop >60); if not done at cut time record 280/409, 0 survivors, remainder owed.
- Old retest pid 2143807: SIGTERM that pid only (done ~16:12).

**How to apply:** see [[project_operator_decisions_2026_11_17_late]].
