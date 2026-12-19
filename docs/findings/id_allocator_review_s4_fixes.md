# id_allocator, answer to review s4 of the structural replacement v2 (CON-2001)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-19 |
| Last modified | 2026-12-19 |
| Status | active |
| Roadmap item | CON-2001 |
| Vehicle | `vehicle/id-allocator-structural-v2-r4` (from `a537c778`; backup ref `backup/alloc-s4-pre`) |

Review s4 returned NO-GO on `a537c778`. The fixer worked by CLASS (design: the round-0 file `design.md` of the fixer's
scratch directory; its scope manifest and class inventory are reproduced here). The guide section "Review s4" holds the
rules.

## Classes

| Class | Defect shape | Class-wide answer | Table-driven test |
| --- | --- | --- | --- |
| A | a place that can hold an object name was enumerated by instance | one token rule (`_object_tokens`: every run of 40 or 64 hex digits, any case, any word of any line, windows inside longer runs) and one walk of every other file of every git directory (`_git_dir_names`, named skip list, fail closed on FIFO, device, unreadable) | `PLACES` x `LOCATIONS` (common/main, common/member, member/main) x 2 ref formats x 2 object formats |
| B | reflog and parent-walk order, member coverage | the reflog union of every git directory runs before `_non_first_parents`; reflog files read whatever their name; every name on a line (message too) | `KINDS` (ordinary, epoch-0, merge) x made-in x run-from, plus invalid-name reflog files in common and member |
| C | hash-length parity | `_SHA`, the token rule and the checks treat 40 and 64 digits alike | the same cells in `V2S4Sha256Files` and `V2S4Sha256Reftable` |
| D | the tool's own write counted as a use | the one object (the reservation note blob) in the one file (the reservation's own reflog) is excluded | `test_s4_reserve_with_log_all_ref_updates_always`, `..._narrow`, `..._unit_one_object_in_one_file_only` |

## Findings

| Finding | Answer |
| --- | --- |
| S4-1 `V2S3-reflog-this-git-dir-only` is not equivalent (S4M01/02/03/07 survive, duplicate ids) | un-registered from `_EQUIVALENT_S3`, live again; S4M01-S4M10 adopted as `V2S4-S4M*-reviewer-s4` (S4M05, S4M06 ported to the new sites; S4M09 recorded equivalent in `_EQUIVALENT_S4` with the measured reason); cells for an epoch-0 entry and a merge reached only through a reflog, made inside ONE worktree, run from main and from the member; reflog files with an invalid name (`a..b`, `x.lock`) in the common and in the member git directory; the parent walk now runs after the reflog union. |
| S4-2 `core.logAllRefUpdates=always` made `reserve` refuse and burn ids | the own note blob is excluded from the own reservation's reflog only (clause D); three consecutive `reserve` calls in that configuration give CON-003, CON-004, CON-005 and then `next` gives CON-006. |
| S4-9 shaped root file lost every name after the first word | non-strict capital files are text for every name anywhere in them; strict ref names keep ref semantics and also take every extra token. |
| S4-10 SHA-256 untested | `V2S4Sha256Files`, `V2S4Sha256Reftable` build `--object-format=sha256` repositories; the guide states SHA-256 is supported; the sha256 cells found no defect beyond the single-length patterns that review s4 named. |
| S4-3 rerere `MERGE_RR` advice "remove the file" | a non-strict file is never a ref, so there is no such advice (`test_s4_rerere_merge_rr_during_a_conflict_is_not_blind`). |
| S4-4 `reflog_pruned` | guide wording corrected: the count is the union's; in reftable format it is 0 (test: files at least 1, reftable 0). |
| S4-5 trailers | restated: this round's commit carries `Roadmap-Item: CON-PENDING-ID-ALLOCATOR` directly above `Co-Authored-By`; no item id is minted here. |
| S4-6 counts | `id_allocator_review_s3_fixes.md` corrected to the measured values. |
| S4-7 timeout kills read as ordinary kills | `test_id_allocator_mutation.sh` prints `KILLED(TIMEOUT)` and counts them. |
| S4-8 lstat then open | `_open_regular`: `O_NONBLOCK|O_NOFOLLOW` then `fstat` on the descriptor; test: a FIFO in the git directory is BLIND and does not hang. |
| S4-11 unclosed `open` | closed (`with`) in the FETCH_HEAD test. Other ResourceWarnings: not looked for in this round. |

## Mutants

Retired with a recorded reason: `V2S1-locked-head-not-a-tip-ported` (it survived at `a537c778` as well, measured; its input
is killed through the S3M28 mutant). Equivalent, measured (git resolves an upper-case name and a 40-digit prefix of a
64-digit name): `V2S4-S4M09-reviewer-s4`, `V2S4-token-case-folding-dropped`. Ported: 16 older mutants whose site moved.
New: `V2S4-*` (see the registry).

## Numbers

See the hand-back of the fixer; the counts of tests and mutants are measured at the commit that contains this page and
are not restated here, so that the page cannot go stale.
