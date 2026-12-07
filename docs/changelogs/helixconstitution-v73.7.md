# Release log — helixconstitution-v73.7

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T16:22:02Z |
| Status | active |

## Table of contents

- [Changes by type](#changes-by-type)
  - [Features (1)](#features-1)
  - [Fixes (2)](#fixes-2)
  - [Documentation (4)](#documentation-4)
  - [Chores and maintenance (2)](#chores-and-maintenance-2)
- [Full commit list (9 commits, newest first)](#full-commit-list-9-commits-newest-first)
- [Verification](#verification)

> Generated from git history by `scripts/release/release_changelog.py` — never typed by hand.

| Field | Value |
| --- | --- |
| Version | `helixconstitution-v73.7` |
| Commit | `adeffba525addf3a762c49a81e4210185f896f24` |
| Date | 2026-12-04T14:13:19+01:00 |
| Previous release | `helixconstitution-v73.6` |
| Commits in range | 9 |
| Footprint | 99 files changed, 34832 insertions(+), 314 deletions(-) |

## Changes by type

### Features (1)

- **quality**: close the measured blockers — gate debt visible, exports real and enforced, breadth measured (`5dfa9afd1e`)

### Fixes (2)

- **release**: PREPARE order — every .md writer before the export pass, badges last (`9fbd8b07ec`)
- **release**: publisher payload defects found by publishing v73.6 — 7 of 8 platforms now live (`d00e1eab2e`)

### Documentation (4)

- **release**: helixconstitution-v73.6 publish evidence (`a5979c275b`)
- **release**: helixconstitution-v73.6 publish evidence (`6a52e41136`)
- **release**: helixconstitution-v73.6 publish evidence (`22c7aed0d6`)
- **release**: helixconstitution-v73.6 evidence + open the helixconstitution-v73.7 cycle (`df372fc99b`)

### Chores and maintenance (2)

- **release**: helixconstitution-v73.7 (`adeffba525`)
- **release**: helixconstitution-v73.7 (`c666d6d0de`)

## Full commit list (9 commits, newest first)

| Commit | Date | Subject |
| --- | --- | --- |
| `adeffba525` | 2026-12-04 | chore(release): helixconstitution-v73.7 |
| `9fbd8b07ec` | 2026-12-04 | fix(release): PREPARE order — every .md writer before the export pass, badges last |
| `c666d6d0de` | 2026-12-04 | chore(release): helixconstitution-v73.7 |
| `5dfa9afd1e` | 2026-12-04 | feat(quality): close the measured blockers — gate debt visible, exports real and enforced, breadth measured |
| `d00e1eab2e` | 2026-12-04 | fix(release): publisher payload defects found by publishing v73.6 — 7 of 8 platforms now live |
| `a5979c275b` | 2026-12-04 | docs(release): helixconstitution-v73.6 publish evidence |
| `6a52e41136` | 2026-12-04 | docs(release): helixconstitution-v73.6 publish evidence |
| `22c7aed0d6` | 2026-12-04 | docs(release): helixconstitution-v73.6 publish evidence |
| `df372fc99b` | 2026-12-04 | docs(release): helixconstitution-v73.6 evidence + open the helixconstitution-v73.7 cycle |

## Verification

Every figure above is reproducible with:

```bash
git rev-parse helixconstitution-v73.7^{commit}
git log --oneline helixconstitution-v73.6..helixconstitution-v73.7 | wc -l
git diff --shortstat helixconstitution-v73.6..helixconstitution-v73.7
python3 scripts/release/release_changelog.py . helixconstitution-v73.7 --print | diff - docs/changelogs/helixconstitution-v73.7.md
```
