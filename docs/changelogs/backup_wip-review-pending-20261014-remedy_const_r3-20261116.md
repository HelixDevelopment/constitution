# Release log — backup/wip-review-pending-20261014-remedy_const_r3-20261116

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T16:22:02Z |
| Status | active |

## Table of contents

- [Changes by type](#changes-by-type)
  - [Other changes (3)](#other-changes-3)
- [Full commit list (3 commits, newest first)](#full-commit-list-3-commits-newest-first)
- [Verification](#verification)

> Generated from git history by `scripts/release/release_changelog.py` — never typed by hand.

| Field | Value |
| --- | --- |
| Version | `backup/wip-review-pending-20261014-remedy_const_r3-20261116` |
| Commit | `4434781a5c0dd4d50d14f5d0228c5f12ef4d352d` |
| Date | 2026-10-14T15:11:55+05:00 |
| Previous release | `backup/wip-review-pending-20261014-remedy_const_r2-20261116` |
| Commits in range | 3 |
| Footprint | 13 files changed, 474 insertions(+), 256 deletions(-) |

## Changes by type

### Other changes (3)

- gates(index-fresh): drop the untested regenerate_if_stale.sh; the gate header states the only landed stage (`4434781a5c`)
- credscan suite: run the AKIA-literal-free and core-literal sub-suites; widen the literal class; genericise its remaining members (`ef3ad26476`)
- gates(propagation): test the compact-index / H2 engine branches — fixtures 9-18, six engine-mutant pairs wired into the suite, carrier-target restriction (`5bf788b705`)

## Full commit list (3 commits, newest first)

| Commit | Date | Subject |
| --- | --- | --- |
| `4434781a5c` | 2026-10-14 | gates(index-fresh): drop the untested regenerate_if_stale.sh; the gate header states the only landed stage |
| `ef3ad26476` | 2026-10-14 | credscan suite: run the AKIA-literal-free and core-literal sub-suites; widen the literal class; genericise its remaining members |
| `5bf788b705` | 2026-10-14 | gates(propagation): test the compact-index / H2 engine branches — fixtures 9-18, six engine-mutant pairs wired into the suite, carrier-target restriction |

## Verification

Every figure above is reproducible with:

```bash
git rev-parse backup/wip-review-pending-20261014-remedy_const_r3-20261116^{commit}
git log --oneline backup/wip-review-pending-20261014-remedy_const_r2-20261116..backup/wip-review-pending-20261014-remedy_const_r3-20261116 | wc -l
git diff --shortstat backup/wip-review-pending-20261014-remedy_const_r2-20261116..backup/wip-review-pending-20261014-remedy_const_r3-20261116
python3 scripts/release/release_changelog.py . backup/wip-review-pending-20261014-remedy_const_r3-20261116 --print | diff - docs/changelogs/backup_wip-review-pending-20261014-remedy_const_r3-20261116.md
```
