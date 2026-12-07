# Release log — helixconstitution-v73.8

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T16:22:02Z |
| Status | active |

## Table of contents

- [Changes by type](#changes-by-type)
  - [Features (1)](#features-1)
  - [Fixes (1)](#fixes-1)
  - [Documentation (9)](#documentation-9)
  - [Chores and maintenance (2)](#chores-and-maintenance-2)
- [Full commit list (13 commits, newest first)](#full-commit-list-13-commits-newest-first)
- [Verification](#verification)

> Generated from git history by `scripts/release/release_changelog.py` — never typed by hand.

| Field | Value |
| --- | --- |
| Version | `helixconstitution-v73.8` |
| Commit | `1e302ccf44fa5d6e44cebb0d0a360be91e6507a1` |
| Date | 2026-12-04T15:12:03+01:00 |
| Previous release | `helixconstitution-v73.7` |
| Commits in range | 13 |
| Footprint | 110 files changed, 9518 insertions(+), 243 deletions(-) |
| Generated from | `HEAD` (the tag did not exist yet at generation time) |

## Changes by type

### Features (1)

- **release**: exhaustive release logs, 10 git providers, partial-provider safety — all proven (`fbc3ea39ba`)

### Fixes (1)

- **release**: GitVerse root cause was a trailing newline, and the exhaustive log was being discarded (`1f59f17641`)

### Documentation (9)

- **release**: helixconstitution-v73.8 evidence + open the helixconstitution-v73.9 cycle (`1e302ccf44`)
- provider table (all ten) in the release reference; CONTINUATION refreshed to Revision 11 (`4808659b31`)
- **release**: helixconstitution-v73.7 publish evidence (`e3cab1cffd`)
- **release**: helixconstitution-v73.7 publish evidence (`102c93d557`)
- **release**: helixconstitution-v73.7 publish evidence (`e4a40f9e4e`)
- **release**: helixconstitution-v73.7 publish evidence (`1a2f292abc`)
- **release**: helixconstitution-v73.7 publish evidence (`0e0b51268d`)
- **release**: helixconstitution-v73.7 publish evidence (`a7678f355b`)
- **release**: helixconstitution-v73.7 evidence + open the helixconstitution-v73.8 cycle (`d73a81d76e`)

### Chores and maintenance (2)

- **release**: helixconstitution-v73.8 (`7fa68731e2`)
- **release**: pre-release commit for helixconstitution-v73.8 (`34d8068ef5`)

## Full commit list (13 commits, newest first)

| Commit | Date | Subject |
| --- | --- | --- |
| `1e302ccf44` | 2026-12-04 | docs(release): helixconstitution-v73.8 evidence + open the helixconstitution-v73.9 cycle |
| `7fa68731e2` | 2026-12-04 | chore(release): helixconstitution-v73.8 |
| `34d8068ef5` | 2026-12-04 | chore(release): pre-release commit for helixconstitution-v73.8 |
| `4808659b31` | 2026-12-04 | docs: provider table (all ten) in the release reference; CONTINUATION refreshed to Revision 11 |
| `1f59f17641` | 2026-12-04 | fix(release): GitVerse root cause was a trailing newline, and the exhaustive log was being discarded |
| `e3cab1cffd` | 2026-12-04 | docs(release): helixconstitution-v73.7 publish evidence |
| `102c93d557` | 2026-12-04 | docs(release): helixconstitution-v73.7 publish evidence |
| `e4a40f9e4e` | 2026-12-04 | docs(release): helixconstitution-v73.7 publish evidence |
| `fbc3ea39ba` | 2026-12-04 | feat(release): exhaustive release logs, 10 git providers, partial-provider safety — all proven |
| `1a2f292abc` | 2026-12-04 | docs(release): helixconstitution-v73.7 publish evidence |
| `0e0b51268d` | 2026-12-04 | docs(release): helixconstitution-v73.7 publish evidence |
| `a7678f355b` | 2026-12-04 | docs(release): helixconstitution-v73.7 publish evidence |
| `d73a81d76e` | 2026-12-04 | docs(release): helixconstitution-v73.7 evidence + open the helixconstitution-v73.8 cycle |

## Verification

Every figure above is reproducible with:

```bash
git rev-parse helixconstitution-v73.8^{commit}
git log --oneline helixconstitution-v73.7..helixconstitution-v73.8 | wc -l
git diff --shortstat helixconstitution-v73.7..helixconstitution-v73.8
python3 scripts/release/release_changelog.py . helixconstitution-v73.8 --print | diff - docs/changelogs/helixconstitution-v73.8.md
```
