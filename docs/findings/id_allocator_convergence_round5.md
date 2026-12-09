# Id allocator review convergence: round 5 (last round of the budget)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09 |
| Status | active (PROVISIONAL: the round-5 change has no independent review verdict yet) |
| Tool | `scripts/workable-items/id_allocator.py` (revision 5) |
| Review budget | R_max 5 (§11.4.276); this is round 5, the last; a NO-GO now goes to an operator decision (§11.4.276(E)(3)) |

## Table of contents

- [Convergence assessment](#convergence-assessment)
- [Findings of review round 4 and their fate](#findings-of-review-round-4-and-their-fate)
- [Class enumeration: content a source skips](#class-enumeration-content-a-source-skips)
- [Re-run of the earlier class enumerations](#re-run-of-the-earlier-class-enumerations)
- [RED and GREEN](#red-and-green)
- [Mutants](#mutants)
- [Owed and UNCONFIRMED](#owed-and-unconfirmed)
- [Evidence index](#evidence-index)

## Convergence assessment

Review round 4 (report `review_idalloc_r4.md`, evidence `/mnt/DATA7TB/claude-tmp/rv-idalloc-r4.IeEsbI/`)
returned NO-GO with one important source defect (N1), six surviving reviewer mutants (N2), three
argument defects (N3, N7) and four documentation findings (N5, N6, N8, N9), plus a design question
(N4). Revision 5 answers each one. N1 is the first member of a class nobody had named, "content a
source skips"; revision 5 closes the class by its design rule, not by the member: a mention only
ever BLOCKS a number, so the tool reads every blob in every view it can decode, and a container
it cannot expand is CANNOT READ (exit 2 for `next` and `reserve`), never "free". The class was
then enumerated with a control-needled instrument (below) and every member's fate is recorded.

This is the author's assessment, not a verdict; the independent round-5 review decides.

## Findings of review round 4 and their fate

| Id | Fate in revision 5 | Test (RED on the revision-4 tool) |
| --- | --- | --- |
| N1 | Fixed class-wide. Every blob is read (the 8000-byte binary skip is gone); views: raw, UTF-16/UTF-32 at every alignment (padded to a whole code unit), markup tags removed, and the content of gzip, bzip2, xz, zstd, zip and PDF Flate streams, nested up to 3 levels and 512 MiB per blob. An unexpandable container is CANNOT READ. Commit and tag messages get the same views. | `test_r5_tracked_sqlite_copy_at_other_path_is_read`, `..._binary_window_mention_is_read`, `..._wide_encodings_are_read`, `..._wide_mention_at_end_of_blob_is_read`, `..._compressed_containers_are_read`, `..._zstd_container_is_read`, `..._pdf_flate_stream_is_read`, `..._markup_split_mention_is_read`, `..._unreadable_container_is_partial`, `..._unsupported_archive_is_partial`, `..._expansion_budget`, `..._expansion_depth`, `..._wide_commit_message_is_read` |
| N2 | RY5, RY17, RY18, RY23, RY26 adopted VERBATIM with one real-path test each; RY15 PORTED (its site is gone; the port reinstates the 8000-byte skip and is killed). Also adopted the five reviewer mutants that were already killed (RY1, RY2, RY4, RY16) so they stay killed; RY2 survived the NAMED mode and got its own test. RY7 is INVERTED (R5-no-link-is-proof) by the N4 decision. The branches round 4 named untested now have tests: no top level, internal-error catch-all, half-written registration, huge digit reservation names under reftable; plus a stray file in the registrations directory. | `test_r5_ry26_...`, `..._ry2_...`, `..._ry23_...`, `..._ry18_...`, `..._ry17_...`, `..._ry5_...`, `..._no_top_level_is_blind`, `..._internal_error_is_blind`, `..._half_written_registration`, `..._stray_file_in_registrations_is_ignored`, `..._huge_digit_reservation_names_on_reftable` (these pass on the revision-4 tool too: they pin behaviour that was right, so that the mutants are killed) |
| N3 | Fixed: an empty id (`--id ""`, `--id=`, `check ""`) is usage 64. | `test_r5_empty_id_is_usage` |
| N4 | Operator brief: the conservative default. A `prunable` worktree whose path is present but holds no `.git` link is "cannot tell" (exit 2 for `next`/`reserve`), no longer "proven not a member". REVERSIBLE (one line in `classify()`, mutant R5-no-link-is-proof) and AWAITING OPERATOR CONFIRMATION; recorded in the guide's Membership section. | `test_member_stale_prunable_path_is_not_read` (path recreated without a `.git` link gives exit 2) |
| N5 | Guide corrected: "refs are files" was false under reftable; the branch is now tested on a reftable clone. | `test_r5_huge_digit_reservation_names_on_reftable` |
| N6 | Guide Limits now name per-worktree refs of other worktrees (`refs/worktree/*`, `refs/bisect/*`); not fixed (`git gc --prune=now` also deletes such commits; this repository has 42 worktrees and 0 such refs). | none (a limit) |
| N7 | Fixed: a positional id on `next`/`audit`/`reserve`, `--id` on `next`/`audit`, `--purpose` off `reserve` are usage 64. | `test_r5_argument_a_command_does_not_take_is_usage` |
| N8 | Docstring EXIT text aligned: `audit --no-tree-scan` is not partial (audit reads only database copies). | none (text) |
| N9 | NOT done: the commit still carries `Roadmap-Item: UNFILED - owed`. Filing the Roadmap item is owed. | none |

## Class enumeration: content a source skips

Instrument: `/mnt/DATA7TB/claude-tmp/r5-idalloc.Ag6u0z/enum_skipped_content.py`, one fresh repository
with one tracked blob per member, each naming its own number, run through the real CLI of the
revision-4 and revision-5 tools (`out/enum_skipped_content.log`). Positive control CON-801 (plain
tracked text) is USED on both; negative control CON-899 (written nowhere) is free on both, so a
"free" below is a real absence of reading, not a blind instrument.

| Member | Rev 4 | Rev 5 | Fate |
| --- | --- | --- | --- |
| binary blob (NUL in the first 8000 bytes) | free | USED | fixed |
| tracked SQLite copy at another path (UTF-8 and UTF-16le databases) | free | USED | fixed |
| UTF-16 with BOM, UTF-16BE, UTF-32 text | free | USED | fixed |
| UTF-16/32 text whose LAST character is a digit | (found by the enumeration: the first rev-5 draft lost that digit) | USED | fixed, `test_r5_wide_mention_at_end_of_blob_is_read`, mutant R5-wide-tail-not-padded |
| gzip, bzip2, xz | free | USED | fixed |
| zip member, docx with the id split across XML runs, zip inside gzip | free | USED | fixed |
| PDF FlateDecode stream | free | USED | fixed |
| HTML with the id split by a tag | free | USED | fixed |
| damaged container, 7z, over 512 MiB, deeper than 3 levels | free | CANNOT READ (exit 2) | fixed (fails closed) |
| PDF ASCIIHexDecode (or another non-Flate) stream; PDF text through a font encoding | free | free | Limit (guide) |
| PNG `zTXt` (zlib inside another format) | free | free | Limit (guide) |
| id through an escape: JSON `-`, URL `%2D`, HTML `&#45;` | free | free | Limit (not the id grammar) |
| fullwidth digits, lowercase prefix | free | free | not an id |
| untracked working file | free | free | Limit (already listed) |
| Git LFS content (only the pointer is in git) | free | free | Limit (guide) |
| submodule content (another repository) | free | free | Limit (guide) |

Real tree check (read-only, `git cat-file` of `main`'s 12219 blobs through `texts()`, not the
whole tool): 38.2 s, 0 CANNOT READ, 0 numbers found only in a non-raw view; the 7 custody-only
numbers (781, 1045, 2124, 2356, 4112, 4280, 4873) are found in `docs/custody.db`; control CON-001
found, fabricated CON-987654 not found (`out/real_main_containers.log`).

## Re-run of the earlier class enumerations

The reviewer's own probe script `probes_r4.py` was run unchanged against the revision-4 tool and
the revision-5 tool (`out/probes_r4_old.log`, `out/probes_r4_new.log`). Every difference is an
intended fix: P3 (`reserve --id ""`) now 64 with no ref created; P4 and P4b (stray positional id)
now 64; P5 (tracked SQLite copy, UTF-16 text) now USED; P8 (prunable path without a `.git` link)
now exit 2 by the N4 decision. Every other probe (P1 per-worktree refs of another worktree, still a
Limit; P2 reftable; P6; P7 a million zeros; P9 unknown worktree) answers the same. The reviewer's
`r4_witness.py` was run against revision 5 (`out/witness_new.log`, results in the hand-back).

## RED and GREEN

- RED: the final suite against the revision-4 tool (`b8626df8`, sha256 `32e758d6…`): 108 tests,
  34 failures and 2 errors, all in the round-5 tests and the N4 test
  (`out/final_red_old_tool.log`).
- GREEN: the final suite against revision 5, twice, under `bwrap --unshare-net --clearenv`: 108
  tests OK both times; the outcome lines (timings stripped) hash to the same sha256
  `64f3ef2d…` (`out/final_suite_run1.log`, `out/final_suite_run2.log`).

## Mutants

123 mutants, each applying exactly once. Named mode (each mutant against its named tests,
baseline green on 96 tests): 123 killed, 0 survived (`out/final_mut_named.log`). Full mode (each
mutant against the whole 108-test suite) is in `out/final_mut_full.log`; its result is reported
with the independent review request, not here, because it finished after this record was written.

The reviewer's `r4_witness.py`, run against revision 5 (`out/witness_new.log`): RY1, RY2, RY4, RY5,
RY16, RY17, RY18, RY23, RY26 KILLED by the whole suite, each with a witness that differs between
the tool and the mutant; RY15 and RY7 do not apply (find text absent: RY15's site is gone, RY7's
site was changed by the N4 decision; both are carried as R5 ports in `id_allocator_mutants.py`).

## Owed and UNCONFIRMED

- N4 operator confirmation of the conservative default (reversible).
- N9: a filed Roadmap item; the trailer stays `Roadmap-Item: UNFILED - owed`.
- The whole tool was not run on the real repository (it would open other worktrees' WAL
  databases); its run time over every tip is UNCONFIRMED. Only `main`'s tree was measured.
- zstd containers need Python 3.14 (`compression.zstd`); on an older Python a zstd blob is CANNOT
  READ, and `test_r5_zstd_container_is_read` SKIPs there (it ran and passed on this host, 3.14.4).
- Defensive branches with no behavioural test (listed in the guide).
- The content limits listed above stay unread.

## Evidence index

Sandbox `/mnt/DATA7TB/claude-tmp/r5-idalloc.Ag6u0z/` (not in the repository); sha256 of each file is
in `out/SHA256SUMS`.
