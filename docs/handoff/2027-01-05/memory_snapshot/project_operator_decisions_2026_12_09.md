# Memory snapshot: project_operator_decisions_2026_12_09

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: project-operator-decisions-2026-12-09
description: Operator answers 2026-12-09: path masking, id allocator, cleanup scope, residuals, fork account, round-limit default, hermetic live policy, Codeberg skipped
metadata:
  type: project
```

- Mask local-username /home/... paths in docs via new commits (no history rewrite).
- Id allocator (D-27) first, then re-mint anchor and owed items above the highest id seen (CON-691).
- Log-file item: operator decision recorded in the private list.
- Cleanup approved: delete only branches fully merged into main (no unique commits) and listed scratch dirs, via safe deletes; vehicles with unique commits stay.
- Kimi residuals and old Pi auth-hash branches: accept and document (decision owner operator); branches stay unpushed.
- Third-party forks/issues/PRs: only with the milos85vasic GitHub account under the vasic-digital organization.
- Round limit NO-GO default: structural replacement item with fresh 5-round budget.
- Live runs: stay hermetic until harness has GO and operator names a window.
- Codeberg skipped until full V74 release (operator clears quota; tag helixconstitution-v74-pre-1 missing there).
**Why:** operator wants nothing blocked. **How to apply:** act on these without re-asking.
