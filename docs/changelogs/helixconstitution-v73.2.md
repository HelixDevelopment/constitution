# Release log — helixconstitution-v73.2

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T16:22:02Z |
| Status | active |

## Table of contents

- [Changes by type](#changes-by-type)
  - [Features (2)](#features-2)
  - [Fixes (4)](#fixes-4)
  - [Documentation (1)](#documentation-1)
  - [Other changes (3)](#other-changes-3)
- [Full commit list (10 commits, newest first)](#full-commit-list-10-commits-newest-first)
- [Verification](#verification)

> Generated from git history by `scripts/release/release_changelog.py` — never typed by hand.

| Field | Value |
| --- | --- |
| Version | `helixconstitution-v73.2` |
| Commit | `92a9ecf8742486596e1a2d178ea2ffe8e251ae74` |
| Date | 2026-11-03T14:26:15+01:00 |
| Previous release | `helixconstitution-v73.1` |
| Commits in range | 10 |
| Footprint | 184 files changed, 10308 insertions(+), 974 deletions(-) |

## Changes by type

### Features (2)

- **constitution**: §11.4.293 scope discipline and image no-worse proof (CRITICAL, operator mandate 2026-11-03) (`c5f51cb5d2`)
- **constitution**: §11.4.292 reproduce first (CRITICAL, operator mandate 2026-11-03) (`9e24057000`)

### Fixes (4)

- **gates,tests,docs**: v73.2 candidate - gate-env allowlist and census (best-effort tripwire), oracle ratchet, atomic generator v2, manifest structural parser, extension catalog and ownership-redesign design (`1afdfc6644`)
- **gates**: CM-KILLPG-PGID-GUARD round 6c - structural pkill scanner (de-quote, scan every pkill word, fail closed) replaces the command-word whitelist and operand token class (`615379e34f`)
- **gates**: CM-KILLPG-PGID-GUARD round 6b - pkill token scan, command-position, trap, parenthesised negation, automated paired mutations (`3186fc5315`)
- **gates**: CM-KILLPG-PGID-GUARD close F1 pkill option order and F2 argv concatenation, F3 kill 0 (`cd2303f73d`)

### Documentation (1)

- **release**: helixconstitution-v73.2 provisional pre-release changelog entry and badge row (section 11.4.290 labelling) (`92a9ecf874`)

### Other changes (3)

- Merge remote-tracking branch 'origin/main' (`6ade3679d8`)
- Merge remote main (64 commits) into local 95ea6b1a; covenant exclusion list keeps the remote block plus the local superspec row (`eb719869da`)
- cascade: fix(constitution): review-round-3 follow-ups R3-F3..F6 (covenant fixture exclusion, gitlink gate nested-remote and shallow-online cases, CHANGELOG accuracy) (`95ea6b1a1f`)

## Full commit list (10 commits, newest first)

| Commit | Date | Subject |
| --- | --- | --- |
| `92a9ecf874` | 2026-11-03 | docs(release): helixconstitution-v73.2 provisional pre-release changelog entry and badge row (section 11.4.290 labelling) |
| `6ade3679d8` | 2026-11-03 | Merge remote-tracking branch 'origin/main' |
| `1afdfc6644` | 2026-11-03 | fix(gates,tests,docs): v73.2 candidate - gate-env allowlist and census (best-effort tripwire), oracle ratchet, atomic generator v2, manifest structural parser, extension catalog and ownership-redesign design |
| `c5f51cb5d2` | 2026-11-03 | feat(constitution): §11.4.293 scope discipline and image no-worse proof (CRITICAL, operator mandate 2026-11-03) |
| `9e24057000` | 2026-11-03 | feat(constitution): §11.4.292 reproduce first (CRITICAL, operator mandate 2026-11-03) |
| `eb719869da` | 2026-11-03 | Merge remote main (64 commits) into local 95ea6b1a; covenant exclusion list keeps the remote block plus the local superspec row |
| `615379e34f` | 2026-11-02 | fix(gates): CM-KILLPG-PGID-GUARD round 6c - structural pkill scanner (de-quote, scan every pkill word, fail closed) replaces the command-word whitelist and operand token class |
| `3186fc5315` | 2026-10-31 | fix(gates): CM-KILLPG-PGID-GUARD round 6b - pkill token scan, command-position, trap, parenthesised negation, automated paired mutations |
| `cd2303f73d` | 2026-10-31 | fix(gates): CM-KILLPG-PGID-GUARD close F1 pkill option order and F2 argv concatenation, F3 kill 0 |
| `95ea6b1a1f` | 2026-10-28 | cascade: fix(constitution): review-round-3 follow-ups R3-F3..F6 (covenant fixture exclusion, gitlink gate nested-remote and shallow-online cases, CHANGELOG accuracy) |

## Verification

Every figure above is reproducible with:

```bash
git rev-parse helixconstitution-v73.2^{commit}
git log --oneline helixconstitution-v73.1..helixconstitution-v73.2 | wc -l
git diff --shortstat helixconstitution-v73.1..helixconstitution-v73.2
python3 scripts/release/release_changelog.py . helixconstitution-v73.2 --print | diff - docs/changelogs/helixconstitution-v73.2.md
```
