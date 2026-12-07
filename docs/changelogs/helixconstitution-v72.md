# Release log — helixconstitution-v72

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
  - [Other changes (2)](#other-changes-2)
- [Full commit list (4 commits, newest first)](#full-commit-list-4-commits-newest-first)
- [Verification](#verification)

> Generated from git history by `scripts/release/release_changelog.py` — never typed by hand.

| Field | Value |
| --- | --- |
| Version | `helixconstitution-v72` |
| Commit | `9ebbf98d36fc9e3bc76f09e3790ba42d0cb71e3b` |
| Date | 2026-10-27T14:04:41+01:00 |
| Previous release | `helixconstitution-v71` |
| Commits in range | 4 |
| Footprint | 95 files changed, 12501 insertions(+), 356 deletions(-) |

## Changes by type

### Features (1)

- **§11.4.287**: destructive-path safeguard — non-overridable PreToolUse guard, safe_rm_rf helper, docs, class-P gate (`43e13afd55`)

### Fixes (1)

- **jev**: move MCP declaration to mcp/templates/*.tmpl, render it from register.sh (single source), stop merging it as live config (`62047d928f`)

### Other changes (2)

- release(helixconstitution-v72): destructive-path safeguard §11.4.287, main-only §11.4.288, no-stubs live testing §11.4.289, Jev hardening; round-6 guard review incomplete (documented) (`9ebbf98d36`)
- Merge branch 'fix/jev-mcp-template' into feat/destructive-path-safeguard (`9dc6d1e6d2`)

## Full commit list (4 commits, newest first)

| Commit | Date | Subject |
| --- | --- | --- |
| `9ebbf98d36` | 2026-10-27 | release(helixconstitution-v72): destructive-path safeguard §11.4.287, main-only §11.4.288, no-stubs live testing §11.4.289, Jev hardening; round-6 guard review incomplete (documented) |
| `9dc6d1e6d2` | 2026-10-24 | Merge branch 'fix/jev-mcp-template' into feat/destructive-path-safeguard |
| `43e13afd55` | 2026-10-24 | feat(§11.4.287): destructive-path safeguard — non-overridable PreToolUse guard, safe_rm_rf helper, docs, class-P gate |
| `62047d928f` | 2026-10-24 | fix(jev): move MCP declaration to mcp/templates/*.tmpl, render it from register.sh (single source), stop merging it as live config |

## Verification

Every figure above is reproducible with:

```bash
git rev-parse helixconstitution-v72^{commit}
git log --oneline helixconstitution-v71..helixconstitution-v72 | wc -l
git diff --shortstat helixconstitution-v71..helixconstitution-v72
python3 scripts/release/release_changelog.py . helixconstitution-v72 --print | diff - docs/changelogs/helixconstitution-v72.md
```
