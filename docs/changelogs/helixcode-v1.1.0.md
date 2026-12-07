# Release log — helixcode-v1.1.0

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T16:22:02Z |
| Status | active |

## Table of contents

- [Changes by type](#changes-by-type)
  - [Features (11)](#features-11)
  - [Fixes (4)](#fixes-4)
  - [Documentation (1)](#documentation-1)
  - [Chores and maintenance (3)](#chores-and-maintenance-3)
  - [Other changes (9)](#other-changes-9)
- [Full commit list (28 commits, newest first)](#full-commit-list-28-commits-newest-first)
- [Verification](#verification)

> Generated from git history by `scripts/release/release_changelog.py` — never typed by hand.

| Field | Value |
| --- | --- |
| Version | `helixcode-v1.1.0` |
| Commit | `1d9e3cecf209315273b06beb4cfb7d1013f0f32b` |
| Date | 2026-06-23T00:33:25+03:00 |
| Previous release | `helix_translate-2.3.1` |
| Commits in range | 28 |
| Footprint | 151 files changed, 23042 insertions(+), 6930 deletions(-) |

## Changes by type

### Features (11)

- **workable-items**: wire the 11.4.149 diary subcommand (add list summary) (`1d9e3cecf2`)
- **codegraph,opendesign**: CodeGraph tool-selection guidance + OpenDesign §11.4.162 enforcement gates + GEMINI 11.4.80 lockstep (`4ff4985a1a`)
- **semgrep**: add git submodule + consumer onboarding guide + docs_chain wiring + Status docs; all 4/4 CI tests PASS (`c9f59997c7`)
- **constitution**: add §11.4.163 media validation, §11.4.164 auto-propagation hooks, §11.4.165 independent verification agent — universal (`625ae1b096`)
- **constitution**: add post-update hook, media-validator skill, MCP config for auto-propagation (§11.4.164) (`0a6aea9ec0`)
- **constitution**: add §11.4.160 vision-recording bridge, §11.4.161 rootless-podman, §11.4.162 OpenDesign UI mandate — universal (`c5ce04766f`)
- extend §11.4.159 with content verification rules (`0008730f60`)
- add §11.4.159 window-specific video recording + vision validation mandate (`bdddfbc070`)
- **workable-items**: schema v5 dual-representation + per-item closure metadata (GAP A + GAP B) (`476e7175b8`)
- **§11.4.90**: add `not-reproducible` to the Obsolete closed-set + workable-items write-path (operator-approved, CONST-049) (`a308b52a20`)
- **§11.4.158**: intensive all-feature/flow/edge-case video-recording + read-the-screen content-verification mandate (HelixQA-driven), default $HOME/Downloads (User mandate 2026-06-16) (`3605f99bbd`)

### Fixes (4)

- **workable-items**: diffCmd composite-key — kill 106 false divergences (`b8e73d8fe2`)
- **sec**: docs/.semgrep/ gitignored — transient validation outputs leak absolute fs paths (§11.4.10) (`5f889a1b94`)
- **media-validator**: add path traversal protection — realpath validation + allowed-base restriction (`4551c9233d`)
- **workable-items**: land §11.4.148/.149 v4 schema + D3 validator (half-landed tests root-caused) (`1d408cb547`)

### Documentation (1)

- **semgrep**: add operator step-by-step SEMGREP_APP_TOKEN setup guide (§11.4.166) (`09d89409c3`)

### Chores and maintenance (3)

- **docs**: sync constitution docx/html/pdf exports after §11.4.166 semgrep mandate (`2d66400b57`)
- **semgrep**: add semgrep git submodule at submodules/semgrep; update setup script with submodule build path (`5e3c6f6c19`)
- remove stale worktree marker (`f676c287a6`)

### Other changes (9)

- Decouple shared constitution from specific consuming projects (`09c636e25c`)
- Genericise §11.4.151 release-prefix example + submodules/ layout support (`2849155cbc`)
- repeal(governance): retire semgrep 11.4.166 as a mandatory requirement (`29531791da`)
- -m (`ff1c50ace8`)
- Auto-commit (`96507c5c30`)
- Merge branch 'main' of github.com:HelixDevelopment/HelixConstitution (`b489ab817d`)
- Auto-commit (`6b56f3c52d`)
- cascade: chore(docs): regenerate HTML+PDF export siblings across all submodules (`66766164aa`)
- docs+tooling: commit four-format .docx export siblings + catalog/charts engines + workable-items diary/subtask source; gitignore __pycache__ + qa-results (`83f86cd6b5`)

## Full commit list (28 commits, newest first)

| Commit | Date | Subject |
| --- | --- | --- |
| `1d9e3cecf2` | 2026-06-23 | feat(workable-items): wire the 11.4.149 diary subcommand (add list summary) |
| `09c636e25c` | 2026-06-22 | Decouple shared constitution from specific consuming projects |
| `b8e73d8fe2` | 2026-06-22 | fix(workable-items): diffCmd composite-key — kill 106 false divergences |
| `2849155cbc` | 2026-06-22 | Genericise §11.4.151 release-prefix example + submodules/ layout support |
| `29531791da` | 2026-06-22 | repeal(governance): retire semgrep 11.4.166 as a mandatory requirement |
| `4ff4985a1a` | 2026-06-22 | feat(codegraph,opendesign): CodeGraph tool-selection guidance + OpenDesign §11.4.162 enforcement gates + GEMINI 11.4.80 lockstep |
| `09d89409c3` | 2026-06-22 | docs(semgrep): add operator step-by-step SEMGREP_APP_TOKEN setup guide (§11.4.166) |
| `2d66400b57` | 2026-06-22 | chore(docs): sync constitution docx/html/pdf exports after §11.4.166 semgrep mandate |
| `5e3c6f6c19` | 2026-06-22 | chore(semgrep): add semgrep git submodule at submodules/semgrep; update setup script with submodule build path |
| `c9f59997c7` | 2026-06-21 | feat(semgrep): add git submodule + consumer onboarding guide + docs_chain wiring + Status docs; all 4/4 CI tests PASS |
| `5f889a1b94` | 2026-06-21 | fix(sec): docs/.semgrep/ gitignored — transient validation outputs leak absolute fs paths (§11.4.10) |
| `ff1c50ace8` | 2026-06-21 | -m |
| `96507c5c30` | 2026-06-21 | Auto-commit |
| `b489ab817d` | 2026-06-21 | Merge branch 'main' of github.com:HelixDevelopment/HelixConstitution |
| `6b56f3c52d` | 2026-06-21 | Auto-commit |
| `f676c287a6` | 2026-06-21 | chore: remove stale worktree marker |
| `4551c9233d` | 2026-06-21 | fix(media-validator): add path traversal protection — realpath validation + allowed-base restriction |
| `625ae1b096` | 2026-06-21 | feat(constitution): add §11.4.163 media validation, §11.4.164 auto-propagation hooks, §11.4.165 independent verification agent — universal |
| `0a6aea9ec0` | 2026-06-21 | feat(constitution): add post-update hook, media-validator skill, MCP config for auto-propagation (§11.4.164) |
| `c5ce04766f` | 2026-06-21 | feat(constitution): add §11.4.160 vision-recording bridge, §11.4.161 rootless-podman, §11.4.162 OpenDesign UI mandate — universal |
| `66766164aa` | 2026-06-20 | cascade: chore(docs): regenerate HTML+PDF export siblings across all submodules |
| `0008730f60` | 2026-06-20 | feat: extend §11.4.159 with content verification rules |
| `bdddfbc070` | 2026-06-20 | feat: add §11.4.159 window-specific video recording + vision validation mandate |
| `476e7175b8` | 2026-06-16 | feat(workable-items): schema v5 dual-representation + per-item closure metadata (GAP A + GAP B) |
| `1d408cb547` | 2026-06-16 | fix(workable-items): land §11.4.148/.149 v4 schema + D3 validator (half-landed tests root-caused) |
| `a308b52a20` | 2026-06-16 | feat(§11.4.90): add `not-reproducible` to the Obsolete closed-set + workable-items write-path (operator-approved, CONST-049) |
| `3605f99bbd` | 2026-06-16 | feat(§11.4.158): intensive all-feature/flow/edge-case video-recording + read-the-screen content-verification mandate (HelixQA-driven), default $HOME/Downloads (User mandate 2026-06-16) |
| `83f86cd6b5` | 2026-06-16 | docs+tooling: commit four-format .docx export siblings + catalog/charts engines + workable-items diary/subtask source; gitignore __pycache__ + qa-results |

## Verification

Every figure above is reproducible with:

```bash
git rev-parse helixcode-v1.1.0^{commit}
git log --oneline helix_translate-2.3.1..helixcode-v1.1.0 | wc -l
git diff --shortstat helix_translate-2.3.1..helixcode-v1.1.0
python3 scripts/release/release_changelog.py . helixcode-v1.1.0 --print | diff - docs/changelogs/helixcode-v1.1.0.md
```
