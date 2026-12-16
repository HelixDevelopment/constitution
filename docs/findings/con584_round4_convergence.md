# CON-584 round 4 — convergence assessment (§11.4.276(E))

> Superseded 2026-12-16 by [the structural replacement](con584_structural_replacement.md). The ids CON-2020 to CON-2026 named below were minted on the unmerged vehicle without the id allocator and were dropped; they are not rows of the tracker database on `main`, and any later use of one of these numbers on `main` names a different change.

**Revision:** 1
**Last modified:** 2026-12-09T22:00:00Z

## 1. Where the item stands

CON-584 masks the local operator account name in path-shaped strings of the tracked tree and adds the
regression gate `CM-NO-LOCAL-USER-PATHS`. The round-3 independent review returned NO-GO at commit
`2bd68cb3` (two `important` findings, R3-1 and R3-2, nine `minor` ones and one `nit`). This document is
the round-4 fixer's record. It states what was measured. It does not judge the result: the GO or NO-GO
verdict belongs to the next independent review (§11.4.240, §11.4.142).

Round budget (§11.4.276(A), (G)): this is round 4 of `R_max` = 5. The account name is written `<U>` here;
the tests use the synthetic name `fixtureacct`.

## 2. The round-3 findings and what round 4 did

`finding_layer` and severity are the reviewer's (§11.4.235(D)); the fixer does not change them.

| Finding | Layer, severity (reviewer) | Round 4 | Guard |
| --- | --- | --- | --- |
| R3-1 | source-defect, important | Fixed as a class: every write of `mask-files` goes through one `write_atomic` (temp file in the same directory, fsync, original mode, `os.replace`, directory fsync). A hardlinked copy keeps its bytes; the tool prints `NOTE-HARDLINK`. The write-path census (section 3) found `mask-db` in the same class: SQLite writes in place, so `mask-db` now refuses a database with more than one link and a symlinked path. | cases `s_mask_hardlink`, `s_mask_mode`, `s_maskdb_hardlink`; mutants R4a, R4b, R4q |
| R3-2 | test-instrumentation, important | The eight reviewer mutants RV2, RV3, RV4, RV5, RV7, RV8, RV9, RV10 are rebuilt from the review's one-line descriptions and must be killed. Positive controls added for the `pdftotext` and the `pdftotext-joined` layers (the gate refuses to run when either is missing), and the gate's ambient `HELIX_LOCAL_USER` is covered (`ambient_env`; the harness unsets it). RV6 (no `O_NOFOLLOW` on the read in `mask-files`) is recorded as redundant: the symlink check runs first, so only a check-to-use race could tell the two apart. | cases `pdf_joined`, `ctl_pos_no_joined`, `ctl_pos_no_pdftext`, `ambient_env`; mutants RV2–RV5, RV7–RV10, R4o, R4p |
| R3-3 | source-defect, minor | Exclusion rows and the `mask-files` exclusion check now match on one root-relative normalised path (`norm_rel`: real path of the parent plus the leaf). `./x`, `a//x` and an absolute path match the row; a path outside the root is `SKIP-OUTSIDE-ROOT` (`mask-files`) or BLIND (scan). | cases `s_mask_excl`, `s_mask_excl_dot`, `s_mask_excl_abs`; mutants R4c, N30 |
| R3-4 | source-defect, minor | The ctx window is cut only after every match of every form, and every bare-name match, has been blanked over a window widened by the name length plus 64, so the window can no longer start inside the name. HIT labels mask every substring of the name of 5 or more characters. The harness leak check flags any such substring in output. | cases `ctx_two_prefix`, `ctx_edge`, `label_prefix`; mutants RV2, R4d, R4e |
| R3-5 | source-defect, minor | Forms as a class: one path-separator normaliser `SL = /+(?:\./+)*` is used by every slash-joined form, and the `tmp_dir` form accepts one private directory level (`/tmp/<dir>/<U>`). | cases `home_dslash`, `home_dot`, `tmp_private_p5`, `tmp_private_full`; mutants R4f, R4g, R4h |
| R3-6 | source-defect, minor | Fixed in part: a listed path that is missing or not a regular file is BLIND, never skipped; gitlinks (mode 160000) are dropped from the list. Still open: the gate scans the worktree, not the index or HEAD (section 5). | cases `s_scan_missing`, `gitlink`; mutants R4i, R4j |
| R3-7 | source-defect, minor | Fixed: the list comes from `git ls-files -z` and the scanner reads it with `--files-from0`, so names git would quote are scanned. | case `nonascii_name`; mutant R4k |
| R3-8 | source-defect, minor | Fixed: `mask-files` skips known binary magics and any file with a NUL byte (`SKIP-BINARY`). | case `s_mask_binary`; mutant R4n |
| R3-9 | source-defect, minor | Not fixed. Filed as owed (section 5). | — |
| R3-10 | source-defect, process-doc, minor | Fixed: `mask-db` sets `pragma secure_delete=ON`, reads it back, and is BLIND unless it reads 1. RED first: the case forces the per-connection value to 0 (this host's library default is 1) and checks the raw file bytes. The round-3 doc's claim was wrong; see section 4. | case `s_maskdb_residue`; mutant R4m |
| R3-11 | source-defect, minor | Fixed: an exclusion row is stale when it matches no file or when the files it matches hold no hit. Not done: a hash-record mismatch is not checked (section 5). | case `excluded_clean_row`; mutant R4l |
| R3-12 | process-doc, nit | Count corrected (section 4). The three `c43` rows now cite `round14/SHA256SUMS`, which holds the full hash. The `duplicate-of` link of CON-2019 to CON-680 is not written in this round (section 5). | — |

## 3. Write paths of the tool (R3-1 class inventory)

Instrument: an AST walk of `scripts/security/local_user_path_scan.py` that lists every call that can
write (open for write, `write`, `replace`, `rename`, `chmod`, `unlink`, `makedirs`, `symlink`, zip and
SQLite writes, temp files). Control needles: one known write call and one known read call, positive 2,
negative 0, PASS. Evidence: `write_sites.out` (section 6).

| Writer | Target | Behaviour now |
| --- | --- | --- |
| `write_atomic` (used by `mask-files`) | tracked files | new inode via `os.replace`; hardlinks and the original mode kept apart |
| `cmd_mask_db` | tracked SQLite file | writes in place (SQLite); refuses `nlink > 1` and a symlink; `secure_delete` forced on |
| `scan` PDF and SQLite readers | temp files and directories it creates | removed after use; tracked files opened read-only |
| `--json` | the path the caller names | caller's file |
| `fixtures` | the directory the caller names | `os.makedirs` refuses an existing directory |

Limits of `write_atomic`, stated: the new file belongs to the running user (the tool already skips a
file it does not own, `SKIP-NOT-OWNER`), and extended attributes and ACLs of the old file are not copied.
A file in a directory the user cannot write fails with an error, never a partial write.

Why atomic replace and not a refusal for `mask-files`: a refusal of `nlink > 1` would make masking a
tree that has a hardlinked backup impossible. For `mask-db` the refusal is the only safe choice,
because SQLite cannot be told to write a new inode.

## 4. Evidence

RED first, through the real invocation (§11.4.224, §11.4.289), with the round-4 case table run against
the round-3 tools: `base_mismatches=13` (the 13 round-4 cases that guard R3-1, R3-3..R3-8, R3-10 and R3-11 all FAIL on the round-3 tools; log `red_cases_round3_tools.log`). GREEN: 105 of 105 cases as expected, `base_mismatches=0`, in two separate runs (`green_cases2.log`, `green_cases3.log`).

Mutants: `mutants=76 not_killed=0` (`mut_full3.log`, 4138 s). The run before it (`mut_full2.log`) had `not_killed=3`, and all three were harness defects, fixed before the passing run:

- `M1_drop_prefix_form` and `N25_mnt_direct_only` were `APPLY-FAILED`: their source strings predated the R3-5 separator normaliser (`home/`, `mnt/` became `home{SL}`, `mnt{SL}`). The mutant strings were updated; each is now killed by its hint case.
- `R4j_gate_gitlink_kept` SURVIVED because the `gitlink` case was vacuous: the gitlink was added to the index before the common `git add -A`, which staged its removal (`sub` is not in the worktree), so the gate never saw it. The case now stages first, adds the gitlink afterwards and asserts it is in the index (setup fails otherwise). With the fix the mutant is killed (`got 2, expected 0`).

Selftest of the scanner: `NEEDLES PASS`, 23 forms.

The gate on the working state: `files_scanned=14679 hits=0 files_with_hits=0 excluded_files_with_hits=228 excluded_hits=3078 stale_exclusions=0`, `VERDICT: PASS` (`gate_real.log`, 1967 s under heavy disk pressure from the concurrent mutation run). The excluded-file count rose from 225 to 228 by the three new `tmp_dir` exclusion rows.

Corrections to the round-3 record:

- The round-3 doc said a freed-page residue after `mask-db` could not be made RED on this host. That
  was wrong. This host's SQLite 3.46.1 has `SECURE_DELETE` compiled in and its default is 1, but the
  pragma is per connection, and a connection set to 0 leaves the old text in the file's bytes. The
  case `s_maskdb_residue` was RED on the round-3 tool (`rows 0, raw 1`).
- The round-3 doc said 14677 files scanned. The reviewer measured 14679.
- Evidence masked in round 2 with no hash record: `U4_GREEN.out`. Its original bytes are not
  recoverable from this vehicle; this is stated, not fixed.

## 5. What stays open

| Item | What |
| --- | --- |
| R3-6 (rest) | the gate scans the worktree; a leak masked in the worktree only, with HEAD still holding it, reads PASS. Owed: scan the index or HEAD blobs. |
| R3-9 | the PDF Flate regex needs an end-of-line before `endstream`; 16 streams in 7 tracked PDFs are skipped silently. Owed. |
| R3-11 (rest) | an exclusion row whose hash record no longer matches its file is not flagged. Owed. |
| R3-12 (rest) | CON-2019 is still a separate Queued item; the `duplicate-of` link to CON-680 is owed. Not written in this vehicle, because the database is a binary file shared with other open vehicles and a second write here adds a merge conflict class. |
| reviewer mutants | the mutant strings were rebuilt from the review text; that they match the reviewer's byte for byte is UNCONFIRMED. |
| `gitlink` case | was vacuous before round 4's last fix (section 4); every other fixture was not re-audited for the same pattern (an index-only entry removed by the common `git add -A`). A search for `update-index` in the harness finds only this case. |
| `wiring_sweep_result.tsv` | stale; it predates this change and is not touched here. |

## 6. Evidence files

Under `/mnt/DATA7TB/claude-tmp/r4mask/` (scratch, not tracked): `red_cases_round3_tools.log`,
`green_cases2.log`, `green_cases3.log`, `mut_full2.log`, `mut_full3.log`, `gate_real.log`,
`write_sites.py`, `write_sites.out`. `green_cases1.log` and `mut_full1.log` are from before the host
reset that stopped the first round-4 fixer; `mut_full1.log` is incomplete and is not evidence.

| File | sha256 |
| --- | --- |
| `red_cases_round3_tools.log` | `ef9c496499a44650a9b0363f7ab2a99db64c1875aed27e5324a8205f65150150` |
| `green_cases2.log` | `8f39d13f8364904d62afe71acb7ec3d7e60230f9b473e1d6d04e1f9db2a2429e` |
| `green_cases3.log` | `e4f6102d0fc46e1cbc804f629730f3855bc8ab94badbb37966703a43eb28f0b3` |
| `mut_full2.log` | `9b1550ef14d5dd6b3a660363152c301533e07856e0da168b19198ed54d6b2eb5` |
| `mut_full3.log` | `628d979efbed677f9dd3cec9113229619d18452df71c8c1edcca4b60f4a9ca1b` |
| `gate_real.log` | `7aa66f3876b7961ff0e8b4cc1f25e6bb31a668d1d02aff492e5dd8553ce67c25` |
| `write_sites.py` | `df2c7394af0276c90776e7cd81fe3d16e3099cb9608019be012b5ba1721e7a5f` |
| `write_sites.out` | `e96152a0d0b1aca2975f1933d250505052849109c84d63022cae16377666cd97` |

These files are scratch and can be lost; the hashes let a reviewer check copies. `green_cases3.log`
and `mut_full3.log` were produced after the `gitlink` fixture fix; `green_cases2.log` before it.
