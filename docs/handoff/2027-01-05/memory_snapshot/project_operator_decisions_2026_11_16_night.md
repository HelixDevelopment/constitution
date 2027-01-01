# Memory snapshot: project_operator_decisions_2026_11_16_night

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: project-operator-decisions-2026-11-16-night
description: Answers 2026-11-16 23:50: release class, landing mode, verification jobs, squash practice
metadata:
  type: project
```

Answers to four interactive questions (2026-11-16 ~23:50 CET):
1. Release class: v73.4 is a PRE-RELEASE, PROVISIONAL (--prerelease on every forge); changelog lists verified/provisional/overdue separately; manual QA after release.
2. Landing mode for the rest of this release queue: fast-forward push (no PRs); PR mode only after the release.
3. 29 Ready-for-testing items: land CON-423 + the 29-item vehicle, record real job entries, list them provisional/overdue in the changelog; no scheduler built now (file for v73.5).
4. CON-486 squash practice: merge commits only from now on (reviewed head stays an ancestor); existing squashes stay as history, no rewrite.

**Why:** unblock 10-12 h autonomous work.
**How to apply:** use in all landing/release steps; supersedes earlier open questions on these four points. Related: [[project-operator-decision-2026-11-16-release-then-qa]].

## Second batch (2026-11-16 ~23:55 CET)
5. Cut timing: cut v73.4 AS SOON AS THE SAFE SET IS LANDED (work already at GO + reviewed bundles); looping vehicles (CON-423, sync-upstreams, CON-046 etc. if not at GO) become v73.5 and are listed as gaps.
6. CON-409 ~8h mutation run: start on a near-final snapshot of main in parallel once the safe set landed; later tracker/docs/generated-only landings do not invalidate; code changes after the snapshot re-tested for affected area; tag records the exact main covered.
7. Forges: push tag everywhere; releases only where proven (GitHub both orgs, GitLab x2, m3w, GitFlic); enable Codeberg releases via forge.sh; GitVerse try the write once, record SKIPPED/UNCONFIRMED if it fails; never fake success.
8. CON-264 is the right item for the TMPDIR follow-up; file test_io_trace_build_map_r6_regression.sh (unshare uid_map) as its own Low item.
