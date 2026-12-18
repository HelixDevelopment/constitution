# Fixture commit into the caller's repository — owed items (UNFILED - owed)

**Revision:** 1
**Last modified:** 2026-12-18T00:00:00Z

| Field | Value |
| --- | --- |
| **Revision** | 1 |
| **Last modified** | 2026-12-18T00:00:00Z |
| **Scope** | follow-ups of the branch `task/fixture-commit-data-safety` (review rounds 1 and 2) |
| **Status** | active |

No tracker item exists for this work and there is no id allocator on `main` yet, so no id is invented
(§11.4.6). The commits carry the trailer `Roadmap-Item: UNFILED - owed (fixture-commit data safety)`.
Each entry below is to be filed as its own item once the allocator lands (§11.4.302(B)).

## Owed items

1. **Fixture commit data safety (the branch itself).** `scripts/gates/cm_full_suite_manifest_complete_mutation_test.sh`
   committed into the caller's repository when a fixture failed inside `$(...)` (an empty path makes
   `git -C ""` stay in the current directory). The branch adds the layers (empty-argument guards, checked
   substitutions, a git ceiling above the scratch directory, exit 2 on setup failure) and
   `tests/test_fixture_failure_leaves_repo_untouched.sh`, which proves each layer alone and the controls.
2. **Three CON-653 tests have no row in `config/full_suite_manifest.tsv`** (measured 2026-12-18 with
   `grep -c <path> config/full_suite_manifest.tsv`, each 0): `tests/test_git_env_scrub_migrate.sh`,
   `tests/test_git_env_wrappers.sh`, `tests/test_issue_sync_hook_git_env.sh`. Pre-existing, not caused by
   this branch; not added here because a row needs the runner's own `--generate-manifest` and the
   matching guide census, which belong to the CON-653 change that introduced the tests.
3. **The runner's per-unit timeout is one value (900 s) for every unit** (doubled only for go-test units
   and `run_all.sh`). The new test is held below it by trimming the injected-failure runs; a per-row
   timeout in the runner, with its own test, would remove the dependency on that margin.
4. **Census findings that pre-date this branch** (`scripts/validation/git_env_class_census.py`, same on
   `main`): UNSCRUBBED `plugins/pi-constitution/pi-constitution.ts` and `scripts/lib/md_links.py`, and
   two extensions (`.in`, `.mutants`) outside the closed lists.
