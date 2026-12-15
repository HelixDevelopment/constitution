# v74 wrap-up — owed items not yet filed (UNFILED - owed), 2026-12-09

**Revision:** 2
**Last modified:** 2026-12-15T14:00:00Z
**Status:** UNFILED - owed. Every row below is owed work that has NO row in `docs/workable_items.db` on
`main` yet. They are not filed because the collision-free id allocator (D-27, vehicle
`vehicle/id-allocator-structural`, tip `f188517d`) has not landed on `main`; minting ids by hand now
would repeat the CON-047 / CON-681 collisions (§11.4.54, §11.4.214). File each one through the
allocator (or `report_item.sh` once it uses the allocator) as soon as it lands, then delete this file in
the same change. Deduplicated against the main DB and against each other on 2026-12-09.

Context: the weekly limit on alias `claude3` killed about 20 agents on 2026-12-09 (relayed); see
`docs/CONTINUATION.md` revision 22 for the worktree table. Measurements below were taken with `git` and
`sqlite3` at 2026-12-09T20:47–20:55Z.

| # | Owed item (proposed title) | Type | Evidence (measured) | Blocks |
| --- | --- | --- | --- | --- |
| U1 | `release_all.sh --record-retest-evidence` compares a 12-char head with a 40-char head and refuses the real full-suite log (S1); and it accepts any `RESULT:` word containing `PASS` (`case … *PASS*`), so `PASS-FULL-WITH-KNOWN` (exit 7) and `PARTIAL-*` words containing `PASS` would be recorded as a retest (S3) | Bug | RED commit `c6761965` on `task/retest-evidence-head-length` names `CON-2022`; `sqlite3 docs/workable_items.db "select … where atm_id='CON-2022'"` returns no row on `main` — the id was named, never filed. Update 2026-12-15: the local branch (tip `91de4173`, 5 commits ahead of `github/main`; `github/task/retest-evidence-head-length` is at `a294d950`, 2 ahead) carries both fixes, `36775332` (S1) and `eb3cfda7` (S3), not merged and not claimed reviewed here. S1/S3 were found again by the v74 manual QA catalogue round 3 (`task/v74-manual-qa-catalogue`) and are cited there by branch, not by id; the id `CON-2022` is provisional and collides with other vehicles (`task/release-accept-pre-n`, `vehicle/mask-local-paths`), so file through the allocator | §11.4.40 retest record, production tag |
| U2 | Release engine must accept `<release>-pre-<N>` tags (round 3 structural review owed); while a `-pre-N` tag is the newest tag `release_all.sh` dies with exit 2 "refusing to guess a version" on every invocation (S2) | Task | `task/release-accept-pre-n` tip `54def823` (5 unique commits, last a `wip(recovery)`); no tracker row found by title search for `pre-N`. Update 2026-12-15: the local branch is at `5278a8fd` (7 ahead of `github/main`, round-3 commit `06b072f9`), `github/task/release-accept-pre-n` still at `54def823`; not merged. Its commits use ids `CON-2021`..`CON-2027`, which collide with `vehicle/mask-local-paths` (`CON-2020`..`CON-2026`); S2 is cited by branch in the v74 manual QA catalogue, not by id | production tag `helixconstitution-v74` |
| U3 | CodeGraph single-writer memory limits computed from the host (PSI gate) | Task | `vehicle/cg-writer-limits` commit `85207539` carries `Roadmap-Item: UNFILED - owed`; it deletes `config/index/writer_limits.yaml` and merged dynamic-limits `485e7af2`, not the current `0260ec8f` — re-merge before review | CodeGraph rebuild |
| U4 | Respawn every agent killed by the `claude3` weekly limit and review its `wip(recovery)` commit (§11.4.147(e)) — 13 worktrees (12 branches + detached `wt-gates-base`) | Task | 13 worktrees with exactly one `wip(recovery)` commit dated 21:44 CET (list in CONTINUATION rev 22) | every item in that list |
| U5 | Detached worktree `wt-gates-base` holds an unreviewed `wip(recovery)` commit `11034c69` on no branch | Task | `git -C …/wt-gates-base rev-parse --abbrev-ref HEAD` = `HEAD`; 1 unique commit | loss risk on prune (§9.2) |
| U6 | Decide the local `main` auto-commit `8605976d` (`docs/codegraph/Status.md`, +9 lines) — land through a PR or drop by a later reviewed revert; never force | Task | `git log --oneline github/main..main` = `8605976d` | clean main |
| U7 | Decide the local tag `recovery/autocommit-a927038f` (older local `scripts/testing/live_model_matrix.py`, 306+/189− vs `github/main`) | Task | `git show-ref recovery/autocommit-a927038f`; the upstream reviewed version (`8f533277`) is kept | none (preservation only) |
| U8 | Pi live matrix: sandbox cases blocked by a foreign `fuse.portal` mount under `/run/user/<uid>/doc`; the mutation driver has never run | Bug | `vehicle/pi-live-matrix3` tip `e6bb53ce` (`--skip-env-cases` added at `4071e19e`); mount detail relayed from `.remember` 21:13 | Pi matrix review |
| U9 | Kimi live matrix r5 GO-with-follow-ups: F5-A..E and 3 surviving reviewer mutants | Task | `.remember` 2026-12-09 09:42 entry; vehicle `vehicle/kimi-live-matrix2` `67f1e934` not landed | Kimi matrix landing |
| U10 | Retire zero-unique-commit worktrees after a check (`wt-anchor`, `wt-claude-matrix`, `wt-detect`, `wt-kimi-matrix`, `wt-no-codeberg`, `wt-opencode-matrix`, `wt-release-v74`, `wt-skillfm`, `wt-tp-register`, `wt-tp-register2`); keep `wt-pi-matrix`, `wt-pi-matrix2`, `wt-lumen` (they hold commits no successor holds) | Task | `git rev-list --count github/main..HEAD` = 0 for the first ten; `git merge-base --is-ancestor` false for the three kept | disk, clarity |
| U11 | The v74 manual-QA catalogue exists only on its vehicle (`task/v74-manual-qa-catalogue` `8eef5f04`); it must land before the operator's §11.4.185 run | Task | `docs/qa/v74_manual_qa_catalogue.md` absent from `github/main` | manual QA, production tag |
| U12 | `docs/CONTINUATION.html` / `.pdf` have no generator and are stale against `docs/CONTINUATION.md` | Bug | twins last changed at `bbff4c20` (2026-12-07), the `.md` at `fc69f869` and again in rev 22; `git grep CONTINUATION.html -- scripts` finds only a validator and a gate, no exporter; exports are enabled by `docs/context/doc_export.policy`. Not regenerated by hand here (only official generators may write derived docs) | §11.4.65 sibling parity |

Items already tracked and therefore NOT repeated here: `CON-584` (mask local identity strings, vehicle
`vehicle/mask-local-paths`), `CON-653` (git-env scrub, vehicle `task/con653-git-env-scrub`), and
`CON-645` (request-capture hook). Their open review rounds are listed in CONTINUATION rev 22.
