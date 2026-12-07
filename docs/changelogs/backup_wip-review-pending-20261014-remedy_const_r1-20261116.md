# Release log — backup/wip-review-pending-20261014-remedy_const_r1-20261116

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
| Version | `backup/wip-review-pending-20261014-remedy_const_r1-20261116` |
| Commit | `5ded23f90886e6464c92d5f50bb93dfb17f1795b` |
| Date | 2026-10-14T14:08:50+05:00 |
| Previous release | `backup/wip-review-pending-20261014-local_review-gate-20261013-20261116` |
| Commits in range | 3 |
| Footprint | 14 files changed, 459 insertions(+), 21 deletions(-) |

## Changes by type

### Other changes (3)

- gates(propagation): compact-index equivalence + H2 block boundary in covenant_propagation_engine.sh (`5ded23f908`)
- genericise project literals in 3 constitution scripts + SIGPIPE-safe here-strings in 4 test files; add cm_core_scripts_project_literal_free_mutation_test.sh (`fc0249677a`)
- gates: land CM-CONSTITUTION-INDEX-FRESH (gate + paired mutation + first-refusal row + regenerate_if_stale.sh) and bump submodules/continuum d88a007 -> 4639347 (pkg/chain + pkg/anchor) (`976f74b0b4`)

## Full commit list (3 commits, newest first)

| Commit | Date | Subject |
| --- | --- | --- |
| `5ded23f908` | 2026-10-14 | gates(propagation): compact-index equivalence + H2 block boundary in covenant_propagation_engine.sh |
| `fc0249677a` | 2026-10-14 | genericise project literals in 3 constitution scripts + SIGPIPE-safe here-strings in 4 test files; add cm_core_scripts_project_literal_free_mutation_test.sh |
| `976f74b0b4` | 2026-10-14 | gates: land CM-CONSTITUTION-INDEX-FRESH (gate + paired mutation + first-refusal row + regenerate_if_stale.sh) and bump submodules/continuum d88a007 -> 4639347 (pkg/chain + pkg/anchor) |

## Verification

Every figure above is reproducible with:

```bash
git rev-parse backup/wip-review-pending-20261014-remedy_const_r1-20261116^{commit}
git log --oneline backup/wip-review-pending-20261014-local_review-gate-20261013-20261116..backup/wip-review-pending-20261014-remedy_const_r1-20261116 | wc -l
git diff --shortstat backup/wip-review-pending-20261014-local_review-gate-20261013-20261116..backup/wip-review-pending-20261014-remedy_const_r1-20261116
python3 scripts/release/release_changelog.py . backup/wip-review-pending-20261014-remedy_const_r1-20261116 --print | diff - docs/changelogs/backup_wip-review-pending-20261014-remedy_const_r1-20261116.md
```
