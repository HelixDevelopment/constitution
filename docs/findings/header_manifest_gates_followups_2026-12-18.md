# Header and manifest gates: follow-ups and open items (2026-12-18)

**Revision:** 5
**Last modified:** 2026-12-18T15:00:00Z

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
- **Scratch location and space check (reworked in round 4)**: `scripts/lib/scratch_root.sh` is now the single authority for where the pi
  mutation, pi isolation, pi logic, kimi mutants and live-harness mutants suites put their scratch. It refuses (no fallback) a location
  under the passwd home, under `/tmp` or inside the checkout unless the work-data location was declared (`HELIX_WORK_DIR`,
  `HELIX_WORK_DIR_FILE`, `HELIX_WORK_VOLUMES`); the floor comes from the environment or `config/scratch_work.conf`; no host path is
  recorded. A whole-checkout copy (the pi mutation and isolation suites) goes only to `<work>/copies`, never to TMPDIR. Consequence: on a
  host where TMPDIR is under the home and nothing is declared, those suites cannot run. Round 5 (R4-2): the full-suite runner now passes
  `HELIX_WORK_DIR`, `HELIX_WORK_DIR_FILE` and `HELIX_WORK_VOLUMES` to every unit (allowlisted names, documented in the runner guide), and
  the callers ask the library with `--skip-undeclared`, so an undeclared host gives exit 77 `SKIP reason=work_dir_undeclared`, which the
  runner records as SKIP. Earlier text of this note said these suites "report BLIND"; the runner did not: it recorded FAIL `rc_2`
  (round 4, R4-2). Other suites that create their own scratch were not audited.
- **R2-6 (a nit of round 2, recorded here for the first time)**: the shell model of `run_full_suite.py` records
  `python3 -I -m unittest tests.x` as invoking `tests/x.py` (the `if py and o == "-m"` branch). Not fixed. An earlier commit message
  said this was handled in this note; it was not.
- **Round-3 follow-ups left open**: `tests/test_run_full_suite_mutations.sh` cannot conclude while the CON-678 snapshot failures stay
  (the reviewer's targeted driver killed UT1 to UT3; this author did not re-run them); trailers use `Roadmap-Item: UNFILED - owed (header
  manifest gates)` because no item ids were issued for the entries of this note.

- **Round-5 follow-ups and what is still open**: R4-4 (`/dev/shm` and `/var/tmp` are accepted for scratch mode, a memory consideration under
  section 12.6 only), R4-7 (`test_pi_live_matrix_mutations.py --only R1` matches no name and exits 0 with `mutations=0`, a vacuous pass that
  is also on `main`) and R4-8 (the descendant stop cannot reach a process that was reparented earlier, and has a small pid-reuse window
  between listing and kill) are recorded here and NOT fixed. UNFILED - owed. R3-11 (`tests/test_run_full_suite_mutations.sh` UT1 to UT3) and
  R3-13 (no item id on the trailers) stay open: the trailer of the round-5 commits is `Roadmap-Item: CON-PENDING-HDR-MANIFEST`, a pending
  placeholder, not an issued id. UNFILED - owed.
- **Round-5 review (NO-GO at `R_max`) and the structural replacement round**: the class "a host-safety or data-safety decision of the
  scratch-root library is not pinned by its own test, so a reviewer mutant survives, and some equivalence judgements were wrong" is
  answered by a decision inventory, not by one test per mutant: [`scratch_root_decision_inventory_2026-12-18.md`](scratch_root_decision_inventory_2026-12-18.md)
  lists every decision of `scripts/lib/scratch_root.sh` and `.py`, the behavioural case that proves it and the mutants that case
  kills, re-judges every equivalent mutant with a reason, and records the exact mutant count (checked by `--check-doc`). R5-1 to R5-9,
  R5-13 to R5-16 are closed there (R5-13 and R5-14 by library changes, R5-7 also in the pi logic wrapper); R5-10, R5-11, R5-16 by text;
  R5-12 by a real trailer block in the new commits. The commit trailer still carries the placeholder `CON-PENDING-HDR-MANIFEST`, not an
  issued id (R3-13 stays open). UNFILED - owed.
- **R4-3, R4-5, R4-6 fixed in round 5**: a declared root inside the checkout is refused unless it is `.helix/work`; an unwritable declared
  root gives exit 2 (BLIND) not 1; the pi logic wrapper and the live-harness defaults test no longer remap exit codes; the library has a
  companion guide `docs/scripts/scratch_root.md` and the work-data guide and FAQ state the declare-or-BLIND rule.

## Observations from the round-2 review (O1 to O5)

- **O1**: `scripts/gates/cm_status_summary_revision_header.sh` FAILs on `docs/codegraph/Status_Summary.md` (table-form header; the gate wants
  the bold form). Same result on `main`. UNFILED - owed.
- **O2**: `scripts/validation/git_env_class_census.py --root .` FAILs on `main` and on this branch with the same 117 problems (unclassified
  `.in` and `.mutants` extensions, `pi-constitution.ts` and `scripts/lib/md_links.py` unscrubbed, others). UNFILED - owed.
- **O3**: many existing tests make a `git clone --shared` inside a mktemp temp directory (for example `tests/install/test_self_guard.sh`,
  `scripts/release/pr_landing_check.sh`, `scripts/multitrack/test_multitrack_redpin_mutations.sh`), which section 12.9 rule 3 forbids.
  Fleet-wide; one item. UNFILED - owed. This branch no longer adds such a clone inside a scratch area: its two clones moved to the work-data location.
- **O4** (operator to confirm): the live harness `tests/agents/pi/fixtures/pi_live_matrix.py` is classed `fixture` by the move into a `fixtures/` directory.
  Under section 11.4.289 a fixture never produces evidence, and this file does. The operator chose the move; the class or an
  exception must be confirmed or recorded by the operator.
- **O5**: loading the moved helpers with `exec_module` leaves ignored `__pycache__` directories inside the `fixtures/` directories
  (behaviour that existed before the move). UNFILED - owed.
