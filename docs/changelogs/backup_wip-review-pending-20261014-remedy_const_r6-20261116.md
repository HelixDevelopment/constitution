# Release log — backup/wip-review-pending-20261014-remedy_const_r6-20261116

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T16:22:02Z |
| Status | active |

## Table of contents

- [Changes by type](#changes-by-type)
  - [Other changes (1)](#other-changes-1)
- [Full commit list (1 commits, newest first)](#full-commit-list-1-commits-newest-first)
- [Verification](#verification)

> Generated from git history by `scripts/release/release_changelog.py` — never typed by hand.

| Field | Value |
| --- | --- |
| Version | `backup/wip-review-pending-20261014-remedy_const_r6-20261116` |
| Commit | `df0a64d1f704a6f592d328b27ff2593d46b20eb0` |
| Date | 2026-10-14T21:36:38+05:00 |
| Previous release | `backup/wip-review-pending-20261014-remedy_const_r5-20261116` |
| Commits in range | 1 |
| Footprint | 5 files changed, 378 insertions(+), 180 deletions(-) |

## Changes by type

### Other changes (1)

- verdict-set checker: one rule id per rule, each pinned by an isolating fixture and a switch-off mutant; named entries always required; inner modes announced and refused (`df0a64d1f7`)

## Full commit list (1 commits, newest first)

| Commit | Date | Subject |
| --- | --- | --- |
| `df0a64d1f7` | 2026-10-14 | verdict-set checker: one rule id per rule, each pinned by an isolating fixture and a switch-off mutant; named entries always required; inner modes announced and refused |

## Verification

Every figure above is reproducible with:

```bash
git rev-parse backup/wip-review-pending-20261014-remedy_const_r6-20261116^{commit}
git log --oneline backup/wip-review-pending-20261014-remedy_const_r5-20261116..backup/wip-review-pending-20261014-remedy_const_r6-20261116 | wc -l
git diff --shortstat backup/wip-review-pending-20261014-remedy_const_r5-20261116..backup/wip-review-pending-20261014-remedy_const_r6-20261116
python3 scripts/release/release_changelog.py . backup/wip-review-pending-20261014-remedy_const_r6-20261116 --print | diff - docs/changelogs/backup_wip-review-pending-20261014-remedy_const_r6-20261116.md
```
