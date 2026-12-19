# Fixture commit into the caller's repository — owed items (UNFILED - owed)

**Revision:** 6
**Last modified:** 2026-12-19T12:00:00Z

| Field | Value |
| --- | --- |
| **Revision** | 6 |
| **Last modified** | 2026-12-19T12:00:00Z |
| **Scope** | follow-ups of the branch `task/fixture-commit-data-safety` (review rounds 1 to 7) |
| **Status** | active |

No tracker item exists for this work and there is no id allocator on `main` yet, so no id is invented
(§11.4.6). The commits carry the trailer `Roadmap-Item: UNFILED - owed (fixture-commit data safety)`.
Each entry below is to be filed as its own item once the allocator lands (§11.4.302(B)).

## Owed items

1. **Fixture commit data safety (the branch itself).** `scripts/gates/cm_full_suite_manifest_complete_mutation_test.sh`
   committed into the caller's repository when a fixture failed inside `$(...)` (an empty path makes
   `git -C ""` stay in the current directory). The branch adds the layers (empty-argument guards, checked
   substitutions, a git ceiling above the scratch directory, exit 2 on setup failure) and
   `tests/test_fixture_failure_leaves_repo_untouched.sh`, which proves each layer alone and the controls and (round 3,
   structural) replaces the spelling-based checks by a PROPERTY check: `scripts/validation/fixture_site_property.py`
   derives the fixture creators and the guarded helpers from the script text, and the test injects a failure at
   every creator-substitution site and calls every path-taking function with an empty argument, asserting the
   surrounding repository is unchanged (a stdlib-only lexical analyzer; its header states what it does not model). Round 5 added a named list of constructs the analyzer treats as findings and a run-time census of creator call lines. The independent review of round 5 showed that this chases SOURCES and loses to new spellings (the fourth recurrence of one class), so the structural replacement round closes the SINKS instead: git, cd and pushd are spelled only inside four guarded helpers, every path-taking helper calls `fixdir` (the resolved path, and for git the repository top level, must lie under the scratch dir; an empty path never passes), string-evaluation sinks (`${!x}`, `${x@P}`, `mapfile -C`, `command_not_found_handle`, PS4, `bash -s`, `xargs sh -c`, `find -exec`, wrappers) are findings, and the proof runs the first hidden-creator mutants with only that sink guard left. The lexical analysis is NOT claimed to find every spelling; the test file itself runs git and cd outside the proof. The residual limits are listed in the analyzer header and are not claimed to be caught.
   **Round 7 (review S1, fresh budget).** The lexical layers did not stop eight spellings of git (sed `e`, `env -S`, `bash /dev/stdin`,
   `bash /dev/fd/0`, python `posix_spawnp`, readonly CDPATH, `exec git` in sed `e`, a backgrounded sed `e`) nor a git argument after the
   first. The protection is now physical: the script re-runs itself in a bubblewrap read-only view (`scripts/lib/fixture_contain.sh`),
   exit 2 without it, and `tests/test_fixture_containment.sh` proves it by observing the caller, a decoy, the parent directory and the
   fake HOME from outside, with 75 mutants (reviewer N01..N25, own X01..X34) each also run without the sandbox as a control. The
   lexical checker, `fixdir`, `gitc`, `cdt` and the old test are kept as secondary tripwires and say so. Inventory:
   `fixture_containment_inventory.md`. The old test's census covers creator functions only.
2. **The manifest gate FAILs, on this branch and on `main` alike.** `bash scripts/gates/cm_full_suite_manifest_complete.sh --root .`
   (read-only; measured 2026-12-18 in a throwaway clone of each) reports **37 census files without a
   manifest row on the branch tip and on `main`, and the two sorted lists of paths are identical**
   (`cmp` of the two lists: equal). The set includes three CON-653 tests that were measured with
   `grep -c <path> config/full_suite_manifest.tsv` = 0 (`tests/test_git_env_scrub_migrate.sh`,
   `tests/test_git_env_wrappers.sh`, `tests/test_issue_sync_hook_git_env.sh`) and
   `tests/testing/test_live_model_matrix_guarded.py`. Pre-existing, not caused by this branch; not fixed
   here because a row needs the runner's own `--generate-manifest` and the matching guide census, which
   belong to the change that introduced those tests. (An earlier revision of this item named only three
   tests; that was an undercount.)
3. **The runner's per-unit timeout is one value (900 s) for every unit** (doubled only for go-test units
   and `run_all.sh`). The new test is held below it by trimming the injected-failure runs; a per-row
   timeout in the runner, with its own test, would remove the dependency on that margin.
4. **Census findings that pre-date this branch** (`python3 scripts/validation/git_env_class_census.py --root .`,
   measured 2026-12-18 on the round-5 tree): FAIL with `members=1223 hermetic=998 exempt=223 unscrubbed=2`.
   UNSCRUBBED: `plugins/pi-constitution/pi-constitution.ts` and `scripts/lib/md_links.py`. 115 tracked files outside the census (their
   extension is unclassified) have an extension that is neither code nor in the closed data list: `.raw` 24, `.headers` 28, `.meta` 28,
   `.http` 13, `.head` 7, `.in` 8, `.norm` 3 (`paired_red.norm`, `paired_run1.norm`, `paired_run2.norm`),
   `.TEMPLATE` 2, `.mutants` 1, `.policy` 1. An earlier revision named only `.in` and `.mutants`, which
   missed `.norm` and the rest. On `main` the tracked `.norm` count is 3 and the `.raw` count is 24, equal to the
   branch; the full census was not re-run on `main`, so that the whole 115 is identical there is UNCONFIRMED.

## Round 5 notes

- Trailers: new commits on this branch carry `Roadmap-Item: CON-PENDING-FIXTURE-DATA-SAFETY` (corrected spelling, review ds_s8 F8-5c); the earlier commits carry
  `UNFILED - owed (fixture-commit data safety)`. The two must be reconciled before any push (review item R4-8).
- The message of commit 6e1adf29 names the wrong path for the analyzer; the file is
  `scripts/validation/fixture_site_property.py`. A pushed history is not rewritten (§11.4.113); this note is the correction.
