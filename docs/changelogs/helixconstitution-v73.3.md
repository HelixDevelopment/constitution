# Release log — helixconstitution-v73.3

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T16:22:02Z |
| Status | active |

## Table of contents

- [Changes by type](#changes-by-type)
  - [Fixes (9)](#fixes-9)
  - [Refactoring (1)](#refactoring-1)
  - [Documentation (1)](#documentation-1)
  - [Tests (3)](#tests-3)
  - [Chores and maintenance (1)](#chores-and-maintenance-1)
  - [Other changes (4)](#other-changes-4)
- [Full commit list (19 commits, newest first)](#full-commit-list-19-commits-newest-first)
- [Verification](#verification)

> Generated from git history by `scripts/release/release_changelog.py` — never typed by hand.

| Field | Value |
| --- | --- |
| Version | `helixconstitution-v73.3` |
| Commit | `aa5ae0a3cd21b3aa1184f47a46dd0fecd6a30ca2` |
| Date | 2026-11-03T22:54:42+01:00 |
| Previous release | `helixconstitution-v73.2` |
| Commits in range | 19 |
| Footprint | 25 files changed, 1076 insertions(+), 123 deletions(-) |

## Changes by type

### Fixes (9)

- **gates**: rename killpg scope test to *_selftest.sh so the badge gate census does not count it as an unpaired gate (`9d27081a7e`)
- **lib**: a trailing --test-root / --trusted no longer loops forever in cm_gate_env_set (`c2700d8990`)
- **gates**: URL third-party rule only under a declared own-org list; refuse malformed lists; scan file/C:/%-encoded/ambiguous/non-populated; option parsers require values (`a5e49905e7`)
- **gates**: third_party prune honours only exact recorded gitlinks; non-own-org URL rule; fail closed without git (`8d5ec70b90`)
- **hooks,tests**: trust-lock round 2 - refuse non-regular reclaim mutex, name the real cause, no-flock coverage (`82a8ce8719`)
- **gates**: third_party prune honours only recorded submodules, prints pruned paths; braced -${name} kill target; scope tests (hostile manifest, prefix collision, braced) with paired mutations (`73b05274f5`)
- **extensions**: run every specify call in --root, guard the superb rm -rf behind a successful probe; foreign-cwd tests; live-fixture review nits (`399bd67beb`)
- **hooks**: serialise stale-lock reclaimers so a late reclaimer can never rename the new owner's lock away (trust-lock flake) (`fedd256d8e`)
- **gates**: CM-KILLPG-PGID-GUARD prunes third-party trees like sibling scanner gates; scope test with paired mutation (`a2d73d3667`)

### Refactoring (1)

- **gates**: one third-party prune rule - recorded gitlink plus a tracked manifest mark; remove the own-org URL rule (`44a56de0f2`)

### Documentation (1)

- **release**: helixconstitution-v73.3 provisional pre-release changelog entry and badge row (section 11.4.290 labelling) (`aa5ae0a3cd`)

### Tests (3)

- **gates**: assemble killpg fixture call text from fragments so CM-KILLPG-PGID-GUARD passes on canon's own tests (`2f619ccb52`)
- **extensions**: live speckit fixture via real specify init + real extension add --dev; installer RS-19 runs specify in --root (`2a94d60ac0`)
- **layout**: deterministic RED for the stale-lock double-reclaim race of the submodule post-checkout consumer (HELIX_TEST_MODE lock pause seam) (`ad63d33b13`)

### Chores and maintenance (1)

- **deps**: bump containers 22b4970 -> 1d8274c and llmctl a1bf949 -> 3877467 (v3.4.1-2); helix-deps.yaml refs follow the gitlinks (`541f43ef29`)

### Other changes (4)

- Merge vehicle/ptrbump: §11.4.288 landing (reviewed GO) (`a0ddbf03c6`)
- Merge vehicle/killpg-scope: §11.4.288 landing (reviewed GO-with-follow-ups) (`3cb1ce116a`)
- Merge vehicle/trust-lock: serialise stale-lock reclaimers (flock mutex), FIFO/non-regular mutex guard, cross-locker and no-flock tests (review r2 GO-with-follow-ups) (`72f914a7e3`)
- Merge branch 'main' of /home/milosvasic/Projects/constitution into vehicle/killpg-scope (`7e1a36fbe9`)

## Full commit list (19 commits, newest first)

| Commit | Date | Subject |
| --- | --- | --- |
| `aa5ae0a3cd` | 2026-11-03 | docs(release): helixconstitution-v73.3 provisional pre-release changelog entry and badge row (section 11.4.290 labelling) |
| `9d27081a7e` | 2026-11-03 | fix(gates): rename killpg scope test to *_selftest.sh so the badge gate census does not count it as an unpaired gate |
| `a0ddbf03c6` | 2026-11-03 | Merge vehicle/ptrbump: §11.4.288 landing (reviewed GO) |
| `3cb1ce116a` | 2026-11-03 | Merge vehicle/killpg-scope: §11.4.288 landing (reviewed GO-with-follow-ups) |
| `c2700d8990` | 2026-11-03 | fix(lib): a trailing --test-root / --trusted no longer loops forever in cm_gate_env_set |
| `44a56de0f2` | 2026-11-03 | refactor(gates): one third-party prune rule - recorded gitlink plus a tracked manifest mark; remove the own-org URL rule |
| `a5e49905e7` | 2026-11-03 | fix(gates): URL third-party rule only under a declared own-org list; refuse malformed lists; scan file/C:/%-encoded/ambiguous/non-populated; option parsers require values |
| `72f914a7e3` | 2026-11-03 | Merge vehicle/trust-lock: serialise stale-lock reclaimers (flock mutex), FIFO/non-regular mutex guard, cross-locker and no-flock tests (review r2 GO-with-follow-ups) |
| `8d5ec70b90` | 2026-11-03 | fix(gates): third_party prune honours only exact recorded gitlinks; non-own-org URL rule; fail closed without git |
| `82a8ce8719` | 2026-11-03 | fix(hooks,tests): trust-lock round 2 - refuse non-regular reclaim mutex, name the real cause, no-flock coverage |
| `7e1a36fbe9` | 2026-11-03 | Merge branch 'main' of /home/milosvasic/Projects/constitution into vehicle/killpg-scope |
| `73b05274f5` | 2026-11-03 | fix(gates): third_party prune honours only recorded submodules, prints pruned paths; braced -${name} kill target; scope tests (hostile manifest, prefix collision, braced) with paired mutations |
| `541f43ef29` | 2026-11-03 | chore(deps): bump containers 22b4970 -> 1d8274c and llmctl a1bf949 -> 3877467 (v3.4.1-2); helix-deps.yaml refs follow the gitlinks |
| `399bd67beb` | 2026-11-03 | fix(extensions): run every specify call in --root, guard the superb rm -rf behind a successful probe; foreign-cwd tests; live-fixture review nits |
| `2f619ccb52` | 2026-11-03 | test(gates): assemble killpg fixture call text from fragments so CM-KILLPG-PGID-GUARD passes on canon's own tests |
| `2a94d60ac0` | 2026-11-03 | test(extensions): live speckit fixture via real specify init + real extension add --dev; installer RS-19 runs specify in --root |
| `fedd256d8e` | 2026-11-03 | fix(hooks): serialise stale-lock reclaimers so a late reclaimer can never rename the new owner's lock away (trust-lock flake) |
| `ad63d33b13` | 2026-11-03 | test(layout): deterministic RED for the stale-lock double-reclaim race of the submodule post-checkout consumer (HELIX_TEST_MODE lock pause seam) |
| `a2d73d3667` | 2026-11-03 | fix(gates): CM-KILLPG-PGID-GUARD prunes third-party trees like sibling scanner gates; scope test with paired mutation |

## Verification

Every figure above is reproducible with:

```bash
git rev-parse helixconstitution-v73.3^{commit}
git log --oneline helixconstitution-v73.2..helixconstitution-v73.3 | wc -l
git diff --shortstat helixconstitution-v73.2..helixconstitution-v73.3
python3 scripts/release/release_changelog.py . helixconstitution-v73.3 --print | diff - docs/changelogs/helixconstitution-v73.3.md
```
