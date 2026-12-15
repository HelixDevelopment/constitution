# Id collisions CON-2021..CON-2026 and the stale "next free CON-2021" (UNFILED - owed)

**Revision:** 1
**Last modified:** 2026-12-15T12:30:21Z
**Status:** UNFILED - owed. The tracked item below has NO row in `docs/workable_items.db` on `main`.
It is not filed because the collision-free id allocator (vehicle `vehicle/id-allocator-structural`)
has not landed on `main`, and minting an id by hand now would repeat the collision it records
(§11.4.54, §11.4.214). None of the colliding rows is on `main` either (measured: the `main` copy holds
`CON-2001`..`CON-2019`, maximum 2019), so there is nothing on `main` to link yet. File the item
through the allocator (`id_allocator.py reserve`) as soon as it lands, link every collision below
with `duplicate-of` / recurrence links, never renumber, then delete this file in the same change.
**Source:** independent review of revision 6, `/mnt/DATA7TB/claude-tmp/reviews/review_id_allocator_r1.md`,
finding F1; re-measured for this record in `/mnt/DATA7TB/claude-tmp/reviews/ida_r1_followups/`.

## The owed item

| Field | Value |
| --- | --- |
| Proposed title | Link the id collisions CON-2021..CON-2026 (and CON-047, CON-381, CON-624, CON-652) without renumbering |
| Type | Bug |
| Roadmap item | CON-2001 (item ids used without a collision-free allocator) |
| Rule | link, never renumber (operator decision relayed with revision 6 of the allocator; §11.4.214) |

## Measured collisions

Instrument: `id_allocator.py audit --no-tree-scan` run on an alternates-shared ref mirror of this
repository (441 refs) with scratch copies of the 58 worktree databases passed as `--db` (so no
other worktree's WAL database was opened in place); output in `audit_notree.txt`. Cross-checked by
reading each branch's committed `docs/workable_items.db` with `sqlite3` (`branch_ids.txt`).

| Id | Item A (branch) | Item B (branch) |
| --- | --- | --- |
| CON-2021 | Release engine refused a newest `<release>-pre-<N>` tag (`task/release-accept-pre-n`) | Decide how to remove local home paths kept in hash-recorded evidence (`vehicle/mask-local-paths`) |
| CON-2022 | Version grammar: narrow the ambiguity refusals (`task/release-accept-pre-n`) | Decide whether the cells of workable_items.db that round 2 of CON-584 ... (`vehicle/mask-local-paths`) |
| CON-2023 | Release engine without a config guessed the release line by tag date (`task/release-accept-pre-n`) | `docs/scripts/README.md` area-count table disagrees with the guide rows (`vehicle/mask-local-paths`) |
| CON-2024 | `cm_release_tag_carry.sh` accepts `-pre-01`, `-dev-01` and `v074` (`task/release-accept-pre-n`) | `report_item.sh` drops severity, reporter, repro and acceptance (`vehicle/mask-local-paths`) |
| CON-2025 | `release_changelog.py` previous_tag is not scoped to the release prefix (`task/release-accept-pre-n`) | CM-GATE-COVERAGE-CLASSIFIED fails on main (`vehicle/mask-local-paths`) |
| CON-2026 | Operator decision owed: may the `-pre-N` counter restart at 1 (`task/release-accept-pre-n`) | CM-NO-LOCAL-USER-PATHS exceeds the sweep's 900 s per-check budget (`vehicle/mask-local-paths`) |
| CON-047 | Env census false positive: awk -f program attributed to jq | ownership F1: a byte copy of a checkout can remove the share (one copy) |
| CON-381 | v73.4: the §11.4.40 full-suite retest is not registered | v73.4: the §11.4.40 `--include-heavy` retest and ... |
| CON-624 | Pull requests 48, 49 and 50 against anchor 11.4.301: no collision | Open pull requests 48, 49 and 50: anchor 11.4.301 is claimed |
| CON-652 | full-suite tree_ident: the submodule foreach command became ... | workable-items ships two 9 MB compiled binaries tracked in git (one worktree copy) |

CON-047, CON-381 and CON-624 were known before this review; CON-652 appears in this measurement
only through one worktree database copy (the CON-681/CON-652 pair the revision-6 decision named).

## Three branches minted ids independently

Each branch below ran the engine's single-database rule (`add --prefix`, max of its own copy + 1)
or typed ids by hand, without the allocator, after `main` reached `CON-2019`:

| Branch (tip measured 2026-12-15) | Ids it minted |
| --- | --- |
| `task/v74-manual-qa-catalogue` (round 3, `baace676`) | CON-2020..CON-2022 (S1/S2/S3); dropped again in round 4 (`2aba23f5`, now on `main` through PR #67), so no longer in any tip database, but still named in commit messages, which the allocator blocks |
| `vehicle/mask-local-paths` (`d750c836`) | CON-2020..CON-2026 |
| `task/release-accept-pre-n` (`5278a8fd`) | CON-2021..CON-2027 |

The commit on `task/retest-evidence-head-length` also names `CON-2022` in a message (see
[`v74_wrapup_unfiled_items_2026-12-09.md`](v74_wrapup_unfiled_items_2026-12-09.md), U1).

## The "next free" id

The allocator's revision-6 record and the review brief said the next free id was `CON-2021`. That was
stale when written: six numbers after it were minted twice. Measured on the refs of merged `main`
(`github/main` `839ba8a9`, which includes PR #67) plus every branch and every worktree database copy:

| Command | Result |
| --- | --- |
| `next --no-tree-scan --json` | `CON-2028`, PARTIAL (`max_database_or_reserved` 2027), 8 s (`next_notree.json`) |
| `next --json` (full tree scan) | `CON-2028`, not partial, 0 CANNOT READ, 0 worktrees unknown; 441 refs, 183 tip trees, 23502 distinct blobs, 3071 commits; 13 min 33 s wall, 549 MiB maximum RSS (`next_full.json`, `next_full.err`; tool sha256 in `id_allocator_measured.py`) |

The number is advisory: `next` does not reserve, and any branch may mint again before the
allocator is wired into `add` (guide, Departure 2).
