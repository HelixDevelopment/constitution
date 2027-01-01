# Memory snapshot: project_operator_decisions_2026_12_20

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: project-operator-decisions-2026-12-20
description: Operator answers 2026-12-20 on v74 QA-ready bar, tag order, CON-641, release path, release class
metadata:
  type: project
```

Answers via AskUserQuestion (2026-12-20, relayed): v74 QA-ready = SMALLER bar (proposal docs/mission/v74/BAR_RECONCILE_PROPOSAL.md approved as proposed, six promotion candidates stay provisional, remaining open items PROVISIONAL in changelog, move to v75); tag first, human QA confirms after; CON-641/HLBA-2 replaced by manual release-notes step and dropped from bar; release path = land S2 (-pre-N fix, task/release-accept-pre-n) and use the engine; tag-first = opt-in flag --qa-after-tag (task/release-tag-before-qa), not default; production declared provisional-eligible release class for v74 only.

**Why:** speed to production per [[project_operator_decision_2026_12_20_release_when_qa_ready]].
**How to apply:** engine change needs positive Opus review before landing; huge-blocker register (docs/qa/release-evidence/huge_blockers.tsv) must be written by a human before the cut; D5-D8 (GitVerse leg, operator acts CON-498/574/645, §11.4.298 state) still open.
