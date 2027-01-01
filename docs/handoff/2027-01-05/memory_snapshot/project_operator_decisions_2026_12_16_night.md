# Memory snapshot: project_operator_decisions_2026_12_16_night

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: project-operator-decisions-2026-12-16-night
description: "Evening answers: mask tracker values via engine, rebuild binary -trimpath, guard commit cmds, scheduler exit 2, version floors, keep name/e-mails"
metadata:
  node_type: memory
  type: project
  originSessionId: 60300401-bd79-48f6-8844-a0d73733af50
  modified: 2026-12-16T22:16:17.110Z
```

Operator answers given 2026-12-16 23:15 CET (AskUserQuestion):
- Old tracker values holding the local account name: mask through the workable-items engine with history rows, so tracker files need no gate pins.
- Tracked binary `scripts/workable-items/bin/workable-items`: rebuild with `-trimpath` and commit.
- project_toolkit `commit` / `commit-fully`: add a guard so they refuse to run on `main` in the constitution repo (keep the uncommitted edits there).
- Calibration scheduler with unreadable memory pressure: exit 2 (visible unit failure).
- Id allocator floors (SQLite 3.37, git 2.44, Python 3.11): accepted for v74.
- Operator display name and two e-mail addresses in 5 tracked files: keep them.

**Why:** unblocks path masking (CON-584), the scheduler change and the auto-commit problem.
**How to apply:** do not re-ask these. See [[project-operator-decisions-2026-12-16]].
