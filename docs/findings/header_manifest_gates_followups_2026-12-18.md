# Header and manifest gates: follow-ups and open items (2026-12-18)

**Revision:** 1
**Last modified:** 2026-12-18T07:13:35Z

Open items found while making `scripts/gates/cm_doc_revision_header_present.sh` and `scripts/gates/cm_full_suite_manifest_complete.sh`
honest and green (branch `fix/header-manifest-gates`). Nothing here is claimed fixed; each entry says what is known and what is not.

## Filed

- **CON-678**: five SNAPSHOT failures in `tests/test_run_full_suite.sh`. They are identical at the base commit `837cf60a`, so they are
  pre-existing, not caused by this branch. Cause read from the test: it exports `FULL_SUITE_SNAPSHOT_MIN_FREE_MB=999999999` and does not
  restore it. Tracked under CON-678; not re-filed (section 11.4.214: link, do not mint again).

## UNFILED - owed

- **`doc_revision_bump.sh` moves trailing history text onto the new timestamp.** Measured on `docs/guides/full_suite_runner_guide.md`:
  the tool replaced the leading timestamp of the `Last modified` cell and kept the older trailing text, so the old entry's text sat
  under the new timestamp. The tool should add a new leading entry and keep every older entry under its own timestamp. Fixed by hand
  for the guide in this branch (restored from `main`, two new leading entries); the tool itself is unchanged.
- **opencode live matrix and `unit_mutants` returned no verdict under host load** (about 25 load average). Not re-measured on an idle
  host. UNCONFIRMED whether the cause is load or a real hang.
- **lumen `writer_wait` failures under load**: 15 of 40 failed under load, 40 of 40 pass when run alone. The test's timing assumption
  is load-sensitive; root cause of the load sensitivity not established.
- **`tests/test_run_full_suite_mutations.sh` mutants UT1 to UT3** were added but never run (host load).
- **Space check for runner-created scratch**: `scripts/lib/tmp_root_for_tests.sh` now gives the pi mutation, pi isolation, pi logic,
  kimi mutants and live-harness mutants suites a floor and byte budget (section 12.9). Other suites that create their own scratch
  were not audited.

## Observations from the round-2 review (O1 to O5)

- **O1**: `scripts/gates/cm_status_summary_revision_header.sh` FAILs on `docs/codegraph/Status_Summary.md` (table-form header; the gate wants
  the bold form). Same result on `main`. UNFILED - owed.
- **O2**: `scripts/validation/git_env_class_census.py --root .` FAILs on `main` and on this branch with the same 117 problems (unclassified
  `.in` and `.mutants` extensions, `pi-constitution.ts` and `scripts/lib/md_links.py` unscrubbed, others). UNFILED - owed.
- **O3**: many existing tests make a `git clone --shared` inside a mktemp temp directory (for example `tests/install/test_self_guard.sh`,
  `scripts/release/pr_landing_check.sh`, `scripts/multitrack/test_multitrack_redpin_mutations.sh`), which section 12.9 rule 3 forbids.
  Fleet-wide; one item. UNFILED - owed.
- **O4** (operator to confirm): the live harness `tests/agents/pi/fixtures/pi_live_matrix.py` is classed `fixture` by the move into a `fixtures/` directory.
  Under section 11.4.289 a fixture never produces evidence, and this file does. The operator chose the move; the class or an
  exception must be confirmed or recorded by the operator.
- **O5**: loading the moved helpers with `exec_module` leaves ignored `__pycache__` directories inside the `fixtures/` directories
  (behaviour that existed before the move). UNFILED - owed.
