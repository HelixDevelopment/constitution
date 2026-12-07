# Release log — helixconstitution-v72.2

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T16:22:02Z |
| Status | active |

## Table of contents

- [Changes by type](#changes-by-type)
  - [Features (1)](#features-1)
  - [Fixes (3)](#fixes-3)
  - [Documentation (7)](#documentation-7)
  - [Chores and maintenance (3)](#chores-and-maintenance-3)
  - [Other changes (1)](#other-changes-1)
- [Full commit list (15 commits, newest first)](#full-commit-list-15-commits-newest-first)
- [Verification](#verification)

> Generated from git history by `scripts/release/release_changelog.py` — never typed by hand.

| Field | Value |
| --- | --- |
| Version | `helixconstitution-v72.2` |
| Commit | `3ad667a46a81a7bcd1032ca41f16e6ff46da658e` |
| Date | 2026-10-30T20:47:07+01:00 |
| Previous release | `helixconstitution-v72.1` |
| Commits in range | 15 |
| Footprint | 45 files changed, 1227 insertions(+), 448 deletions(-) |

## Changes by type

### Features (1)

- **constitution**: §11.4.291 capacity-aware decision-model placement (`47185e72e1`)

### Fixes (3)

- **constitution**: §11.4.291 review round 4 - stopping-mark recovery, heartbeat TTL bound (`68885e3ddc`)
- **constitution**: §11.4.291 review round 3 - untrusted local recommendation, atomic leases (`b2acbf10db`)
- **constitution**: §11.4.291 review round 2 - llmctl names, contract table, override, leases, drain (`5b9673616f`)

### Documentation (7)

- **changelog**: v72.2 known imperfection 6 - pre-existing full-suite failures for v72.3 (`3ad667a46a`)
- **jev**: name the llmctl validation anchor next to the 11.4.277(E)(3) cite (`0761296f25`)
- **readme**: recompute badge row for v72.2 (`fd65674d46`)
- **constitution**: fix §11.4.230(F) / §11.4.276(G) review round 2 findings (`83d1e74555`)
- **constitution**: fix §11.4.230(F) / §11.4.276(G) review round 1 findings (`9c79f90114`)
- **constitution**: §11.4.230(F) continuous release train + §11.4.276(G) 5-round cap (`6752a5f293`)
- **constitution**: record §11.4.291 round-4 follow-ups U1 and T2 (Q4) (`28f44363b3`)

### Chores and maintenance (3)

- **release**: v72.2 - §11.4.291, §11.4.230(F) release train, §11.4.276(G) review cap, llmctl 3.4.0 (`2b6abefc7b`)
- **deps**: pin llmctl v3.4.0 (4b68967) for v72.2 (`9aa32e6780`)
- **deps**: update all submodules to latest main and re-pin manifest (`a5cee419ac`)

### Other changes (1)

- Auto-commit 1793278624424 (`4488f83757`)

## Full commit list (15 commits, newest first)

| Commit | Date | Subject |
| --- | --- | --- |
| `3ad667a46a` | 2026-10-30 | docs(changelog): v72.2 known imperfection 6 - pre-existing full-suite failures for v72.3 |
| `0761296f25` | 2026-10-30 | docs(jev): name the llmctl validation anchor next to the 11.4.277(E)(3) cite |
| `fd65674d46` | 2026-10-30 | docs(readme): recompute badge row for v72.2 |
| `2b6abefc7b` | 2026-10-30 | chore(release): v72.2 - §11.4.291, §11.4.230(F) release train, §11.4.276(G) review cap, llmctl 3.4.0 |
| `9aa32e6780` | 2026-10-30 | chore(deps): pin llmctl v3.4.0 (4b68967) for v72.2 |
| `83d1e74555` | 2026-10-30 | docs(constitution): fix §11.4.230(F) / §11.4.276(G) review round 2 findings |
| `9c79f90114` | 2026-10-30 | docs(constitution): fix §11.4.230(F) / §11.4.276(G) review round 1 findings |
| `6752a5f293` | 2026-10-30 | docs(constitution): §11.4.230(F) continuous release train + §11.4.276(G) 5-round cap |
| `28f44363b3` | 2026-10-28 | docs(constitution): record §11.4.291 round-4 follow-ups U1 and T2 (Q4) |
| `68885e3ddc` | 2026-10-28 | fix(constitution): §11.4.291 review round 4 - stopping-mark recovery, heartbeat TTL bound |
| `b2acbf10db` | 2026-10-28 | fix(constitution): §11.4.291 review round 3 - untrusted local recommendation, atomic leases |
| `5b9673616f` | 2026-10-28 | fix(constitution): §11.4.291 review round 2 - llmctl names, contract table, override, leases, drain |
| `47185e72e1` | 2026-10-28 | feat(constitution): §11.4.291 capacity-aware decision-model placement |
| `a5cee419ac` | 2026-10-29 | chore(deps): update all submodules to latest main and re-pin manifest |
| `4488f83757` | 2026-10-29 | Auto-commit 1793278624424 |

## Verification

Every figure above is reproducible with:

```bash
git rev-parse helixconstitution-v72.2^{commit}
git log --oneline helixconstitution-v72.1..helixconstitution-v72.2 | wc -l
git diff --shortstat helixconstitution-v72.1..helixconstitution-v72.2
python3 scripts/release/release_changelog.py . helixconstitution-v72.2 --print | diff - docs/changelogs/helixconstitution-v72.2.md
```
