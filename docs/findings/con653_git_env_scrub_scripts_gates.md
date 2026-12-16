# CON-653 — git-env class scrub (attempt 3: `scripts/gates/`; attempt 4: whole remaining class)

**Revision:** 4
**Last modified:** 2026-12-16T00:00:00Z

## Attempt 4 (2026-12-09, base `7d2677ed`)

Census `python3 scripts/validation/git_env_class_census.py` reproduced at the base: **258 unscrubbed** (members=1210, hermetic=753, exempt=199). After this change, at `e484b76e`: **1 unscrubbed** (members=1214, hermetic=992, exempt=221); the figures for later commits are in Round 4. Per-member classification and the after-status of each of the 258: [`docs/qa/con653_scope_2026_12_09/classification.tsv`](../qa/con653_scope_2026_12_09/classification.tsv).

Structural fix, not new machinery: the shared single source already exists (`CL_GIT_SCRUB_VARS` / `cl_scrub_git_env` / `cl__git` in `scripts/lib/constitution_layout.sh`, and the canonical one-line scrub whose list the census checks word for word against it). A second helper would duplicate it, so none was added. What was missing was a tool to apply the canonical form mechanically: `scripts/validation/git_env_scrub_migrate.py` (list read from `CL_GIT_SCRUB_VARS`, never typed), with `tests/test_git_env_scrub_migrate.sh` (census as the oracle, sentinel-repository behaviour check with a control needle, idempotence, four paired mutations).

Real defects found beyond "no scrub":

- `scripts/pr/lib/common.sh` `pr_git` cleared 8 of the 14 names (`env -u`); `GIT_SHALLOW_FILE`, `GIT_GRAFT_FILE`, `GIT_REPLACE_REF_BASE`, `GIT_NO_REPLACE_OBJECTS`, `GIT_QUARANTINE_PATH`, `GIT_INTERNAL_SUPER_PREFIX` reached git. Now a canonical subshell wrapper.
- `scripts/jev/lib_decide.sh` `jev_constitution_sha` and `scripts/custody/guards/lib/guard_paths.sh` (`guard_repo_root`, `guard_git_tag`) ran read-only git in the caller's shell: under an ambient `GIT_DIR` they reported the other repository's sha and tag (measured with a sentinel repository). Now `jd__git` / `gp__git` subshell wrappers; the libraries stay row-exempt (`sourced-library`) so the callers' own variables are not cleared.
- Several members carried a partial scrub (8 names) or a canonical-shaped line with a different list; the canonical line was added and any extra names the file cleared (for example `GIT_CONFIG_*`, identity variables) are kept in a `_gx_v` loop.

Instrument false positives handled without weakening the census: `scripts/lib/storage_budget.sh` (the write detector matched the message text `git worktree`; it never runs git — message reworded to "linked worktree", row `no-git-execution`); `tests/update/test_unit.sh` (literal ESC/BEL bytes the census fails closed on, replaced by `$'\e'`/`$'\a'`, the same bytes); two files whose canonical line sat behind a preamble line with `§` (canonical line now first).

Not fixed (tracked): `plugins/pi-constitution/pi-constitution.ts` runs read-only `git rev-parse` and the census has no TypeScript scrub form; no exemption reason fits honestly, so it stays UNSCRUBBED. The census also still exits 1 for 112 tracked files whose extension is in no closed list (`.policy`, `.http`, `.meta`, ...); that is a separate, pre-existing closed-world failure, not this class.

### Round 2 (independent review r1, NO-GO, F1/F2/F3)

- F1: `scripts/hooks/issue_sync_pre_commit.sh` and `issue_sync_post_merge.sh` reverted to their base text and now carry `subject-follows-caller` exemption rows; test `tests/test_issue_sync_hook_git_env.sh` (RED before the revert: 2 of 4 checks failed; GREEN after).
- F2: `tests/test_git_env_wrappers.sh` guards `jd__git` / `gp__git` with paired bare-git mutations (the reviewer's RV13 and RV14 are the two mutants it kills). **Corrected in round 3 (R2-A):** the round-2 sentence "a bare-git mutant of `guard_repo_root` is equivalent" was WRONG. It came from a probe that passed the repository ROOT as the start directory, where git finds the repository from the directory itself and ambient variables cannot matter; the 34 real callers pass `$HERE`, a SUBDIRECTORY, and from there a bare-git `guard_repo_root` returns the sentinel's (or a subdirectory's) answer. The test now probes from a subdirectory and kills that mutant (see Round 3).
- F3: `migrate_py` re-parses its result and refuses if the block would land inside the docstring or before a `__future__` import; the migrator test gained fixtures and mutants for RV1, RV2, RV6, RV7, RV8.
- F4/F5 documented in the census docstring (importer environ clearing, sourced test libraries).
- F6: `plugins/pi-constitution/pi-constitution.ts` (the one UNSCRUBBED member) is owned by CON-676 (the remainder item); CON-676's title still says 324 remaining and needs a tracker-database update (owed, not hand-edited here). The 112 unclassified-extension files: UNFILED - owed (no item exists; none invented).
- F8: `.specify/integrations/speckit.manifest.json` still records the pre-change hash of `.specify/scripts/bash/create-new-feature.sh`. No refresh tool exists in this tree (the manifest is written by the spec-kit installer); refreshing it by hand would hide the local edit from an upgrade, so it is left and recorded as OWED (UNFILED).

### Round 3 (independent review r2, NO-GO: R2-A IMPORTANT; R2-B..R2-G minor)

- **R2-A (blocker)**: `tests/test_git_env_wrappers.sh` now probes `guard_repo_root` from a SUBDIRECTORY (`scripts/custody/guards`, the shape of the real callers) under an ambient `GIT_DIR` and under an ambient `GIT_WORK_TREE`, probes `jev_constitution_sha` under a missing `GIT_COMMON_DIR` (git fails with "not a git repository" under it, so a wrapper list that misses `GIT_COMMON_DIR` is visible), and checks that a direct wrapper call leaves the caller's shell and exported `GIT_DIR` alone. Seven paired mutants, each required to turn a named check BAD: bare git in `jev_constitution_sha`, `guard_git_tag` and `guard_repo_root` (reviewer W4); a `jd__git` list cut to `GIT_DIR` only (W5); a `gp__git` list that lost `GIT_DIR` (W6); a brace group instead of a subshell in either wrapper (W3, W7). The two false "equivalent mutant" sentences (test comment and the round-2 line above) are corrected. Test: 14 checks, was 6 (4 + 2 mutants).
- **R2-B**: hook test case 1 now uses a BARE git dir and a work tree with NO `.git` entry (the realistic `--git-dir/--work-tree` shape). It discriminates the defective round-1 hooks: with them the suite fails 3 of 4 checks (was 2 of 4); with the tip hooks 4 of 4 pass. Case 3 now reaches the hook's "targets undeclared" branch (valid `apply` config, `ISSUE_SYNC_HOME` at the real engine) and asserts that exact log line instead of any `skipped`.
- **R2-C**: the migrator suite gained a JavaScript fixture with a shebang (`x/j2.mjs`) and the reviewer mutants M7 (block above the shebang), M3 (Python idempotence disabled), M4 (`seen_other = True`) and M8 (superset extras dropped) as paired mutants. 30 checks, was 25.
- **R2-D**: class enumeration per §11.4.276(C), measured at the tip with the census's own `unwrapped_git_calls` over every sourced-library and `no-git-execution` shell row (control needle: `covenant_propagation_engine.sh`, found). R4-2 already judged readers of READ-ONLY libraries (the existing case C2r4d uses `git rev-parse`; the round-2 review's statement that it needs a write was a misreading). The real gap was a library whose ROW says it runs no git: R4-2 never looked at its readers, and nothing looked at the row. Found one real member: `scripts/gates/lib/covenant_propagation_engine.sh` ran `if ! git -C "$engine_repo" ls-files --error-unmatch` bare, in the caller's shell (an ambient `GIT_DIR` overrides `-C`), under a row claiming `no-git-execution` (123 files source it at `2d691b82`: 116 gate wrappers and 7 fixtures or test harnesses). Fixed: the call goes through `_cpe_git` (subshell scrub) and the row is now `sourced-library`. New census rule R3-D: a `no-git-execution` row on a shell file with a git command at command position is UNSCRUBBED; measured over all 61 such rows: exactly 1 hit (the real one), 0 false positives (echo/printf and message lines are text). Cases C2r3d/C2r3d2/C2r3d3 in `tests/test_git_env_class.sh`. The docstring guidance "a production sourced library instead wraps git in a subshell" is corrected: the round-2 reviewer counted 3 pre-existing libraries wrapping in a subshell and 11 of the 15 pre-existing rows as bare reads (my own enumeration agrees that most are; a precise count is UNCONFIRMED) whose stated reason is "callers scrub first", which R4-2 enforces on their readers.
- **R2-E**: docstring guidance corrected: a hook that must follow its caller gets a `subject-follows-caller` row; `scripts/hooks/post-merge` and `constitution-submodule-post-checkout` scrub on purpose (the latter locates its repository by its own path). Whether `post-merge` behaves correctly in the F1 scenario (bare git dir, work tree without `.git`) is UNCONFIRMED and owed (item below).
- **R2-F**: `docs/qa/con653_round2/run_test_git_env_class.log` is replaced by a complete run (summary line present), see `docs/qa/con653_round3/`.

Owed, UNFILED (no tracker item exists; none invented; the tracker engine in this tree writes the tracked database and four derived documents, which this change does not touch, and the id allocator is operator-controlled — operator decision 2026-12-09):
1. UNFILED - owed (Task): `plugins/pi-constitution/pi-constitution.ts` still UNSCRUBBED (CON-676 owns it; its title still says 324 remaining; database update owed).
2. UNFILED - owed (Task): 112 tracked files with an extension in no closed list (`.policy`, `.http`, `.meta`, ...): census exits 1 on them (unclassified); classify or add to the closed lists.
3. UNFILED - owed (Task): `.specify/integrations/speckit.manifest.json` records the pre-change hash of `.specify/scripts/bash/create-new-feature.sh`; no refresh tool in the tree (F8).
4. UNFILED - owed (Task, measurement): measure `scripts/hooks/post-merge` (scrubs, then `|| pwd` fallback) in the F1 scenario (bare git dir + work tree without `.git`); UNCONFIRMED whether it misbehaves.
5. UNFILED - owed (Task, nit): `census_after.tsv.txt` in `docs/qa/con653_round2/` says tracked=14711 (captured before its own files were committed).
6. UNFILED - owed (Task, nit): while the known residue keeps the census at exit 1, a new class regression changes only the counts, not the exit code (reviewer W5); close by clearing the residue (items 1 and 2) so exit 0 becomes the guard.
7. UNCONFIRMED: whether the pre-existing flake F11 of the round-1 review was ever filed.

### Round 4 (review of `2d691b82`: findings A-D and two nits; `main` merged first)

- **D (data safety)**: `docs/qa/con2022_retest_head_review_r4_2026_12_15/probe_record_preconditions.sh` and `run_release_suite.sh` arrived from `main` with no scrub. With `GIT_DIR` naming a throwaway sentinel repository the old probe committed into it (1 -> 3 commits); the migrated one does not (1 -> 1). Applied `git_env_scrub_migrate.py --apply`. Census on the merged tree: members=1218, hermetic 992 -> 994, unscrubbed 3 -> 1 (`plugins/pi-constitution/pi-constitution.ts`). Evidence: `docs/qa/con653_round4/finding_D.txt`.
- **A**: after `git --git-dir=X --work-tree=Y merge` (no `.git` in `Y`) the post-merge hook's background apply refused with `config is not inside a git repository`: the engine clears `GIT_*` and rediscovers from disk. `cli.py` now takes `--repo-root` + `--git-dir` (given together; the config must lie inside the root) and the hook passes them. `tests/test_issue_sync_hook_git_env.sh` runs the real engine in that shape (RED 4 of 8 before the fix, GREEN 8 of 8).
- **B**: `tests/test_git_env_wrappers.sh` captures the environment each of `jd__git`, `gp__git`, `pr_git`, `_cpe_git` hands to git with all 14 names exported, with per-wrapper mutants dropping one name (`GIT_DIR`, `GIT_COMMON_DIR`, `GIT_OBJECT_DIRECTORY`, the last name) and the reviewer's two-name `gp__git`. 38 checks.
- **C**: `pr_git` has a real-git check (an ambient `GIT_SHALLOW_FILE` truncates history; reverting to the `env -u` form turns it red). `_cpe_git`'s call site: cases `F8G` and `F8G-MUTANT` in `scripts/gates/covenant_reviewed_digests_mutation_test.sh` source the engine under an ambient `GIT_DIR`.
- **Nit**: the second, duplicate scrub block in `scripts/hooks/guard-destructive-paths.py` is removed.
- **Counts**: corrected above (163 exemption rows at `50d373fa`, 123 sourcing files). The unclassified-extension residue on the merged tree is 115 files (112 at `e484b76e`; the additions came from `main`); the census still exits 1 on it and on the one `.ts` member.

## Attempt 3 (revision 1, 2026-12-07)

Census `python3 scripts/validation/git_env_class_census.py`: **324 unscrubbed** before (task brief said 328; 324 measured at HEAD `50d373fa0c2a`).

Exemptions: `config/git_env_class_exemptions.tsv` holds 163 rows / 198 exempt files; unscrubbed = members − hermetic − exempt, so the existing rows do not cover any of the 324.

Largest unscrubbed directory: **`scripts/gates/` — 104 files** (102 shell, 2 python). Scrubbed only that directory, using the canonical form the census documents: the column-0 `for _ge_v in …; do unset "$_ge_v"; done; unset _ge_v` line in the shell preamble, and `import os as _ge_os` + the ast-detected `for _ge_v in "<list>".split(): _ge_os.environ.pop(_ge_v, None)` for python.

Census after: **220 unscrubbed**. Delta **104** — exactly the directory's count; `scripts/gates/` now reports 0.

Three files are deliberately inserted at line 2 (after the shebang) because their pre-existing scrub spanned backslash-continued lines, which the census rejects as not a single whole preamble line; the original lines were left in place, so the unset is simply performed twice.

The remaining **220** unscrubbed files outside this directory were **tracked, not fixed** at that revision. Next-largest directories: `scripts/custody/` 53, `scripts/issue_sync/` 24, `scripts/testing/` 11.
