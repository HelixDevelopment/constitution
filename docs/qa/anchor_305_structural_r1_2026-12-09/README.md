# §11.4.305 structural replacement, round 1 — round-5 findings R5-1 to R5-5: the release seam runs on an export of the commit that is tagged

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T23:59:00Z |
| Status | active |

Vehicle `anchor-structural-v2` (`/mnt/DATA7TB/claude-tmp/wt-anchor3`), base `7714275e`. Producer: the
structural-replacement round-1 fixer subagent (Claude Opus 5.5). This folder is producer evidence; it is not a review
and carries no verdict. Round 1 of a fresh review budget of 5 rounds (§11.4.276).

## Findings and what was done

| Finding | Change | Proof |
| --- | --- | --- |
| R5-2 | New helper `scripts/release/lib/seam_on_commit.sh` with `scripts/release/lib/commit_export.py`: the commit's own objects (replace refs off, every object hash-checked, the working tree and the index never read) are written to a temporary directory with an index built from the same walk, and that commit's seam runs there under `env -i` (`PATH`, `TMPDIR`, `HOME` kept). `release_tag.sh` and `tag_and_release.sh` run it on the commit they then tag; `release_all.sh` runs it at step 5/8 on the release commit, then pushes and tags the recorded id. | `tests/release/test_seam_on_commit.sh` (H1-H18, MH1-MH12), `test_release_tag_digest_seam.sh` (T1-T13b, M1-M7), `test_tag_and_release.sh` (C60-C70), `test_release_all.sh` (BIND1-BIND8, MB1-MB6), [live_repro_release_tag.txt](live_repro_release_tag.txt) |
| R5-2 text | Canonical sentences SP09 and SP10, `docs/scripts/release_tag.md` and the `release_tag.sh` comment state what the scripts do and what the export does not cover. The canonical-block digest row is re-recorded by the producer (`CPE_REQUIRE_INDEPENDENT_DIGESTS=1` refuses it until an independent review binds it). | transitions check, `covenant_reviewed_digests_mutation_test.sh`, the §11.4.305 propagation gate and its mutation test (runs below) |
| R5-3 | A mutation of `upstream_fork_transitions_mutation_test.sh` that cannot be applied is BLIND (exit 2), never a kill. The reviewer's text demonstrations become cases TXD and TX2; the reviewer's checker mutants RX1 and RX2 are each run and killed on behaviour; RY5 is case T10 of `test_release_tag_digest_seam.sh`. | [red/transitions_RX1_mutant.txt](red/transitions_RX1_mutant.txt), [red/transitions_RX2_mutant.txt](red/transitions_RX2_mutant.txt), [red/release_tag_digest_seam_on_7714275e_scripts.txt](red/release_tag_digest_seam_on_7714275e_scripts.txt) |
| R5-1 | `constitution_index.yaml`, `groups/git-and-data-safety.md`, `progressive/catalog.json`, `progressive/rules_manifest.json` and `progressive/rules/11.4.305.md` regenerated from the new text. | freshness gates (run in the producer session, with control needles) |
| R5-4 | The stale script guides are updated (`release_all.md`, `release_tag.md`, `tag_and_release.md`, `upstream_fork_transitions_check.md`, `upstream_fork_transitions_mutation_test.md`); two guides are added (`seam_on_commit.md`, `commit_export.md`); `CHANGELOG.html` and `CHANGELOG.pdf` regenerated with pandoc and weasyprint. | the guides' own "Last verified" sections |
| R5-5 | A paragraph whose first word is one letter is keyed `word-<letter>` (case O39). | [red/transitions_O39_on_7714275e_checker.txt](red/transitions_O39_on_7714275e_checker.txt), [red/transitions_R5-5_fix_reverted.txt](red/transitions_R5-5_fix_reverted.txt) |
| found in this round | `commit_export.py` ignored the return code of `git config -f .gitmodules`: a `.gitmodules` git cannot parse hid every submodule name, so a submodule whose only store is `.git/modules/<name>` was exported as an empty directory with exit 0. It now stops with exit 2. | [red/seam_on_commit_H18_before_gitmodules_fix.txt](red/seam_on_commit_H18_before_gitmodules_fix.txt) (H18 `0C0`, MH12 cannot plant), runs below (H18 `0C2E`, MH12 killed by H18) |
| found in this round | The lint ratchet failed at the base commit on E741 (six one-letter loop variables) and PIE810 in `upstream_fork_transitions_check.py`; renamed, so `cm_python_lint_ratchet.sh` passes. | ruff per-rule census, base 450 findings and vehicle 443, only E741 (6 to 0) and PIE810 (1 to 0) changed |
| found in this round | `tests/release/test_seam_on_commit.sh` was a new UNSCRUBBED member of the git-env census; it now carries the canonical scrub line. `seam_on_commit.sh` and `commit_export.py` are HERMETIC. | census on a snapshot with an index (runs below) |
| found in this round | Final run 1 showed that the channel census was not updated for the two new invocation sites of `tag_and_release.sh` (`--probe` and the seam, both `rc_net bash` of the helper): `channels.tsv` had a stale row for the replaced line and no row for the two new ones, and `test_channel_census.sh` still expected 150 sites. The stale row is replaced by two classified rows and the expected count is 151 (the byte pin `netgate_pin.tsv` already matched). | [red/channel_census_before_table_update.txt](red/channel_census_before_table_update.txt) (pass 96, fail 4), runs below |
| R3-4 | Not decided here (item id collisions stay an operator question). | — |

## The class "the seam checks something other than what is tagged"

| Member | Case |
| --- | --- |
| assume-unchanged | H1, T9a, C66, BIND1, BIND3, live repro |
| skip-worktree | H2, T9b, C67, BIND2, live repro |
| replace refs | H3, T9c, C68, live repro |
| smudge/clean filters | H4 |
| export-ignore in `.git/info/attributes` | H5 |
| a submodule at another commit with `ignore=all` | H6 |
| a submodule with no local store, or a store without the commit | H7, H8 |
| a submodule whose only store is `.git/modules/<name>`, `.gitmodules` readable or not | H18 |
| an object replaced by other content | H9 |
| the engine's caller variables (`COVENANT_PROPAGATION_EXCLUSIONS`, `COVENANT_PROPAGATION_CARRIERS`, `CONSUMER_ROOT`) and `GIT_DIR` | H11, T13, T13b |
| applicability read from the working tree | H10, T12, C69 |
| the seam missing from the commit, or not a regular file | H10, T2, C62, BIND4, MH11 |
| HEAD moving while or after the seam runs | T9, C70, BIND6, BIND7 |
| the working tree written while the seam runs (RY5) | T10 |
| `release_all.sh` step 4/8 reads the working tree | stated as an early warning only (SP09); the binding run is step 5/8 |

## RED evidence

| File | What it shows |
| --- | --- |
| [red/release_tag_digest_seam_on_7714275e_scripts.txt](red/release_tag_digest_seam_on_7714275e_scripts.txt) | the new `test_release_tag_digest_seam.sh` against the base scripts: 10 pass, 13 fail (T9, T9a-c, T10, T12, T13, T13b and five mutants that cannot plant on the old script) |
| [red/tag_and_release_on_7714275e_script.txt](red/tag_and_release_on_7714275e_script.txt) | the new `test_tag_and_release.sh` (before C70 existed) against the base script: pass 552, fail 8 |
| [red/release_all_on_7714275e_script.txt](red/release_all_on_7714275e_script.txt) | the new `test_release_all.sh` against the base script: PASS 138, FAIL 9 (BIND1 to BIND8 and the pre-existing prompt failure) |
| [red/release_all_7714275e_test_and_script.txt](red/release_all_7714275e_test_and_script.txt) | the base test against the base script: PASS 138, FAIL 1 (the pre-existing prompt failure, see below) |
| [red/transitions_O39_on_7714275e_checker.txt](red/transitions_O39_on_7714275e_checker.txt) | the new transitions test against the base checker: O39 fails |
| [red/transitions_R5-5_fix_reverted.txt](red/transitions_R5-5_fix_reverted.txt) | the vehicle checker with the R5-5 fix reverted: O39 fails |
| [red/transitions_RX1_mutant.txt](red/transitions_RX1_mutant.txt) | the reviewer's checker mutant RX1: TXD fails, so RX1 is killed |
| [red/transitions_RX2_mutant.txt](red/transitions_RX2_mutant.txt) | the reviewer's checker mutant RX2: TX2 fails, so RX2 is killed; O32 and O38 report BLIND because RX2 rewrites the line they plant on (BLIND is never counted as a kill) |
| [red/transitions_T1_on_45550003_text.txt](red/transitions_T1_on_45550003_text.txt) | case T1 by hand (the archive runs below skip it, as they have no git history): the vehicle checker and table on the canonical text of `45550003` exit 1 with 144 failures, NO-SILENT and CARRIED-OUT among them |
| [red/channel_census_before_table_update.txt](red/channel_census_before_table_update.txt) | final run 1 of `test_channel_census.sh` before the census table was updated: pass 96, fail 4 (no row for the two new helper lines of `tag_and_release.sh`, a stale row for the replaced line, 151 sites where 150 were expected) |
| [red/seam_on_commit_H18_before_gitmodules_fix.txt](red/seam_on_commit_H18_before_gitmodules_fix.txt) | H18 against the helper before the `.gitmodules` fix: `0C0` (variant b exits 0 with an empty export), MH12 cannot plant |
| [live_repro_release_tag.txt](live_repro_release_tag.txt) | the real seam engine in throwaway clones of `7714275e`: the base `release_tag.sh` tags the unreviewed commit behind assume-unchanged, skip-worktree and a replace ref; the new script refuses all three plus staged and unstaged changes and tags HEAD in the clean case. One line of the original output (a count of a temporary directory shared with other runs) was removed, because it measured nothing about the helper; H15 is the measurement of the helper's cleanup. |

## GREEN runs

Each suite ran from a `git archive` copy of the vehicle (tracked and untracked files, no `.git`) inside
`bwrap --unshare-net`; a network needle inside the sandbox read `NET-DOWN` in both runs. Run 1 used tree
`7480e981d5c2ab5f3ace4c780cf541295b2ccb52`; run 2 used tree `df3a873439c2eb4d56ce9bf702a8be217bc0ffea` (run 1 plus
the channel-census table update; later edits are documentation only).

| Suite | Run 1 | Run 2 |
| --- | --- | --- |
| `tests/release/test_seam_on_commit.sh` | 30 pass, 0 fail | 30 pass, 0 fail |
| `tests/release/test_release_tag_digest_seam.sh` | 24 pass, 0 fail | 24 pass, 0 fail |
| `tests/release/test_tag_and_release.sh` | pass 566, fail 0 | pass 566, fail 0 |
| `tests/release/test_release_all.sh` | PASS 152, FAIL 1 (pre-existing "no prompt") | PASS 152, FAIL 1 (same) |
| `scripts/gates/upstream_fork_transitions_mutation_test.sh` | 65 passed, 0 failed, 1 skipped, 0 blind | same |
| `scripts/gates/upstream_fork_transitions_check.py` | exit 0, 215 rows | exit 0, 215 rows |
| `scripts/gates/covenant_reviewed_digests_mutation_test.sh` | 72 pass, 0 fail | 72 pass, 0 fail |
| `scripts/gates/cm_covenant_114_305_propagation.sh` | PASS | PASS |
| `scripts/gates/cm_covenant_114_305_propagation_mutation_test.sh` | META PASS | META PASS |
| `tests/release/test_channel_census.sh` | pass 96, fail 4 (the census finding above) | pass 100, fail 0 |

The skipped case of the transitions test is T1, which needs commit `45550003` and cannot run in an archive copy; its
check was run by hand (RED table). After sorting the verdict lines and masking commit ids, temporary paths and
measured durations, every suite printed the same verdict lines in both runs; `test_tag_and_release.sh` differs only in
three measured durations (C41, C49).

C70 mutants (`TAR_SCRIPT` pointing at a copy of the script beside copies of its `lib/` and `redact_cut.sh`), in
[c70_mutants/](c70_mutants/):

| Copy | Result | Failures beyond the control |
| --- | --- | --- |
| control, unmutated | pass 510, fail 56; all of C70 passes | — |
| MT1-TAG-ON-HEAD (`git tag ... HEAD` instead of `"$SHA"`, [diff](c70_mutants/MT1-TAG-ON-HEAD.diff)) | pass 507, fail 59 | C70 exit status, C70 r1 tag, C70 r2 tag |
| MT2-PUSH-HEAD (`HEAD:refs/heads/main` instead of `"$SHA:refs/heads/main"`, [diff](c70_mutants/MT2-PUSH-HEAD.diff)) | pass 507, fail 59 | C70 exit status, C70 r1 main, C70 r2 main |

The control's 56 failures exit 2 in the relocated copy (for example the publisher cases C17 to C22); which file each
case misses was not established. Neither mutant removes a control failure. Temporary paths in the copied outputs are
replaced by `$TMPDIR` and `<scratch>`.

Gates run on the vehicle tree in the producer session: the freshness gates of the derived files, the commit-docs gate
and `cm_python_lint_ratchet.sh` pass; the git-env census reports `seam_on_commit.sh`, `commit_export.py` and
`test_seam_on_commit.sh` HERMETIC. Two ratchets fail as they do at the base commit (see the next section).

## Not fixed here, and UNCONFIRMED

- `tag_and_release.sh` reads `CHANGELOG.md` with `git show <sha>:`, which follows replace refs; `compute_badges.sh
  --check` reads the working tree. Both are outside the reviewed-digest claim and are owed work.
- The release scripts and the helper themselves run from the working tree, and `PATH` is trusted; the seam and the
  engine come from the commit but are not locked to a reviewed version by anything except the digest rows.
- A submodule whose objects are not stored locally is exported as an empty directory (exit 0, with a NOTE line).
- `test_release_all.sh` has one pre-existing failure at the base commit ("no prompt"): line 836 runs
  `script -qec "bash scripts/release.sh --release"` from the current directory instead of the fixture and writes
  `/tmp/rel_no.txt`. Its temporary directories `rel-platforms` and `rel-mut-filter` (lines 201 and 240) are not
  removed. Not fixed here (not part of this item).
- The canonical-block digest row is producer-recorded; the strict release seam refuses it until an independent review
  binds it.
- `cm_script_docs_ratchet.sh` fails at the base commit and on the vehicle with the same 158 undocumented scripts; none
  of the files this round touches is among them.
- `cm_gate_ledger_ratchet.sh` fails on the vehicle (`CM-AF-RELIABILITY-CHECK` and `CM-UNIVERSAL-MARKDOWN-EXPORT`
  unimplemented, 11 names reported vanished). Its inputs are unchanged against the base commit (the same counts of
  both names in `Constitution.md` and the same deferral rows), so the failure is taken as pre-existing; a run of the
  gate on the base commit itself was not made (UNCONFIRMED).
- The git-env census reports the touched files `release_all.sh`, `test_release_all.sh`,
  `test_release_tag_digest_seam.sh`, `upstream_fork_transitions_mutation_test.sh` and `channel_census.py` UNSCRUBBED,
  as at the base commit; they were not scrubbed in this round.
- R3-4 (item id collisions) is left to the operator.
