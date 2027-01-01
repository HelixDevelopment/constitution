# Memory snapshot: project_operator_decision_2026_11_16_release_then_qa

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: project-operator-decision-2026-11-16-release-then-qa
description: Operator order 2026-11-16 23:07: run fully automated testing of everything, then release; manual QA happens AFTER the final release
metadata:
  type: project
```

Operator order (2026-11-16 23:07 CET, genuine user message): "Do fully automated testing of everything (all 4 points) waiting for us and release! We will be testing everything manually / QA-ing it all after production final release is done (released)!"

**Why:** wants release now on automated evidence; manual QA (§11.4.185) follows the release instead of preceding it.
**How to apply:** run full automated tests (retest default tier then --include-heavy --allow-topology-gaps, CON-409 mutation run, CON-046 screens) on final main, then cut the release. Labelling stays honest (§11.4.290): evidence is automated/gate-logic, so the changelog says PROVISIONAL / not manually QA'd; never call it verified. L1/L6/L7 are never waived. "all 4 points" was read as the four groups of my last status answer (on main / in review / still to do / needs you) - UNCONFIRMED.
