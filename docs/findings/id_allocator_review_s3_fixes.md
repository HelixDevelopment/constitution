# id_allocator, answer to review s3 of the structural replacement v2 (CON-2001)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-19 |
| Last modified | 2026-12-19 |
| Status | active |
| Roadmap item | CON-2001 |
| Vehicle | `vehicle/id-allocator-structural-v2-r4` (from `dd5f1078`; backup ref `backup/alloc-s3-pre`) |

Review s3 returned NO-GO on `dd5f1078` (findings S3-1 to S3-14). The operator decision of 2026-12-19, taken under
the standing order that an id burns rather than repeats: **read the reflogs**. This page records what each finding
became. Test and mutant names are in `id_allocator_decision_points.md` rows I11 to I13 and in the registry
(`V2S3-*`); the guide section "Reflogs" holds the rules.

| Finding | Answer |
| --- | --- |
| S3-1 reflog-only commit holds its ids | `reflog_tips`: `git rev-list --no-walk=unsorted --reflog --stdin` per git directory (both formats) plus the reflog files (files format). Expiry stated honestly: 30 days unreachable, 90 reachable, only when gc runs; the earlier "90 days" claim was wrong; a lost-and-collected commit cannot be seen. |
| S3-2 git's own capital-name files made every call BLIND | `_root_file` classifies by property; strict names stay BLIND when damaged. |
| S3-3 pruned `ORIG_HEAD` in reftable: raw git error | `_root_ref_listing` asks no object type; BLIND with advice (`git update-ref -d`). |
| S3-4 dangling reservation symref: next, check, reserve disagreed | `refuse_dangling_reservation` in `ref_held` and `reserve`; BLIND with advice in both formats. |
| S3-5, S3-6 stash row and counts | guide corrected; measured at `a537c778`: 1172 tests collected, 526 mutants applied after the retirements (the earlier figures 1162 and 532 were not the measured ones; review s4 S4-6). |
| S3-7 11 registry mutants deleted without a port | recorded in `_RETIRED_S1_DELETED_BY_DD5F1078` and `_RETIRED_S3`; `S3M03`, `S3M04`, `S3M33` registered. |
| S3-8 `Last modified` missing | added to `id_allocator_convergence_round13.md` and every page touched. |
| S3-9 trailers of earlier commits | restated below; history is not rewritten. |
| S3-10 CON-2001 status | the tracker is not edited by this vehicle. |
| S3-11 git floor | declared floor raised to 2.45 (the code needs `rev-parse --show-ref-format`; the local release notes place the reftable backend and `for-each-ref --include-root-refs` in 2.45.0; the exact introduction of the option is UNCONFIRMED, no older git on the host). |
| S3-12 reftable lock advice | `create_ref` names `reftable/tables.list.lock` as well as `<ref>.lock`. |
| S3-13, S3-14 probes and reviewer mutants | probes p1, p2b, p3 (and p3b, p5, r1 to r3, f1 to f6, s1) are permanent tests in `V2S3MatrixFiles` and `V2S3MatrixReftable`; the reviewer mutants S3M01 to S3M34 are registered as `V2S3-S3M*-reviewer-s3`. |

## Commits of the vehicle history without a parseable trailer (S3-9, restated; not rewritten)

Measured with `git log -1 --format=%B <commit> | git interpret-trailers --parse` on `dd5f1078`'s history:

- no trailer at all: the four merges `6aa663a3`, `929dd8dc`, `f0ec9730`, `84bb0808`;
- a `Roadmap-Item: CON-2001` line is in the message but is NOT in the trailer block (git parses only the
  `Co-Authored-By` line; the `Roadmap-Item` line sits in the body, so it is not a parseable trailer): `af486de6`,
  `09bf1c1a`, `c342bc4d`, `fc5b08a5`, `f36ae6d5`;
- `Roadmap-Item: UNFILED - owed`, which is not an item id (§11.4.293(A)): `b8626df8`, `e36698a1`, `74c57bd0`,
  `159395c0`;
- `25a3ad53`: `Roadmap-Item: UNFILED - owed` in the body only (not parseable as a trailer) and a trailer block with
  only `Co-Authored-By`.

Commits of this round carry the trailer block (blank line, `Roadmap-Item: CON-2001`, then the `Co-Authored-By` line).
The author e-mail of the vehicle commits is non-empty (`git log --format=%ae`).
Review s4 (S4-5) found that the statement above is about the round's INTENT: the commit `a537c778` has the trailer block `Roadmap-Item: CON-2001`, which is an item id of the vehicle, not of the tracker; the commit of the s4 answer restates the trailer as `Roadmap-Item: CON-PENDING-ID-ALLOCATOR` (no item id is minted by this vehicle).

## Two corrections found while re-running the suite (round 4 resume)

- The two cells `own x not_created` and `sibling x not_created` of `Round9DbReadTest` already failed at `dd5f1078`
  (measured: `python3 -m unittest test_id_allocator -k not_created` on a clone of that commit: 2 failures). Since
  `dd5f1078` a tracked database whose working copy is gone is BLIND (`tracked_but_missing`), and the cell still
  expected UNKNOWN. The rule now names `own` and `sibling` as BLIND sources; the tool is unchanged.
- A mutant that drops the regular-file check of a reflog file opens a FIFO and hangs the suite for good (a mutation
  run was found hung after 7 hours). `run()` and `run_b()` in the test module now pass `timeout=180` (`RUN_TIMEOUT`), so a hung tool
  FAILS the test and the mutant is KILLED instead of stalling the run.

## Second mutation round (round 4 resume)

A filtered run (`MUTANT_FILTER=V2S3`, 70 mutants) first left survivors; each is resolved:

- New or strengthened tests: `test_s3_reflog_file_entry_that_deleted_a_ref_holds_its_old_name`,
  `test_s3_empty_strict_root_ref_is_blind`, `test_s3_member_detached_head_without_a_reflog_is_a_tip` (the member's
  `ORIG_HEAD` and reflog are removed first, because `git worktree add --detach` leaves `ORIG_HEAD` behind and a second
  path then reads the commit), `test_s3_member_detached_head_commit_message_names_the_id`,
  `test_s3_reflog_of_a_per_worktree_ref_of_a_member_holds_its_ids`. The m21 test now uses an existing object name so
  only the missing-file rule can fire; the lock-advice test also asserts "is in the way"; the one-word damaged reflog
  line is asserted to be refused by the line check (not by an IndexError), which kills `reflog-file-line-check-dropped`.
- Recorded EQUIVALENT in `_EQUIVALENT_S3` with measured reasons: `S3M07`, `S3M09`, `S3M23`, `S3M24`, `S3M34`.
  (`reflog-this-git-dir-only` was listed here too; review s4 S4-1 showed it is NOT equivalent, it is live again, see `id_allocator_review_s4_fixes.md`.) S3M09: the member detached HEAD commit is also a start of `rev-list --all` (which
  includes every worktree HEAD), so removing it from the message walk changes no answer.
