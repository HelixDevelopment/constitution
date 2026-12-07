# Release log — helixconstitution-v72.1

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
  - [Chores and maintenance (1)](#chores-and-maintenance-1)
  - [Other changes (6)](#other-changes-6)
- [Full commit list (9 commits, newest first)](#full-commit-list-9-commits-newest-first)
- [Verification](#verification)

> Generated from git history by `scripts/release/release_changelog.py` — never typed by hand.

| Field | Value |
| --- | --- |
| Version | `helixconstitution-v72.1` |
| Commit | `6374feb7fa93b40d47d0c9e739cd2cd593befcc6` |
| Date | 2026-10-28T15:47:12+01:00 |
| Previous release | `helixconstitution-v72` |
| Commits in range | 9 |
| Footprint | 1039 files changed, 10866 insertions(+), 315913 deletions(-) |

## Changes by type

### Features (1)

- **credscan**: counts-only credential-shape scanner with baseline ratchet and low-priority check timer (`13e08bb894`)

### Fixes (1)

- **release**: v72.1 review round 1 - suite default-root test, UNCONFIRMED wording, stale comments (`6374feb7fa`)

### Chores and maintenance (1)

- **release**: v72.1 - hub engine pins, propagation-family fixes, jev manual wording (`5ec1787ade`)

### Other changes (6)

- cascade: fix(constitution): re-pin claude_toolkit to published v1.33.1, changelog for the Markdown-only amendment and landing, gitlink-on-remote hardening, codegraph health skip, dispatch-tier test pin (`511b3a4f68`)
- cascade: fix(constitution): review round 1 - nested pins back to published v72 commits, gitlink-on-remote class guard, jev summary mode default, README history and v72 test comments restored (`cae32f83e3`)
- cascade: docs(constitution): README readiness badge recomputed after the v72 merge (`ebbace639c`)
- cascade: chore(constitution): merge upstream v72 on top of the v71 landing, keep optimistic-done anchor as 11.4.290, re-rotate status-summary cells and regenerate index, catalog and facts (`745d23fc48`)
- cascade: feat(constitution): complete v71 merge, land optimistic-done anchor 11.4.290, status-summary archive and ratchet, codegraph hardening, catalog and workable-items updates (`09dacd68a5`)
- cascade: chore(docs): Markdown-only docs - formats export OFF by default, remove generated PDF/HTML/DOCX exports (`a24b7626cf`)

## Full commit list (9 commits, newest first)

| Commit | Date | Subject |
| --- | --- | --- |
| `6374feb7fa` | 2026-10-28 | fix(release): v72.1 review round 1 - suite default-root test, UNCONFIRMED wording, stale comments |
| `5ec1787ade` | 2026-10-28 | chore(release): v72.1 - hub engine pins, propagation-family fixes, jev manual wording |
| `13e08bb894` | 2026-10-28 | feat(credscan): counts-only credential-shape scanner with baseline ratchet and low-priority check timer |
| `511b3a4f68` | 2026-10-28 | cascade: fix(constitution): re-pin claude_toolkit to published v1.33.1, changelog for the Markdown-only amendment and landing, gitlink-on-remote hardening, codegraph health skip, dispatch-tier test pin |
| `cae32f83e3` | 2026-10-28 | cascade: fix(constitution): review round 1 - nested pins back to published v72 commits, gitlink-on-remote class guard, jev summary mode default, README history and v72 test comments restored |
| `ebbace639c` | 2026-10-28 | cascade: docs(constitution): README readiness badge recomputed after the v72 merge |
| `745d23fc48` | 2026-10-28 | cascade: chore(constitution): merge upstream v72 on top of the v71 landing, keep optimistic-done anchor as 11.4.290, re-rotate status-summary cells and regenerate index, catalog and facts |
| `09dacd68a5` | 2026-10-27 | cascade: feat(constitution): complete v71 merge, land optimistic-done anchor 11.4.290, status-summary archive and ratchet, codegraph hardening, catalog and workable-items updates |
| `a24b7626cf` | 2026-10-26 | cascade: chore(docs): Markdown-only docs - formats export OFF by default, remove generated PDF/HTML/DOCX exports |

## Verification

Every figure above is reproducible with:

```bash
git rev-parse helixconstitution-v72.1^{commit}
git log --oneline helixconstitution-v72..helixconstitution-v72.1 | wc -l
git diff --shortstat helixconstitution-v72..helixconstitution-v72.1
python3 scripts/release/release_changelog.py . helixconstitution-v72.1 --print | diff - docs/changelogs/helixconstitution-v72.1.md
```
