# Memory snapshot: project_operator_decision_2026_12_20_release_when_qa_ready

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: project-operator-decision-2026-12-20-release-when-qa-ready
description: Operator 2026-12-20 - tag full production v74 as soon as the version is fully manual-QA-ready; do not wait for manual QA to finish
metadata:
  node_type: memory
  type: project
  originSessionId: 066cc9de-ff92-4078-a7fe-a599e20fe3b3
  modified: 2026-12-20T11:50:37.380Z
```

Operator said (2026-12-20 12:50 CET): "You can release full prod. version as soon as version is fully manual qa ready!"

**Why:** speed to production; manual QA runs on builds from main and confirms the release afterwards (§11.4.288 decision (1), §11.4.290).

**How to apply:** when the QA-ready bar holds (§11.4.40 retest green, 98-item bar per decisions, §11.4.236 readiness verdict, manual QA catalogue ready), cut and publish `helixconstitution-v74` without waiting for the operator's QA to complete; changelog lists VERIFIED / PROVISIONAL / REOPENED / OVERDUE separately (§11.4.290(G)); manual QA findings become v75 scope. Never relax the seams themselves (retest, readiness verdict, no open huge blocker, parity on every upstream). See [[project_operator_decisions_2026_12_16]].
