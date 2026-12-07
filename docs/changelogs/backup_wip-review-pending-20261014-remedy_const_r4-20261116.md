# Release log — backup/wip-review-pending-20261014-remedy_const_r4-20261116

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
| Version | `backup/wip-review-pending-20261014-remedy_const_r4-20261116` |
| Commit | `d5a16d92c872339a2658d24d57f731f5fb3267e1` |
| Date | 2026-10-14T16:30:45+05:00 |
| Previous release | `backup/wip-review-pending-20261014-remedy_const_r3-20261116` |
| Commits in range | 3 |
| Footprint | 7 files changed, 596 insertions(+), 37 deletions(-) |

## Changes by type

### Other changes (3)

- core-literal test: the class is built from the consumer's own regexes read at test time; tracker prefixes as a word (`d5a16d92c8`)
- credscan suite: sub-suite verdict reads two channels; paired wiring mutation test as sub-case (z) (`c7185e6c27`)
- gates(propagation): pair the suite's failure accounting with a mutation test, wired as a gates-mode entry (`9a6f58c658`)

## Full commit list (3 commits, newest first)

| Commit | Date | Subject |
| --- | --- | --- |
| `d5a16d92c8` | 2026-10-14 | core-literal test: the class is built from the consumer's own regexes read at test time; tracker prefixes as a word |
| `c7185e6c27` | 2026-10-14 | credscan suite: sub-suite verdict reads two channels; paired wiring mutation test as sub-case (z) |
| `9a6f58c658` | 2026-10-14 | gates(propagation): pair the suite's failure accounting with a mutation test, wired as a gates-mode entry |

## Verification

Every figure above is reproducible with:

```bash
git rev-parse backup/wip-review-pending-20261014-remedy_const_r4-20261116^{commit}
git log --oneline backup/wip-review-pending-20261014-remedy_const_r3-20261116..backup/wip-review-pending-20261014-remedy_const_r4-20261116 | wc -l
git diff --shortstat backup/wip-review-pending-20261014-remedy_const_r3-20261116..backup/wip-review-pending-20261014-remedy_const_r4-20261116
python3 scripts/release/release_changelog.py . backup/wip-review-pending-20261014-remedy_const_r4-20261116 --print | diff - docs/changelogs/backup_wip-review-pending-20261014-remedy_const_r4-20261116.md
```
