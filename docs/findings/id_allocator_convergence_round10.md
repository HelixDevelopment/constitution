# Id allocator: structural replacement after review r5 of revision 9 (revision 10)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-15 |
| Last modified | 2026-12-15 (revision 2: false claims about `<name>_content` corrected, see round 11) |
| Status | superseded by [round 11](id_allocator_convergence_round11.md): review round 1 of the new budget returned NO-GO on revision 10 |
| Tool | `scripts/workable-items/id_allocator.py` (revision 10) |
| Review budget | review r5 of revision 9 was round 5, the last of the budget that began with revision 6, and returned NO-GO; by the operator decision of 2026-12-09 that starts an automatic structural replacement with a NEW budget of 5 rounds. Revision 10 is that replacement; its review is round 1 of the new budget. |
| Roadmap item | CON-2001 |

## Table of contents

- [What review r5 found](#what-review-r5-found)
- [What was replaced](#what-was-replaced)
- [Findings of review r5 and their fate](#findings-of-review-r5-and-their-fate)
- [RED and GREEN](#red-and-green)
- [Mutants](#mutants)
- [Final runs on the frozen tree](#final-runs-on-the-frozen-tree)
- [Owed and UNCONFIRMED](#owed-and-unconfirmed)

## What review r5 found

Review r5 of revision 9 (`/mnt/DATA7TB/claude-tmp/reviews/ida_r5_review.dzqDtb/`) returned NO-GO
with seven findings and eight mutants (RV1 to RV8). The main one (F1): revision 9 decided that an
FTS table is contentless by matching its CREATE text with a regular expression, and spellings the
expression did not know (`content=""`, `content=[]`, a quoted or bracketed module name, a comment)
were read as tables with stored text, so an id in them was named free. The others: FTS4 with an
empty content option untested (F2); the side-effect checks DB02/DB03 not run for a sibling
worktree, and `-shm` not compared (F3); the decoder of the `items` fields tested by hand-picked
cases instead of a generated matrix (F4); no test that a lower-case reservation ref is not a
reservation (F5); a non-UTF-8 byte in a CREATE text made the whole run BLIND (F6); and the ADV11
claim that every control character is folded was false for `\x1c` to `\x1f` (F7).

## What was replaced

The database read was rewritten instead of patched, so that no rule depends on parsing SQL text:

- **Private snapshot.** The tool never opens a database copy it finds. It reads the file, its
  `-wal` and its `-journal` (each may be missing) twice; when both reads agree it writes them to a
  private temporary directory and sqlite opens only that copy. If the two reads differ it tries
  again (up to `SNAPSHOT_TRIES` = 5), then stops with BLIND ("changed while it was read"). A
  read-only open of the original was dropped because it still writes the `-shm` file and cannot
  roll back a hot journal. A committed copy (`tree`) is staged the same way from the three blobs.
- **Tables from the catalogue.** The list of tables comes from `pragma_table_list` (types
  `table`, `shadow`, `virtual`), never from the CREATE text; the schema table itself is read, so an
  id in a column DEFAULT is found. Every value is read as bytes (`text_factory = bytes`), so a
  CREATE text or a value that is not UTF-8 no longer makes the run BLIND (F6).
- **A virtual table is read only when proven readable.** It must have the hidden column of a
  full-text table (`rank` for FTS5, `docid` for FTS3/4 in `PRAGMA table_xinfo`), pass the FTS
  integrity check, scan its declared columns without an error, and return no NULL cell.
  Anything else is CANNOT READ: the scan is partial, `next` is BLIND and a free answer from
  `check` is UNKNOWN. This covers every contentless spelling, an external-content table whose
  content table is missing, empty, stale or an ordinary table named `e_content` that lacks the
  indexed row, R-tree auxiliary columns, `fts5vocab` and unknown modules (F1).

  *Corrected in revision 11 (2026-12-15).* The text first published here said a table was also
  read when it had "a `<name>_content` shadow table", that "no `_content` table is created
  whatever the spelling" of a contentless table, and listed "a table named like a shadow table"
  among the CANNOT READ cases without saying which table. The first two were false and the third
  was misleading: an ORDINARY table the user names `<fts>_content` is not created by sqlite but
  is still listed as `shadow`. Revision 10 took a full-text table as readable and read only
  `<name>_content` whenever the catalogue listed that name as `shadow`, but the catalogue lists
  ANY table named `<fts>_content` as `shadow`, including an ordinary table the user created; a
  contentless table next to such a table was named free (review round 1 of the new budget, F1).
  Revision 11 removed that shortcut: every full-text table is read through the table itself, and a
  NULL cell counts as stored text only when a rolled-back sentinel write proves it. See
  [round 11](id_allocator_convergence_round11.md).
- **ASCII-only folding.** `title_key`, the note chain and the different-notes check fold only the
  six ASCII whitespace characters; `\x1c` to `\x1f` and every non-ASCII character are kept, so two
  titles that differ only there are two titles (F7).

## Findings of review r5 and their fate

| Finding | Fate |
| --- | --- |
| F1: contentless detection by DDL regex misses spellings | Fixed by replacement (see above): no DDL parsing. Generated rules: every spelling of the empty content option (FTS4: 5, FTS5: 6), every spelling of the module name (5 per module), and the options that change what is stored, each in all four copy sources: CANNOT READ. An external-content table on an ordinary table or a view is still read (no over-block). |
| F2: FTS4 `content=""` untested | Test gap closed by the same generation (FTS4 and FTS5). RV3 adopted (RE3, ported) and killed. |
| F3: DB02/DB03 not run for a sibling, `-shm` not compared | Fixed. `wal_shm_untouched` and `hot_journal` rules run for every copy source; they compare the database, `-wal`, `-journal` and `-shm` bytes, the directory listing and `git status` before and after. RV1 and RV2 adopted (RE1, RE2, ported) and killed. |
| F4: decoder matrix by hand | Fixed. `test_r10_adv13_decoder_matrix` and the generated `R10-decoder-*` mutants cover every error handler (`strict`, `replace`, `backslashreplace`, `ignore`) on every decoded `items` field. RV4 and RV8 adopted (RE4 verbatim, RE8 ported) and killed. |
| F5: lower-case reservation ref untested | `test_r10_lowercase_reservation_name_is_not_a_reservation`. RV5 adopted verbatim (RE5) and killed. |
| F6: non-UTF-8 byte in a CREATE text makes the run BLIND | Fixed: bytes read throughout; rule `ddl_bytes` (the table is read, no BLIND). |
| F7: ADV11 claim false for `\x1c`..`\x1f` | Decided: fold ASCII whitespace only. ADV11 text corrected; `test_r10_adv12_only_ascii_whitespace_is_folded` (both orders). |

RV6 (union without the root in `audit`) and RV7 (every FTS table CANNOT READ) were adopted as RE6
and RE7 and are killed by `test_audit_is_order_independent` and by the external-content and stored
FTS rules.

## RED and GREEN

- RED (tool of revision 9, commit `882ae75e7d270fef6d589fc77c235533f84afaf2`, against the new
  tests before the tool changed): the generated cells and the round-10 tests, 275 tests, 200
  failures, 0 errors (`red_rev9.txt`): 197 failing generated cells (every contentless spelling the
  revision-9 expression did not know, the `-shm` comparison in every source, the tree source with
  a `-wal`, the CREATE text that is not UTF-8, the external-content tables whose content table is
  missing, empty, stale or an ordinary table named `e_content`, R-tree, `fts5vocab`, unknown
  module), DB09, and ADV12 in both
  orders. A second RED batch (`red_rev9_part2.txt`, 10 tests: 11 failures, 1 error): the hot
  journal in all four sources (the working-tree copy went BLIND, "attempt to write a readonly
  database"; the committed copy answered UNKNOWN), the column DEFAULT in all four sources, and the
  snapshot test (revision 9 has no snapshot). ADV13, the lower-case reservation test and the
  rule-coverage test passed on revision 9: they guard behaviour revision 9 already had (F4 and F5
  were test gaps).
- GREEN (tool of revision 10): the whole suite, 447 tests, OK (`green_full_1.log`, 421 s).
- The reviewer mutants applied VERBATIM to revision 9 (`tests/id_allocator_rv_verbatim.py`): 8
  of 8 killed on behaviour (each named test passes on revision 9 and fails on its mutant;
  `rv_verbatim_probe.log`, then again in the final runs).

Evidence: `/mnt/DATA7TB/claude-tmp/reviews/ida_r6/`.

## Mutants

`scripts/workable-items/tests/id_allocator_mutants.py` now holds 222 mutants (191 in revision
9): 26 mutants whose site was in the replaced read code are PORTED (`_RETIRED_R10` names the ones
they replace; each removes the same input or the same check on the new code), the reviewer's RV1
to RV8 are adopted as RE1 to RE8 (RV1 to RV6 already name the round-2 set), 13 R10-* mutants
cover the new code, and 10 R10-decoder-* mutants are generated (every error handler on every
decoded `items` field, minus those a named mutant already covers).

The first named run (`mutation_probe_1.log`) left six survivors; each was investigated:

| Survivor | Cause | Fate |
| --- | --- | --- |
| R10-decoder-created-replace, -backslashreplace, -ignore; RE8 | Test gap: in ADV13 the `created_at` values of one copy decoded alike under a lossy decoder, so audit took them as a batch stamp (never an identity) and the lossy decode was invisible. | Each row now carries a unique suffix; all four killed (checked one by one before the final runs). |
| RE3 (ported at the scan-error return) | Equivalent: a contentless FTS4 table fails the integrity check first (measured on sqlite 3.46.1: "SQL logic error"), so the scan-error return is never reached for it. | RE3 ported to the integrity-check return, where a contentless FTS4 table is stopped; killed. The scan-error return stays covered by R10-scan-error-readable (FTS5 tables that refuse to scan). |
| R10-note-chain-not-folded | Equivalent: the only caller of `note_chain` (`different_notes`) passes titles it has already folded. | The second fold was removed from `note_chain` (no behaviour change; docstring states the caller folds); the mutant has no site and was removed. Folding is still covered by RC10-PORTED, R10-ws-unicode-folded, R10-strip-unicode-ws and R10-paren-unicode-ws. |

## Final runs on the frozen tree

The five code files were hashed before the runs (`final_tree_sha256.txt`) and checked again
after them (`final_tree_verify.txt`): id_allocator.py: OK; tests/test_id_allocator.py: OK; tests/id_allocator_mutants.py: OK; tests/test_id_allocator_mutation.sh: OK; tests/id_allocator_rv_verbatim.py: OK; verify_rc=0.

| Run | Started | Load at start | Result | Seconds |
| --- | --- | --- | --- | --- |
| Unit suite A | 2026-12-15 18:41:44 CET | 15.61 | 447 tests, OK, exit 0 | 389 |
| Unit suite B | 2026-12-15 18:48:13 CET | 14.57 | 447 tests, OK, exit 0 | 335 |
| Named mutation A | 2026-12-15 18:53:48 CET | 17.80 | killed 222, survived 0, exit 0 | 869 |
| Named mutation B | 2026-12-15 19:08:17 CET | 6.51 | killed 222, survived 0, exit 0 | 806 |
| Reviewer mutants verbatim on revision 9 | 2026-12-15 19:21:43 CET | 13.63 | 8/8 killed on behaviour, exit 0 | 19 |

Evidence: `suite_final_A.log`, `suite_final_B.log`, `mutation_named_final_A.log`, `mutation_named_final_B.log`, `rv_verbatim_final.log` in `/mnt/DATA7TB/claude-tmp/reviews/ida_r6/`. All runs used
`nice -n 10`, one at a time. The sha256 of every evidence file is in `evidence_sha256.txt` in the same directory
(that list itself: `402a86cd3333febfec83e92e88c6e08728db7cce80dc6584a7231dc199958191`). The GREEN
line above (`green_full_1.log`) ran before the two equivalent mutants were resolved and the ADV13
suffix was added; the final runs are on the frozen tree.

## Owed and UNCONFIRMED

- The independent review of revision 10 (round 1 of the new budget); revision 10 is PROVISIONAL.
- The full-mode mutation run (the whole suite against every mutant) is owed; only the named mode
  ran.
- The private snapshot copies the whole database into a temporary directory on every run; for a
  large database this costs time and space. Measured sizes stay small in this repository; a size
  limit is not set.
- A database that changes on every one of the five read attempts stops the run with BLIND; it never
  names an id free.
- The working-tree database of this repository holds no virtual table (measured on a scratch copy
  on 2026-12-15: 12 tables and 1 view), so the CANNOT READ paths do not fire on it today.
- Ids split across overflow pages of a large database: UNCONFIRMED (unchanged).
- The probe of revision 9 that opened the database copies of other worktrees (round 9 record) may
  have touched their `-shm` files; revision 10 never opens a found copy, so it cannot do so again.
