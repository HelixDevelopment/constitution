# Header and manifest gates: follow-ups and open items (2026-12-18)

**Revision:** 7
**Last modified:** 2026-12-19T15:00:00Z (revision 7: N5 sentence corrected, review hdr_v2_r1 F4; revision 6: fix-item briefs for the spotted failures, review hdr_r5 N5 and N9; revision 5: 2026-12-18T15:00:00Z)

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

## Fix-item briefs for the conductor (review hdr_r5 N9; no ids are minted here)

Each row is a brief for one `ISSUE` or `BUG` record (section 11.4.302(B)); the conductor files it, links it (section 11.4.214: CON-678 already
exists for the SNAPSHOT rows) and puts the minted id into the landing trailers (`--placeholder-re` of the landing note in
[`scratch_root_decision_inventory_2026-12-18.md`](scratch_root_decision_inventory_2026-12-18.md)). Type is the proposed section 11.4.16 type. The first
step for every row is the section 11.4.292 reproduction on the recorded command; nothing below is a root cause.

| Brief | Type | What was observed (evidence) | First step | Acceptance |
| --- | --- | --- | --- | --- |
| SNAPSHOT x5 in `tests/test_run_full_suite.sh` | Bug (link to CON-678, do not mint) | five failures identical at base `837cf60a`; the test exports `FULL_SUITE_SNAPSHOT_MIN_FREE_MB=999999999` and does not restore it (read from the test, not re-run) | run the test at the base commit, confirm the five names | the five cases pass in one run and the export is scoped to the case that needs it |
| opencode live matrix and `unit_mutants` return no verdict under load | Bug | no verdict at load average about 25; not re-measured idle; cause UNCONFIRMED (load or a real hang) | run each alone on an idle host, then at load, with a wall-clock cap | either a verdict in both conditions or a recorded honest SKIP code; cause stated as fact |
| lumen `writer_wait`: 15 of 40 cases fail under load, 40 of 40 alone | Bug | `scripts/lumen/tests/test_lumen_mcp_writer_wait.sh`, host load 40-55, 658 s | repeat under a controlled load generator | timing assumption replaced by a condition wait, or the load limit declared in the manifest row |
| UT1 to UT3 of `tests/test_run_full_suite_mutations.sh` never run | Task | added in round 3, blocked by CON-678 | run after the SNAPSHOT rows are fixed | the three mutants are killed or judged equivalent with a reason |
| `doc_revision_bump.sh` keeps old trailing text under the new timestamp | Bug | measured on `docs/guides/full_suite_runner_guide.md` | rerun on a copy | a new leading entry is added and every older entry keeps its own timestamp |
| shell model of `run_full_suite.py` reads `python3 -I -m unittest tests.x` as invoking `tests/x.py` (R2-6) | Bug | the `if py and o == "-m"` branch | run the model on that command line | the module is mapped to its file or reported as unmodelled |
| `test_pi_live_matrix_mutations.py --only R1` matches nothing and exits 0 with `mutations=0` (R4-7, also on `main`) | Bug | vacuous pass | run with a non-existent id | a selector that matches nothing exits non-zero |
| descendant stop cannot reach an earlier-reparented process and has a pid-reuse window (R4-8) | Bug | recorded, not reproduced | build the reparent scenario from the structural-round selftests | a stated limit or a closed window with a test |
| O1 `cm_status_summary_revision_header.sh` fails on `docs/codegraph/Status_Summary.md` | Bug | same on `main` | run the gate | gate accepts the table-form header or the file is converted |
| O2 `git_env_class_census.py --root .` reports 117 problems on `main` and on this branch | Task | unclassified `.in` and `.mutants` extensions, two unscrubbed files | run the census | zero problems or each classified |
| O3 `git clone --shared` inside mktemp temp directories (fleet-wide; section 12.9 rule 3) | Task | named tests in the note above | list them with the census | clones moved to the work-data location |
| O5 ignored `__pycache__` inside `fixtures/` after `exec_module` | Task | behaviour that existed before the move | load a helper and list the tree | `sys.dont_write_bytecode` set or the load path changed |

O4 (the class of `pi_live_matrix.py`) stays an operator decision, not a brief.

**Out-of-scope note for the F10 edit (review hdr_r5 N5).** The `README.md` row edit of commit `090a9477` (the CONTINUATION row, revision 21 to the
current one) is outside the item's scope; its reason in the section 11.4.293 closed list is `fix-gate-or-test` (it makes `CM-README-DOC-LINK-FRESHNESS`
pass). That commit has no `Out-of-scope:` trailer and history is not rewritten. No commit on this branch carries the README line: the two
`Out-of-scope:` lines of `a4766166` name other paths and sit in a body paragraph, so `git interpret-trailers --parse` does not return them as trailers
(section 11.4.293(A) says trailer). New commits of this branch put every `Out-of-scope:` line in the trailer block (the last paragraph, directly before
`Roadmap-Item`). The README line is OWED to the landing commit or the pull request description:
`Out-of-scope: README.md — fix-gate-or-test — CONTINUATION row of the README link-freshness gate (commit 090a9477)`.
