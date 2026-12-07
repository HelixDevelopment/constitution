# Release log — helixconstitution-v73.6

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T16:22:02Z |
| Status | active |

## Table of contents

- [Changes by type](#changes-by-type)
  - [Features (5)](#features-5)
  - [Fixes (3)](#fixes-3)
  - [Documentation (1)](#documentation-1)
  - [Chores and maintenance (8)](#chores-and-maintenance-8)
- [Full commit list (17 commits, newest first)](#full-commit-list-17-commits-newest-first)
- [Verification](#verification)

> Generated from git history by `scripts/release/release_changelog.py` — never typed by hand.

| Field | Value |
| --- | --- |
| Version | `helixconstitution-v73.6` |
| Commit | `553e82cc480317dc136dbe02eb6bcef01e5a8f24` |
| Date | 2026-12-04T13:18:10+01:00 |
| Previous release | `helixconstitution-v73.5` |
| Commits in range | 17 |
| Footprint | 87 files changed, 3362 insertions(+), 393 deletions(-) |

## Changes by type

### Features (5)

- **release**: one release command for every project — engine + shim + /release, with consent and fallbacks (`b1d54317bf`)
- **release**: GitVerse implemented to its real contract; the remaining block is the gateway, not the token (`bce69b4cb8`)
- **release**: real GitFlic publishing — api.gitflic.ru, `token` auth, /project/.../release (`fc5d5bb725`)
- **release**: --platforms filter and --publish-only, so one platform can be re-published without cutting a version (`4fc7b89522`)
- **release**: one triggerable command — commits, prepares, validates, tags, publishes everywhere, opens the next cycle (`ab3e4afbb8`)

### Fixes (3)

- **release**: the PREPARE phase called tools that do not take those flags — found by running it (`afdc785b9c`)
- **release**: the tagger requires the tag heading FIRST — CHANGELOG surgery as a tested tool (`5456f1c5ae`)
- **release**: close every finding of the independent review — one blocking, six important, eight minor (`cfefe8172c`)

### Documentation (1)

- **changelog**: record the measured release publication for v73.5 (`73f421540c`)

### Chores and maintenance (8)

- **release**: helixconstitution-v73.6 (`553e82cc48`)
- **release**: pre-release commit for helixconstitution-v73.6 (`eda18f2c1f`)
- **release**: helixconstitution-v73.6 (`ffef9d3a7c`)
- **release**: pre-release commit for helixconstitution-v73.6 (`581f793760`)
- **release**: helixconstitution-v73.6 (`b6b72a14b7`)
- **release**: pre-release commit for helixconstitution-v73.6 (`ad4a4bbbd9`)
- **release**: helixconstitution-v73.6 (`bbbcf9a6bc`)
- **release**: pre-release commit for helixconstitution-v73.6 (`679e8274de`)

## Full commit list (17 commits, newest first)

| Commit | Date | Subject |
| --- | --- | --- |
| `553e82cc48` | 2026-12-04 | chore(release): helixconstitution-v73.6 |
| `eda18f2c1f` | 2026-12-04 | chore(release): pre-release commit for helixconstitution-v73.6 |
| `ffef9d3a7c` | 2026-12-04 | chore(release): helixconstitution-v73.6 |
| `581f793760` | 2026-12-04 | chore(release): pre-release commit for helixconstitution-v73.6 |
| `b6b72a14b7` | 2026-12-04 | chore(release): helixconstitution-v73.6 |
| `ad4a4bbbd9` | 2026-12-04 | chore(release): pre-release commit for helixconstitution-v73.6 |
| `afdc785b9c` | 2026-12-04 | fix(release): the PREPARE phase called tools that do not take those flags — found by running it |
| `5456f1c5ae` | 2026-12-04 | fix(release): the tagger requires the tag heading FIRST — CHANGELOG surgery as a tested tool |
| `bbbcf9a6bc` | 2026-12-04 | chore(release): helixconstitution-v73.6 |
| `679e8274de` | 2026-12-04 | chore(release): pre-release commit for helixconstitution-v73.6 |
| `cfefe8172c` | 2026-12-04 | fix(release): close every finding of the independent review — one blocking, six important, eight minor |
| `b1d54317bf` | 2026-12-04 | feat(release): one release command for every project — engine + shim + /release, with consent and fallbacks |
| `bce69b4cb8` | 2026-12-04 | feat(release): GitVerse implemented to its real contract; the remaining block is the gateway, not the token |
| `fc5d5bb725` | 2026-12-04 | feat(release): real GitFlic publishing — api.gitflic.ru, `token` auth, /project/.../release |
| `4fc7b89522` | 2026-12-04 | feat(release): --platforms filter and --publish-only, so one platform can be re-published without cutting a version |
| `ab3e4afbb8` | 2026-12-04 | feat(release): one triggerable command — commits, prepares, validates, tags, publishes everywhere, opens the next cycle |
| `73f421540c` | 2026-12-04 | docs(changelog): record the measured release publication for v73.5 |

## Verification

Every figure above is reproducible with:

```bash
git rev-parse helixconstitution-v73.6^{commit}
git log --oneline helixconstitution-v73.5..helixconstitution-v73.6 | wc -l
git diff --shortstat helixconstitution-v73.5..helixconstitution-v73.6
python3 scripts/release/release_changelog.py . helixconstitution-v73.6 --print | diff - docs/changelogs/helixconstitution-v73.6.md
```
