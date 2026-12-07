# Release log — backup/wip-review-pending-20261014-remedy_const_r5-20261116

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T16:22:02Z |
| Status | active |

## Table of contents

- [Changes by type](#changes-by-type)
  - [Other changes (2)](#other-changes-2)
- [Full commit list (2 commits, newest first)](#full-commit-list-2-commits-newest-first)
- [Verification](#verification)

> Generated from git history by `scripts/release/release_changelog.py` — never typed by hand.

| Field | Value |
| --- | --- |
| Version | `backup/wip-review-pending-20261014-remedy_const_r5-20261116` |
| Commit | `35504c98d712d256903615eab6464a53be464026` |
| Date | 2026-10-14T17:51:53+05:00 |
| Previous release | `backup/wip-review-pending-20261014-remedy_const_r4-20261116` |
| Commits in range | 2 |
| Footprint | 9 files changed, 613 insertions(+), 30 deletions(-) |

## Changes by type

### Other changes (2)

- core-literal test: consumer literal tokens as data, present-means-mandatory, fixture-consumer pair (`35504c98d7`)
- gates: consumer-side verdict-set checker for the covenant and credscan suites; (z) needs PAIR VALID (`e81fff2fc9`)

## Full commit list (2 commits, newest first)

| Commit | Date | Subject |
| --- | --- | --- |
| `35504c98d7` | 2026-10-14 | core-literal test: consumer literal tokens as data, present-means-mandatory, fixture-consumer pair |
| `e81fff2fc9` | 2026-10-14 | gates: consumer-side verdict-set checker for the covenant and credscan suites; (z) needs PAIR VALID |

## Verification

Every figure above is reproducible with:

```bash
git rev-parse backup/wip-review-pending-20261014-remedy_const_r5-20261116^{commit}
git log --oneline backup/wip-review-pending-20261014-remedy_const_r4-20261116..backup/wip-review-pending-20261014-remedy_const_r5-20261116 | wc -l
git diff --shortstat backup/wip-review-pending-20261014-remedy_const_r4-20261116..backup/wip-review-pending-20261014-remedy_const_r5-20261116
python3 scripts/release/release_changelog.py . backup/wip-review-pending-20261014-remedy_const_r5-20261116 --print | diff - docs/changelogs/backup_wip-review-pending-20261014-remedy_const_r5-20261116.md
```
