# Release log — helixconstitution-v73.1

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T16:22:02Z |
| Status | active |

## Table of contents

- [Changes by type](#changes-by-type)
  - [Fixes (5)](#fixes-5)
  - [Tests (4)](#tests-4)
- [Full commit list (9 commits, newest first)](#full-commit-list-9-commits-newest-first)
- [Verification](#verification)

> Generated from git history by `scripts/release/release_changelog.py` — never typed by hand.

| Field | Value |
| --- | --- |
| Version | `helixconstitution-v73.1` |
| Commit | `ca88eda44ff928e161448d559d0fc07881d3dfea` |
| Date | 2026-10-31T23:43:09+01:00 |
| Previous release | `helixconstitution-v73` |
| Commits in range | 9 |
| Footprint | 79 files changed, 2397 insertions(+), 235 deletions(-) |

## Changes by type

### Fixes (5)

- **gates,badges**: scanner gates prune third-party by default and match oracle annotations by closed grammar; static badges as data, dotted release tags, linked badges recognised by badge gates; canon self-scan triage; helixconstitution-v73.1 changelog entry and badge row (`ca88eda44f`)
- unparseable timestamps surfaced not silently counted (reopen_rate, select_sample); destructive-path guard analyses NUL-stripped text too and narrows realpath handlers; pin is_locked contract; fix awk redirect writing stray file 0 (`ee581e371f`)
- **gates,tests**: consumer-layout gates resolve root via default_scan_root or take --standalone-canon; locale-stable sort in rule-binds-to-seam; canon-owned instrument-trap fixtures; hermetic jev env scrub; continuum pointer bump (genericised test literals); known-failures rows 5-8 with evidence (`02504a26b1`)
- **tests,gates**: anchors tests resolve canon from __file__; scanner gates default scan root derived from gate location, not cwd parent; tests across cwd, consumer and standalone layouts (`39ad2cebc5`)
- **installer**: number-faithful python merge, refuse NaN/Infinity/BOM, original-preserving .bak, signal cleanup, quote spaced hook paths, deep-nesting refusal; tests and mutants (`f5eacafbe5`)

### Tests (4)

- **layout**: drive lock takeover between acquire and release so release_lock's ownership guard is exercised (kills N4) (`7c0bcc9cda`)
- **jev**: unset CLAUDE_CONFIG_DIR in mcp register hardening suite so the operator's real alias config cannot force shadow mode (`47df9bf7c3`)
- **jev**: unset CLAUDE_CONFIG_DIR in make_fixture_env for hermetic fixtures; add review record for auto-committed submodule pin bumps (`d311578f97`)
- **extensions**: kill R12-final-bound mutant with validly re-signed journal carrying foreign final path (`7d77ebafa0`)

## Full commit list (9 commits, newest first)

| Commit | Date | Subject |
| --- | --- | --- |
| `ca88eda44f` | 2026-10-31 | fix(gates,badges): scanner gates prune third-party by default and match oracle annotations by closed grammar; static badges as data, dotted release tags, linked badges recognised by badge gates; canon self-scan triage; helixconstitution-v73.1 changelog entry and badge row |
| `ee581e371f` | 2026-10-31 | fix: unparseable timestamps surfaced not silently counted (reopen_rate, select_sample); destructive-path guard analyses NUL-stripped text too and narrows realpath handlers; pin is_locked contract; fix awk redirect writing stray file 0 |
| `7c0bcc9cda` | 2026-10-31 | test(layout): drive lock takeover between acquire and release so release_lock's ownership guard is exercised (kills N4) |
| `02504a26b1` | 2026-10-31 | fix(gates,tests): consumer-layout gates resolve root via default_scan_root or take --standalone-canon; locale-stable sort in rule-binds-to-seam; canon-owned instrument-trap fixtures; hermetic jev env scrub; continuum pointer bump (genericised test literals); known-failures rows 5-8 with evidence |
| `39ad2cebc5` | 2026-10-31 | fix(tests,gates): anchors tests resolve canon from __file__; scanner gates default scan root derived from gate location, not cwd parent; tests across cwd, consumer and standalone layouts |
| `47df9bf7c3` | 2026-10-31 | test(jev): unset CLAUDE_CONFIG_DIR in mcp register hardening suite so the operator's real alias config cannot force shadow mode |
| `f5eacafbe5` | 2026-10-31 | fix(installer): number-faithful python merge, refuse NaN/Infinity/BOM, original-preserving .bak, signal cleanup, quote spaced hook paths, deep-nesting refusal; tests and mutants |
| `d311578f97` | 2026-10-31 | test(jev): unset CLAUDE_CONFIG_DIR in make_fixture_env for hermetic fixtures; add review record for auto-committed submodule pin bumps |
| `7d77ebafa0` | 2026-10-31 | test(extensions): kill R12-final-bound mutant with validly re-signed journal carrying foreign final path |

## Verification

Every figure above is reproducible with:

```bash
git rev-parse helixconstitution-v73.1^{commit}
git log --oneline helixconstitution-v73..helixconstitution-v73.1 | wc -l
git diff --shortstat helixconstitution-v73..helixconstitution-v73.1
python3 scripts/release/release_changelog.py . helixconstitution-v73.1 --print | diff - docs/changelogs/helixconstitution-v73.1.md
```
