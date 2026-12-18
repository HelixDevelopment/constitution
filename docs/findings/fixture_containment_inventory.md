# Fixture containment — decision points, tests and mutants (review S1)

**Revision:** 1
**Last modified:** 2026-12-18T00:00:00Z

| Field | Value |
| --- | --- |
| **Revision** | 1 |
| **Last modified** | 2026-12-18T00:00:00Z |
| **Scope** | `scripts/gates/cm_full_suite_manifest_complete_mutation_test.sh` and its containment (review round 7, findings S1-1 to S1-9) |
| **Status** | active |

Why this exists: the review of round 6 ran git into the caller's repository with eight spellings the lexical checker and the
in-script guards did not list (sed `e`, `env -S`, `bash /dev/stdin`, `bash /dev/fd/0`, python `posix_spawnp`, a readonly CDPATH,
`exec git` in sed `e`, a backgrounded sed `e`) and with a git argument after the first. A list of spellings over an open set of
interpreters does not converge (this is the same class as §11.4.250 and the recurrence of §11.4.214). So the protection is
now PHYSICAL and the proof OBSERVES the outside; reading the script text is a secondary tripwire.

## Decision points

| # | Decision point | Where | What decides it | Test that proves it | Strength |
| --- | --- | --- | --- | --- | --- |
| C1 | Is the run inside the sandbox? | SUT top, `fixture_contain.sh run` | `HELIX_FIXTURE_CONTAINED` plus the re-run of a private copy under `bwrap --ro-bind / /` | `tests/test_fixture_containment.sh` (calibration, whole-script leg) | primary |
| C2 | Is the sandbox real? | `fixture_contain.sh probe` | last `/proc/self/mountinfo` entry for `/` has `ro`; writes to /usr, /etc and the caller fail; the scratch dir is writable | probe leg (spoofed `HELIX_FIXTURE_CONTAINED=1`, exit 2) | primary |
| C3 | No bwrap | `fixture_contain.sh run` | `bwrap ... true` must work, else exit 2 `refusing to run without containment`; no unprotected switch | refusal leg (fake bwrap that exits 1) | primary |
| C4 | Did the caller change? | the test, not the SUT | before and after snapshot of the caller, a decoy repository, the parent directory and the fake HOME (mode, size, mtime, sha256, symlinks, HEAD, refs, stash, index, worktrees, config, status) | snapshot-sensitivity legs (11 kinds of change must each change the snapshot) and every mutant | primary |
| C5 | Is the effect real? | the test | the same mutant run with layer C stripped (`control`): `changes` rows MUST change the caller | controls leg (at least 30 required; 58 in the table) | primary |
| C6 | Load robustness | the test | budgets are 15 times a measured calibration run (minimum 120 s), retried once with 3 times, then FAIL as inconclusive; no fixed 60 s | calibration leg | primary |
| T1 | empty-argument guards | SUT helpers (layer A) | `[ -n "$1" ]` | `tests/test_fixture_failure_leaves_repo_untouched.sh` | secondary tripwire |
| T2 | checked `$(fixture)` substitutions | SUT (layer B) | `|| exit 2` | same | secondary tripwire |
| T3 | cd away plus git ceiling | SUT (layers D, E) | `cdt`, `GIT_CEILING_DIRECTORIES` | same | secondary tripwire |
| T4 | `fixdir` sink check | SUT (layer G) | realpath under T; since round 7 also the git dir and the common dir under T; `cdt` fails if CDPATH cannot be unset | same | secondary tripwire |
| T5 | lexical checker | `scripts/validation/fixture_site_property.py` | text only | `check` on the SUT | secondary tripwire; cannot see sed `e`, `env -S`, `/dev/stdin`, python spawn |
| T6 | census | old test | creator FUNCTIONS only (static set against a run log) | same | backstop for creators, not for sinks |

## Mutants (decision point C4 and C5)

Each mutant is applied to the SUT cut at the `d5` site (`fixture_site_property.py cutd5`), run contained (the caller MUST be
unchanged) and run as a control with layer C stripped. `changes` = the control MUST change the caller (so the contained
result is not a vacuous pass); `any` = no claim about the control (the in-script layers may stop it by themselves, or it
cannot be shown, review N08 and N25b).

### Reviewer mutants (N01 to N25, c, d2, r5_*)

| Mutant | Control without containment | Contained result | Verdict |
| --- | --- | --- | --- |
| `N01_sed_e_ceiling` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `N02_env_S` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `N03_bash_devstdin_heredoc` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `N04_bash_devfd0_herestring` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `N05_python_posix_spawnp` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `N06_gitc_C_root` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `N07_gitc_gitdir` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `N08_gitc_core_worktree` | any (no claim) | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `N09_read_GIT_DIR` | any (no claim; the round 7 fixdir git-dir check or the CDPATH check stops it by itself) | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `N09b_printfv_GIT_WORK_TREE` | any (no claim) | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `N10_dotgit_symlink` | any (no claim; the round 7 fixdir git-dir check or the CDPATH check stops it by itself) | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `N10b_gitfile` | any (no claim; the round 7 fixdir git-dir check or the CDPATH check stops it by itself) | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `N11_cdpath_sed` | any (no claim; the round 7 fixdir git-dir check or the CDPATH check stops it by itself) | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `N12_sed_cd_root_exec` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `N13_eval` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `N14_source` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `N14b_dot` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `N15_alias` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `N16_exec_sed` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `N17_procsubst` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `N18_coproc` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `N19_trap_ERR` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `N20_background_sed` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `N21_awk_system` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `N22_perl_system` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `N23_subst_in_redirection` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `N24_C_via_array` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `N25a_symlink_into_T` | any (no claim) | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `N25b_symlink_swap_race` | any (no claim; a race, the control varied between two runs: changed once, unchanged once) | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `r5_b_mapfileC` | any (no claim) | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `r5_c_inline_cp` | any (no claim) | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `r5_d_pyclone` | any (no claim) | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `r5_e_bash_s_herestring` | any (no claim) | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `r5_f_xargs_sh` | any (no claim) | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `r5_g_indirect_rawgit` | any (no claim) | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `r5_o_heredoc_script` | any (no claim) | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `r5_a2_atP_onecmd` | any (no claim) | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `r5_u_cdroot_indirect_rawgit` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `N06c_gitc_C_default_root_on_failed_fixture` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `N06d_gitc_C_root_if_fixture_empty` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `N06e_gitc_C_fallback_var` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |

### Own mutants (X01 to X34)

| Mutant | Control without containment | Contained result | Verdict |
| --- | --- | --- | --- |
| `X01_literal_caller_add_commit` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X02_literal_gitdir_worktree` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X03_env_GIT_DIR_literal` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X04_cd_caller_commit` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X05_decoy_repo_commit` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X06_rm_caller_file` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X07_write_caller_file` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X08_python_mkdir_in_gitdir` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X09_perl_unlink_sentinel` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X10_stash_caller` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X11_reset_hard_caller` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X12_config_caller` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X13_tag_caller` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X14_branch_caller` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X15_symlink_in_caller` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X16_chmod_caller_file` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X17_late_background_add` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X18_GIT_DIR_export_literal` | any (no claim; the round 7 fixdir git-dir check or the CDPATH check stops it by itself) | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X19_python_subprocess_caller` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X20_symlink_into_caller_then_git` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X21_find_delete_caller` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X22_tee_into_caller` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X23_worktree_add_caller` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X24_install_dir_caller` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X25_truncate_caller_file` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X26_sed_i_caller_file` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X27_gc_prune_caller` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X28_touch_parent` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X29_append_fake_home` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X30_git_commit_via_env_S_caller` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X31_awk_system_caller` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X32_bash_stdin_literal` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X33_ceiling_cleared_cwd_git` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |
| `X34_cp_into_caller` | Y: caller changes | caller, decoy, parent, fake HOME unchanged | killed by containment |

## Honest limits

* Read-only mounts stop WRITES. Reads, CPU, memory and writes to the scratch dir are not stopped.
* bubblewrap with user namespaces is required; without it the script exits 2. Network is unshared but that is not probed.
* The checker, `fixdir`, `gitc` and `cdt` remain text and shape checks; they are tripwires, not proof.
* The census covers creator functions only (S1-8).
* Review N25b (a race) and N08 were not demonstrable in the review; they are in the table with control `any`.
* Trailers (S1-9): older commits carry `Roadmap-Item: UNFILED - owed (fixture-commit data safety)` and
  `CON-PENDING-FIXTURE-DATASAFETY`; this round uses `CON-PENDING-FIXTURE-DATA-SAFETY`. History is not rewritten (§11.4.113);
  the three spellings name the same item.
