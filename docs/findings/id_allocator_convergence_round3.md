# Id allocator review convergence: round 3 (structural round)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09 |
| Status | active (PROVISIONAL: the round-3 change has no independent review verdict yet) |
| Tool | `scripts/workable-items/id_allocator.py` (revision 3) |
| Review budget | R_max 5 (§11.4.276); this is round 3, made structural by §11.4.276(E)(1) |

## Table of contents

- [Convergence assessment](#convergence-assessment)
- [Classes closed class-wide](#classes-closed-class-wide)
- [Single findings](#single-findings)
- [Mutants](#mutants)
- [Equivalent or untested members](#equivalent-or-untested-members)
- [Owed](#owed)

## Convergence assessment

Review round 2 (evidence `/mnt/DATA7TB/claude-tmp/rv-idalloc-r2/`) returned NO-GO. Two signals
forced a structural round under §11.4.276(E):

1. One class reappeared across rounds: round-1 E8 ("read every worktree's database") and round-2
   S2 (a stale `prunable` registration whose path now holds an unrelated directory was read and,
   with another schema, made every vehicle BLIND) are one class: WHICH files belong to the
   database-copy source set. Revision 2 fixed the instance (list worktrees) without a membership
   rule.
2. A finding reappeared: round-1 E4 / round-2 F5 (ids above 2^63-1: `next` printed
   `CON-9223372036854775808`, `reserve` created a ref for it, a 20-digit reservation ref made
   `next` print a 21-digit id). Revision 2 bounded nothing.

The round-3 answer replaces the instances with two predicates, each applied at every member of
its class, plus fixes for the single findings S3 to S10a. It is the author's assessment, not a
verdict; the independent round-3 review decides.

## Classes closed class-wide

**(a) Membership of the database-copy source set.** One predicate, `member_worktrees()`:
an entry of `git worktree list --porcelain` is read only when it is not `prunable` (nothing is run
or opened there) and git, run inside it, reports this repository's common directory AND that path
as its top level. Members of the class and their controls:

| Member | Negative control (must NOT be read) | Positive control (must be read) |
| --- | --- | --- |
| stale registration | `test_member_stale_prunable_path_is_not_read` | `test_sibling_worktree_uncommitted_db_counts` |
| path now holding another repository | `test_member_requires_same_common_dir` | same |
| bare entry (rejected because rev-parse fails, exit 128) | `test_member_bare_entry_is_not_read` | `test_rv3_main_worktree_db_counts_from_linked` |
| entry whose per-worktree `core.worktree` points elsewhere (same common dir, top level not the listed path; only the top-level comparison rejects it) | `test_member_requires_toplevel_equal_to_path` | same as above |
| unreadable copy in a member | (must be BLIND) `test_rv1_sibling_unreadable_db_is_blind` | same as above |
| `--db FILE` | explicit, read by design wherever it is | `test_extra_db_file_counts` |

**(b) The int64 id-value domain** (`ID_MAX = 2^63-1`, the engine's `nextID` range). One bound,
applied at every input and output:

| Member | Behaviour | Test (negative / positive control) |
| --- | --- | --- |
| database row | BLIND naming the copy | `test_domain_db_row_over_int64_is_blind` / `test_domain_db_row_at_int64_leaves_no_room` (`2^63-2` gives `2^63-1`) |
| reservation ref | BLIND naming the ref | `test_domain_reservation_ref_over_int64_is_blind` |
| `--id` / `check ID` | usage error 64 | `test_domain_given_id_over_int64_is_usage` (`2^63-1` itself accepted) |
| free-text mention | dropped, counted `mentions_out_of_range` | `test_domain_mention_over_int64_is_counted_not_used` |
| `next` output | BLIND when no id is left | `test_domain_db_row_at_int64_leaves_no_room` |
| `reserve` output | BLIND, no ref above the bound | `test_reserve_never_reserves_above_int64` |

## Single findings

| Finding | Change | Test |
| --- | --- | --- |
| S3 URI metacharacters | `ro_uri()`: `Path(path).resolve().as_uri() + "?mode=ro"` | `test_uri_metacharacters_in_paths` (`#`, `?`, `%`, and a `TMPDIR` holding `#` and `?`; no new file in the root) |
| S4 WAL side files | documented in the tool and the guide; `immutable=1` not used | none (documentation) |
| S5 `created_at` over-merge | a `created_at` shared by several rows of one copy is a batch stamp, never an identity; a remaining `created_at`-only merge between different titles is printed as `ADVISORY` | `test_audit_batch_created_at_is_not_identity`, `test_audit_created_at_only_merge_is_advisory` |
| S6 reserve budget | only a lost race spends the budget; exhaustion raises `Blind` (exit 2, "contention") | `test_reserve_skips_do_not_consume_race_budget`, `test_reserve_lost_races_is_contention_not_refusal` |
| S7 more text sources | annotated tag objects (chains followed), ref names, every stash entry (reflog, with index and untracked commits; their database copies too) | `test_annotated_tag_message_is_read`, `test_ref_name_is_read`, `test_older_stash_entries_are_read` |
| S9 documentation | re-measured figures, `next` is advisory, bare-entry docstring, label meaning | guide and `id_allocator_mutants.py` docstring |
| S10a bare `rm -rf` fallback | guarded `${VAR:?}` form: base `/tmp` or at least two components deep, sandbox exactly `$base/idalloc-mut.<8>`; why `safe_rm_rf` cannot be used under `--clearenv` is documented | none (cleanup path) |

## Mutants

The reviewer's RV1-RV6 are adopted with their find and replace text verbatim (checked by script
against `rv-idalloc-r2/reviewer/r2_mutants.py`). Results are in the commit message of the
round-3 change. The first run of the round-3 set showed `R3-member-no-toplevel` SURVIVING: its
listed killer was the bare-entry test, which cannot kill it (a bare entry is already rejected
because rev-parse fails). A fixture that only the top-level comparison rejects was then built
(per-worktree `core.worktree`), observed RED on the mutant (`CON-501` instead of `CON-008`) and
GREEN on the tool, and made the mutant's killer.

## Equivalent or untested members

- The `prunable` pre-filter of (a) is defence in depth: every stale path it skips is also
  rejected by the common-dir or top-level comparison, so a mutant that removes it is equivalent
  on every fixture found. It is kept so that nothing is run at a stale path.
- S4 and S10a have no behavioural test.
- Uncovered shapes are listed in the guide's Limits: text in non-tip trees, reflogs other than
  `refs/stash`, unreachable objects, other clones.

## Owed

- Re-measurement of revision 3 on the real repository (not run: it would leave WAL side files in
  other worktrees).
- The independent round-3 review.
- Everything owed by the guide's Departures (engine wiring, cross-clone reservations, the gate).
