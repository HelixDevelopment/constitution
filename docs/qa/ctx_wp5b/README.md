# Context efficiency WP5b: evidence

| Field | Value |
| --- | --- |
| Revision | 5 |
| Created | 2026-12-26 |
| Last modified | 2026-12-28T13:00:00Z |
| Status | active |

## Table of contents

- [What was run](#what-was-run)
- [Results](#results)
- [Round 2 (review of PR 151)](#round-2-review-of-pr-151)
- [Round 3 (review of PR 151, findings D1 to D7)](#round-3-review-of-pr-151-findings-d1-to-d7)
- [Round 4 (structural fix of the write path, findings N1 to N7)](#round-4-structural-fix-of-the-write-path-findings-n1-to-n7)
- [Honest gaps](#honest-gaps)

## What was run

- `tests/context/test_carrier_generate.sh`: 46 passed, 0 failed (34 s). `tests/context/test_carrier_generate_mutation.sh`: 10 of 10 mutations killed (517 s).
- The adapted scripts of the full tree (`adapted_scripts_runs_full_tree.txt`): every one exited 0 except `covenant_compact_excerpts_mutation_test.sh`, which failed once (the sandbox lacked `carrier_body.sh`; fixed, re-run rc 0). The Python scripts were run directly where cheap: `test_translation_anchor_citations.py` PASS; `progressive/validate_structure.py` FAILs in `test_no_placeholders` on `progressive/evidence/STRUCTURE.json:26` and does so on an unchanged `git archive` of HEAD too (not caused by this change).
- `scripts/context/thin_tree_matrix.sh` on the committed revision `7a08343af` (`thin_tree_matrix_result.tsv`): a `git clone --no-local` with origin removed, twice; the second clone had all four carriers generated as the `cards` form (CLAUDE.md 746,803 B full, 163,129 B thin). The 32 INVALID or UNVERIFIED rows of `docs/qa/ctx_wp5b_f7/thin_carrier_red_runs_round2.tsv` (list: `docs/qa/ctx_wp5b_f7/invalid_unverified_rows.txt`) were run in both clones, one at a time, fake HOME, per-run cap 600 s.

## Results

Of the 32 rows (20 + 9 + 1 + 2; the matrix prints the last verdict line twice, one script):

| Verdict | Count | Scripts |
| --- | --- | --- |
| SAME-PASS (rc 0 full and thin; the row is now resolved) | 20 | link_check, consumer_migrate_red, setup_prompt_latest_present, superspec_exclusion_topology, consumer_setup_bytes, chaos_stress, round2, round5, pdftotext dependency, install_agent_extensions, link_authority, install determinism, e2e, security, canonical_root_layout, setup_prompt round3, round4, round5_stops, round7, no_head_red_builder |
| BOTH-FAIL-SAME-RC (same rc in both states, so NOT a thin-carrier effect; the INVALID cause is the environment or the test itself) | 9 | test_io_trace_red (77), cm_decisions_override_valid_mutation_test (1), superspec_exclusion_test (77), decisions round10, round11, round4, install test_agent, pi-constitution test_cli, setup_prompt_behaviour |
| FULL-ONLY-FAIL | 1 | decisions round3 (full: pass 185 fail 2; thin: pass 187 fail 0; the cause is not investigated: UNCONFIRMED, possibly time or order dependent) |
| CAPPED (cap 600 s) | 2 | docs/test_no_dead_methodology_link.sh (full rc 0 in 294 s, thin hit the cap: UNVERIFIED, possibly a real thin slowdown), install/test_setup_script.sh (both states hit the cap) |

THIN-ONLY-FAIL: 0. The 9 BOTH-FAIL rows were not diagnosed; their last output lines are in the TSV.

## Round 2 (review of PR 151)

Findings F1 to F15 of the round-1 review were fixed as classes (journal-first writes, signal rollback, recorded sha256, lock, exclusive temp files, `--emit` refusals, exactly-one-mode, `carrier_body` in the account-name gate, matrix committing the thin tree, tighter classes gate). Every number below was measured in this round; files are in this directory.

- `tests/context/test_carrier_generate.sh`: **128 passed, 0 failed** (`test_carrier_generate_round2.txt`; 3.5 min). It now covers SIGKILL recovery from the journal, SIGTERM and SIGINT rollback, a thin root declared full, `--emit` refusals, exactly-one-mode, the recorded sha256 (an emptied or thin full text fails `--check --form full`), symlinked roots, lock and clean errors, a damaged journal, a consistent partly-full tree (C10c), and `context_mode.sh` guards (empty or unparseable router, operator-owned monolith file).
- `tests/context/test_carrier_generate_mutation.sh` (`mutation_run_round2.txt`, 64 min): control passes, **28 of 30 mutants killed**. Two survived: M16 (`--emit` into the root) is an EQUIVALENT mutant (the per-carrier protect check refuses the same call), so it was removed; M28 (partly full allowed) survived because C10 was refused by another guard, so C10c was added with a consistent partly-full tree, and M28 was then checked on its own with `CG_FAILFAST=1`: killed at C10c. The full 29-mutant run was NOT repeated after that change (UNVERIFIED as one run).
- Matrix at a COMMITTED thin tree (the thin flip is committed in the throwaway clone; the header line of each file records the revision and the thin commit). `thin_tree_matrix_round2_committed_head.tsv` (rev e534f84, cap 1500 s): SAME-PASS: cm_pr_delivery_account_name_free (**exit 0 on the thin tree, F6**), cm_carrier_script_classes, test_session_usage, test_no_dead_methodology_link, test_templates_layout, test_setup_prompt_round4, test_pdftotext_setup_dependency, test_no_head_red_builder, install/test_e2e, and the state_fields, release_gate and pr_delivery_anchor mutation tests. THIN-ONLY-FAIL: `test_status_summary_archive.sh` (37 pass / 2 fail thin vs 39 / 0 full): the pointer in a carrier is relative to the carrier's own directory, so the test now stages the full text at a root-like path; re-run on a flipped clone: **39 passed, 0 failed** (not re-run through the matrix). CAPPED: `test_round7_ambient.sh` (full 892 s rc 1, thin hit the 1500 s cap). BOTH-FAIL: round4, round8, full_automation (same rc, same counts).
- `thin_tree_matrix_round2_capped_and_both_fail.tsv` (rev 26fcd9d, cap 3000 s): the two rows capped in round 1 are resolved: `cm_pr_delivery_account_name_free_mutation_test.sh` SAME-PASS (1514 s full, 1535 s thin, 122 cases); `test_layout_mutations.sh` BOTH-FAIL-SAME-RC (38 pass / 7 fail in both, 1817 s and 1875 s; cause not diagnosed: UNCONFIRMED). Diagnosed both-fail rows: `test_full_automation.sh` (27/7) and `test_round4_hardening.sh` (12/23) fail the same way in both states: the fixture consumer lacks `scripts/lib/setup_dependencies.sh`, so `setup.sh` exits 1 (seen for both, first FAIL lines named); `test_round8_git_env.sh` shows `setup.sh` rc 1 even in its no-ambient control (SU-4), same shape, cause not separately confirmed. These are fixture defects of the tests, owed, not thin-carrier effects.
- Classes table: **335 files classified, 52 `adapted-wp5a`, 11 `adapt`** (was 44 / 19). Newly adapted to read the full text through `carrier_body`: the layout harness, `test_layout_mutations`, `test_round4_hardening`, `test_templates_layout`, `test_full_automation`, `test_no_dead_methodology_link`, `test_status_summary_archive`, `test_session_usage`. The 11 remaining: `pi-constitution.ts`, the two fastcycle tests, `cm_canonical_root_clarity`, `cm_thin_carrier_delivery_mutation_test`, `prove_thin_carrier_matrix`, `setup.sh`, `sync_governance_twins`, `tests/decisions/repo_guard.sh`, and `test_round7_ambient`, `test_round8_git_env` (they copy only through the harness `lt_copy`, which is adapted, but the gate derives `adapt` for them).

### WP9 preconditions still unmet

The real carriers are not flipped. Owed before the flip: the 11 `adapt` rows; the fixture defect above (round4, round8, full_automation, layout_mutations); round7 on a thin tree with a cap above 1500 s; the `status_summary_archive.py` pointer base for a full text under `carriers/full/`; the 9 round-1 both-fail rows other than the ones above stay undiagnosed; the router and hooks (WP3, WP4, WP10); the full suite and gate sweep; an independent re-review.

## Round 3 (review of PR 151, findings D1 to D7)

Fixed as classes in `scripts/context/carrier_generate.py`; every number below was measured in this round (files in this directory).

- **D1 (overwrite of newer text).** Before a rollback, a recovery or a forward write replaces anything, every journalled file (the four roots, the four full-text files or links, `carrier_forms.tsv`) must be in one of the two states the journal knows (old or new sha256, expected link target). Otherwise the run exits 2 naming the file, overwrites nothing and keeps the journal; `--abandon-journal` sets a journal aside without restoring or deleting anything. A rollback first copies what it replaces to `<git-dir>/helix-carrier-backups/<time>-<pid>-rollback/`, and a finished or undone run keeps its journal copies there as `...-done` / `...-undone` (newest 3 kept). Tests: C29 (kill, then edit), C30 (git checkout and newer committed canon), C31 and C31d (edit while the writer runs), C32 (backup), C40 (edited declaration). The window between the check and the replace is closed in round 4 (see below).
- **D2 (`--emit`).** An existing target is overwritten only when it is a regular file with the generated-thin marker; full carriers of any checkout, tracked carriers of a submodule, links and directories are refused before anything is written (C33).
- **D3 (journal drop).** A journal is retired by ONE rename of its directory; a directory without `journal.json` is removed by the next `--write`; `drop_journal` removes `journal.json` first (C34).
- **D4 (F9).** `tests/context/test_carrier_generate.sh` builds every fixture from the FULL text of the carriers (root files, or `carriers/full/*.full.md` on a flipped checkout). On a throwaway clone with the flip committed: **165 passed, 0 failed** (`test_carrier_generate_round3_flipped_clone.txt`); on this branch: **165 passed, 0 failed** (`test_carrier_generate_round3.txt`). Round 2 recorded 101 passed, 27 failed there.
- **D5 (mutants).** The five reviewer mutants are adopted: RA (C35: O_EXCL, O_NOFOLLOW, a new temp name per call, a planted link not written through), RB (C36), RC (C37, with hook `HELIX_CARRIER_GENERATE_FAIL_ROLLBACK`), RD (C20 now also sends SIGHUP), RG (C38, hook `..._CORRUPT_ROLLBACK`). C20 now waits 60 s for its pause point. The mutation harness prints the killing check. One pass after the last code edit (`mutation_run_round3.txt`): control passes; 42 mutants in the file, **40 of 42 killed in that pass**; M01 was stale (its pattern gained a line) and was re-run alone after the pattern was updated: killed (C4); M22 SURVIVED and is recorded as an EQUIVALENT mutant and removed (the regular-file and marker checks of the emit target refuse the same planted links, and `atomic_write` replaces a link and never writes through it). The harness took 66 min. The 13 new mutants M31 to M43 were all killed.
- **Matrix subset (committed thin tree, rev a3a20a1c4, cap 1500 s; `thin_tree_matrix_round3_subset.tsv`):** SAME-PASS for `cm_carrier_script_classes`, `cm_pr_delivery_account_name_free`, `test_status_summary_archive` (39/0 full and thin) and `tests/context/test_carrier_generate.sh` (165/0 full, 165/0 thin: the F9 row). Exit 0. Only these four scripts were run in round 3; the other matrix rows were not re-run.
- **D6.** On a tree with no recorded sha256 the tool prints a NOTE on stderr (C39); detection of a truncated full text needs a recorded sha256, so it is a documented WP9 precondition, not a fix. Once a write recorded it, a truncated full text fails `--check` (C39b). `--check` on a read-only git directory still needs the lock (exit 2), and `carrier_forms.tsv` mode 0600 becomes 0644: not changed.
- **D7.** Corrected: the guide and docstring on `--emit` (it does not read the journal), the table reason of `context_mode.sh` (it imports when the carriers are thin), "the checkout is not touched" (a DIR inside the checkout is written), and the table reason of the generator test.

## Round 4 (structural fix of the write path, findings N1 to N7)

New item `CON-PENDING-CTXOPT-WP5B-STRUCT`, branch `task/v74-ctx-wp5b-struct`, supersedes PR 151 (which stays open). The write path of `scripts/context/carrier_generate.py` is a compare-and-swap state machine: no file of the journal is replaced unless its current content is one the journal knows, re-checked after the lock is taken, again in `write_journal`, and again at the replace (`renameat2` exchange, then the displaced file is re-fingerprinted and exchanged back on an unknown state). Details: `docs/scripts/carrier_generate.md`.

- **N1** (edit between plan and journal lost): plan snapshot re-verified in `write_journal` and before each replace. Checks C41 to C42i (edit between plan and journal, at every replace point, link re-pointed, `carrier_forms.tsv` edit) and the RACE fuzz scenario (28 points, edit intact every time).
- **N2** (prune deleted abandoned journals): only `done`, `undone` and `rollback` copies are pruned (newest 3); `abandoned` and `leftover` are never pruned (C43 and following).
- **N3** (reviewer mutants): R3A to R3G adopted, plus 23 new mutants N01 to N23 and 9 rewritten old ones; the harness holds 72 mutants.
- **N4** (temps after SIGKILL): `recover()` removes temps with a known sha and copies the others to a `-leftover` directory (C45, C45d; also temps inside a rollback backup directory, found by the fuzz).
- **N5** (`--emit`): refuses thin files that carry operator notes and roots of other flipped checkouts (C46 and following).
- **N6** (untruthful messages): every refusal states what was changed and how to recover; "nothing overwritten" is printed only when true.
- **N7** (rollback dirs): one rollback directory per journal.

Measured in this round, on the final tool and test code (head recorded in the PR):

- `tests/context/test_carrier_generate.sh`: **215 passed, 0 failed** (`test_carrier_generate_round4.txt` is the earlier 211-check run; the 215-check run is the full-tree row of `thin_tree_matrix_round4_subset.tsv`, 85 s).
- Interrupt fuzz (`tests/context/test_carrier_generate_interrupt.sh`, `interrupt_fuzz_round4_final.txt`): **826 points, 0 failed**, at stride 1 (every file operation) for SIGKILL full to cards (53), SIGKILL cards to full (60), SIGTERM full to cards (53), SIGINT cards to full (60), SIGHUP full to core (53), recovery interrupted by SIGKILL (100 and 106), by SIGTERM (100) and by SIGINT (106); stride 2 for SIGKILL mid-write (37 of 73); stride 3 for SIGHUP recovery mid-write (44 of 130); `--abandon-journal` interrupted (3 SIGKILL and 3 SIGTERM points, every operation); ENOSPC and the editor race (edit between plan and journal at 14 delays for 2 carriers). The full text survived at every point. The first run of the recovery scenarios found a real defect (a killed backup copy left a temp inside a rollback directory), fixed in `clean_temps`. `interrupt_fuzz_round4.txt` holds the earlier strided runs, some on code before that fix (annotated in its header).
- Thin-tree matrix subset on committed head `9afb85dbd` (`thin_tree_matrix_round4_subset.tsv`; the thin clone has the flip committed): `tests/context/test_carrier_generate.sh` SAME-PASS (215 passed, 0 failed on the full tree and on the flipped tree, which is the flipped-clone run), `cm_pr_delivery_account_name_free` SAME-PASS, `test_status_summary_archive` SAME-PASS (39/0 both), `cm_carrier_script_classes` BOTH-FAIL-DIAGNOSED (rc 1 on both trees: see the gaps).
- `compute_badges.sh --check`: MISMATCH on the Twins cell only (6/7 current while the CHANGELOG twins were stale); re-checked after the twins were regenerated, see below.
- Mutation harness (`mutation_run_round4.txt`): the FINAL full pass, run after the last edit of the tool and the tests: **71 of 71 mutants killed** (control and RED passed, exit 0). The first pass (`mutation_run_round4_first_pass.txt`, before the fixes below) killed 68 of 72; four survived: R3E2 (killed now by C52: a root edited after its replace and before the declaration leaves the declaration unreplaced), N02 (killed now by C54: without the exchange, the pre-check is the only protection), N23 (the fixture backup directory was pruned as the oldest one, so the temp vanished for another reason; C45d now names it with a future time and the mutant is killed) and N18 (the state check at the start of the write: EQUIVALENT, removed from the harness: every replace is preceded by its own `require_known_state` call, so the start check never changes an outcome; C53 pins the behaviour). One pause point `write-start` was added to the tool for C53; the pass above was re-run after it.
- `scripts/run_full_suite.sh --verify-manifest`: MANIFEST-OK after `--sync-guide` run in a throwaway clone and the guide copied back; `tests/context/carrier_fuzz_runner.py` is a `member` row covered by the interrupt test.
- Merged `github/main` (46a974b29, which contains ec2fe503e) into the branch; conflicts only in the CHANGELOG and `carrier_script_classes.tsv` (duplicate rows removed, the `adapted-wp5a` labels of this branch kept).

## Round 5 (review round 2 of PR 159: F1 to F12)

Fixes: F1 `--write` refuses a thin root that holds an operator note unless `--accept-root-change` (a copy goes to a never-pruned `-replaced` directory); F2 `swap_in` keeps the displaced file until it is proven to be a known state, holds SIGINT/SIGTERM/SIGHUP back while the exchange and the check run, and names the kept file if the undo fails; F5 docstring and docs no longer claim "one window"; F6 the replaced-files list is reported by callbacks (swap, undo), so "Nothing was overwritten" is printed only when true; F7 retention is 3 of EACH pruned kind; F8 the git directory is fsynced after the journal directory is created; F9 no personal path in `thin_tree_matrix.sh` (`MATRIX_EXTRA_PATH`) or in the evidence tables; F10 the interrupt fuzz has a core master, a `HELIX_CARRIER_GENERATE_NO_EXCHANGE=1` fallback run and an edit-then-signal run (`EDITSIG`: it passed on the round-1 tool too, so it is a regression net, not the discriminating test; the discriminating ones are R2-F2a/b in the probe); F12 `print_compact_excerpts.sh` says so when it falls back to the root file.

Measured (head recorded in the PR):

- `tests/context/test_carrier_generate.sh`: **251 passed, 0 failed** (`test_carrier_generate_round5.txt`). Against the round-1 tool the same test gives 236 passed, 12 failed (the F1, F2, F6, F7 and F8 checks), so the new checks discriminate.
- Mutation harness (`mutation_run_round5.txt`): **95 of 95 killed**. The one full pass had one survivor, N19 (abandoned directories prunable: the fixture held only one directory per kind, which per-kind retention never prunes); the test now creates 5 each (abandoned, leftover, replaced) and N19, R2-F1-replaced-dir-prunable and R2-F7 were re-run and killed. Two more survivors found in the partial pass before it (R2-F1-replaced-dir-prunable, R2-F6-undo-not-reported) were killed by new probe checks R2-F1d2 and R2-F6b. The tool did not change after the full pass; only tests were strengthened. The reviewer's mutants RV1 to RV12 are all in the harness and killed.
- Interrupt fuzz (`interrupt_fuzz_round5.txt`, stride 1): **1474 points, 0 failed**, including `KILL-core-to-cards`, `TERM-core-to-full`, three `NOEXCH-*` fallback scenarios and 16 `EDITSIG-*` scenarios.
- Thin-tree matrix subset on committed head 54d5168b0 (`thin_tree_matrix_round5_subset.tsv`): `test_carrier_generate.sh` SAME-PASS (251/0 on full and thin), `cm_pr_delivery_account_name_free` SAME-PASS, `test_status_summary_archive` SAME-PASS, `cm_carrier_script_classes` BOTH-FAIL-DIAGNOSED (the inherited `footprint.py` defect, same on `github/main`).

Honest limits (unchanged by this round): where `renameat2` is unavailable the replace falls back to `os.replace` and the window between check and rename remains (NOTE printed once); a writer that holds an OPEN file handle to the old file is not seen and cannot be closed from user space; owner, ACL and xattrs of a replaced file are not preserved; without `git` the lock and journal live in `<root>/.helix-carrier`; the Python `carrier_body` helper still exists in several copies (§11.4.251, not consolidated here); the independent narrow round-2 review is owed.

## Round 6 (narrow follow-up of the round-2 Opus delta review: N1, N2, N5)

Fixes: N1 a file kept because it holds bytes the journal does not know (a second edit or a stop signal coinciding with a failed undo, in `atomic_write` and `atomic_link`) is now named in the final error message and the `--check` wording says what really happens (the next `--write` copies it to a never-pruned leftover directory and then removes it; before it said "removes it"); N5 the closing sentence of the replaced-files message no longer says files "were not touched" when this run had already replaced some. N2 test gaps closed: `atomic_link` dropping a kept file, `--accept-root-change` with several noted roots, and the no-`renameat2` fallback reporting the replaced file.

Measured on committed head c772f073f:

- `tests/context/test_carrier_generate.sh`: **257 passed, 0 failed** (`test_carrier_generate_round6.txt`). RED before the fix: 253 passed, 5 failed (R2-N1a, N1c, N2a, N5 and one dependent line).
- Mutation harness (`mutation_run_round6.txt`): **107 of 107 killed** in one full pass on the final tool; 12 new mutants (R3-Q1 to Q8 reviewer-derived, R3-N1 x3, R3-N5). The reviewer's Q9 (the `.git` marker check) is not added: argued equivalent because `git rev-parse` still rejects those roots (argument, not proven by a tool).
- Interrupt fuzz, stride 1 (`interrupt_fuzz_round6.txt`): **1011 points, 0 failed**. Round 5 reported 1474 points; the difference in the point count was not diagnosed (UNCONFIRMED whether it is scenario-count dependent); every point passed.
- Thin-tree matrix subset (`thin_tree_matrix_round6_subset.tsv`): `test_carrier_generate.sh`, `cm_pr_delivery_account_name_free`, `test_status_summary_archive` SAME-PASS; `cm_carrier_script_classes` BOTH-FAIL-DIAGNOSED (inherited `footprint.py` defect).

Follow-ups, not fixed: N3 (`--abandon-journal` across file systems exits 2), N4 (SIGKILL after state save, then a refusal). Both are nits. Honest limits unchanged from round 5. A narrow Opus check limited to N1, N2 and N5 is owed.

## Round 4 gaps (stated, not hidden)

- `cm_carrier_script_classes.sh` FAILS on `github/main` itself (re-measured in round 5 in a clone of `github/main` 46a974b29: 1 defect, `scripts/context/footprint.py`; the earlier "54 defects" came from running main's table against this branch's file census and is WRONG); on this branch the single remaining defect is `scripts/context/footprint.py` (an `adapt` row that is not in the pinned reviewed set), inherited from main. Not fixed here (out of scope of this item).
- Where `renameat2` is unavailable (or `HELIX_CARRIER_GENERATE_NO_EXCHANGE=1`) the replace falls back to `os.replace` and the microsecond window between the last check and the rename remains; a NOTE is printed once. The tests cover the fallback only for the refusal before the replace (C54).
- The mutation set has 71 mutants (N18 removed as equivalent); equivalence of N18 is argued from the code (every replace is preceded by its own check), not proven by a tool.
- Independent review is owed.

## Honest gaps

- (Round 1 statement, superseded by round 2 above: 11 remain) 20 of the 47 adapt rows remained `adapt` (pi-constitution.ts, status-summary-archive test, two fastcycle tests, cm_canonical_root_clarity, thin_carrier_delivery mutation test, prove_thin_carrier_matrix, sync_governance_twins, setup.sh, test_session_usage, decisions repo_guard, test_no_dead_methodology_link, six tests/layout scripts, tests/sync). `cm_carrier_script_classes.sh --list-adapt` prints them. Several pass on a thinned tree as they are (the matrix above covers some of them), but the gate still names them for review.
- The real carriers are not flipped (WP9). No router (WP3) and no hooks (WP4, WP10) exist, so `context_mode.sh progressive` and `dual` are refused with exit 3.
- No preview of the thin outputs is committed (determinism is proven by test only).
- Whether Claude Code follows `@` imports inside `.claude/rules` is UNCONFIRMED.
- `status_summary_archive.py` writes a relative pointer in the Status cell that would be off by `../../` when the full text lives in `carriers/full/` (WP9 item).
- Not run: the full suite, the full gate sweep, an independent review.
