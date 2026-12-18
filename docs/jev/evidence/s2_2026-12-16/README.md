# Round 2 remediation: host-safety tests of the jev calibrator (`vehicle/jev-calib-structural`, 2026-12-16)

Round-1 review verdict: source correct, NO-GO because the tests pinned instances. Head reviewed: `a3818fad`.
The head this file describes is `56269ba6` (the operator's exit-2 decision), which DOES change source:
`scripts/jev/jev-calibrate-schedule.sh` and the four `scripts/jev/systemd/*.service.in` templates. Everything below the section
"Exit 2" was recorded at `7afff1a4`, before that change, and does not by itself describe the current head.

## Exit 2 (head `56269ba6`)

Operator decision 2026-12-16 (relayed, not verbatim): an unreadable memory pressure input makes the scheduler exit 2; every other
skip stays 0.

- RED regenerated on the old scripts (scripts of `41a4261b`'s source, tests of `56269ba6`, scratch copy; `exit2/red/`): schedule
  71 pass / 3 fail, production path 8 / 1, unreadable matrix 37 / 4, hard-ceiling grid 24 / 1 (same counts as the first RED).
  The original RED logs were overwritten by GREEN runs; `exit2/red/` replaces them.
- Full run 1 and run 2 on a detached checkout of `56269ba6` (`exit2/run1_*.log`, `run1.tsv`, `run2_*.log`, `run2.tsv`): 17 files,
  pass=1117 fail=0 skip=1, all rc 0; per file exit code and summary line identical in the two runs. The skip is the live suite
  pointed at a nonexistent alias on purpose. (Run 2 was redone after a host restart; run 1 is the earlier one.)
- The 17 reviewer mutants merged onto `56269ba6` (`exit2/mutants/`, `driver2.sh`): 15 KILLED by a behavioural FAIL line
  (F1, F2, F3, F4, F6, F7, F8, F9, H1 to H5, C1, C2); the two comment-only controls SURVIVED, as they must.
- `systemd-analyze --user verify` of the four units returned 0 (text check only; no unit was started).

## Recorded at `7afff1a4` (before the exit-2 change)

| Commit | Content |
| --- | --- |
| `7afff1a4` | the tests and the two finding documents; both full runs used it (last column of `runs.tsv`) |
| `445d37ba` | three manifest rows and the census line; `git diff 7afff1a4 445d37ba -- tests scripts plugins` is empty |

Evidence class: UNIT / gate-logic (§11.4.289(C)(2)). The calibrator and the labeller are recording stubs. Nothing here proves
behaviour of a live systemd unit or of a real labeller.

### Results

- Reproduction: the eight surviving reviewer mutants F7, F8, F9, H1, H2, H3, C1, C2 survive the tests of `a3818fad` (`old_tests/`).
- At `7afff1a4` all 15 reviewer mutants (those eight, plus F1, F2, F3, F4, F6, H4, H5) are killed by a behavioural `FAIL`
  line, and both comment-only controls survive (`new_tests/`; `driver.sh`; `reviewer_mutants/*.diff`). The driver removes each
  test file's own inline mutants and does not count `MUTANT-SETUP-ERROR`. It runs the new test aimed at each mutant
  (F1, F2, F3, F6 and the scheduler control run several files).
- Full runs: 17 files (the 14 entries of the `s1` runner plus 3 new files), twice, on a detached checkout of `7afff1a4`.
  Each run: pass=1107 fail=0 skip=1, all rc 0; the per-file summary lines of the two runs are identical. The skip is the live
  suite, pointed at a nonexistent alias on purpose.
- `cm_full_suite_manifest_complete.sh` / `--verify-manifest`: 36 problems, the count of base `8cbba03d`, none of them from this
  branch's new files (39 before commit `445d37ba`). The gate still FAILs.

### Findings

| Finding | Change |
| --- | --- |
| N1 hard ceiling only daily, CPU/load readable | `test_jev_calibrate_hard_ceiling.sh`: generated grids over kinds, paths, unusable CPU/load, knobs, memory input forms, state contexts |
| N2 only state file present and status file absent | unreadable matrix: state-file and status-file presence are dimensions (two shards) |
| N3 never tested without `JEV_TEST` | `test_jev_calibrate_schedule_production.sh`: bwrap overlay of `/proc/pressure`, `/proc/loadavg`, `/proc/meminfo`; SKIP with reason if unavailable (ran here, no skip) |
| N4 only an empty meminfo | `test_jev_calibration_safety.sh` (g): malformation forms x knob combinations, mid-run breakage, failing `ps` |
| N5 stale scan count | the scan here ran after every evidence file existed |
| stale row P2 | updated, with the policy document |

### Fixture constants: varied or held, with the reason

Varied: run kind, path, busy_skips, MAX_BUSY_SKIPS, state file (valid, absent, corrupt, empty, no directory), status file,
lock/log/threshold files, MAX_CPU_PSI, MAX_MEM_PSI, HARD_MEM_PSI, MAX_LOAD_PER_CPU, memory value and line form, JEV_NPROC,
JEV_CALIBRATE_PARALLEL, JEV_TEST, dry run against `--now`, per-call MB, RAM reserve.

Held: the calibrator stub exits 0 (refusal cells never run it); one sample row and TRIGGER_N=1 in the scheduler grids (the
trigger threshold is T6 of the schedule suite); `flock` present (its absence is refused before any input is read); per-call
thread count and thread share at their defaults in the meminfo matrix (they belong to the thread bound, covered by the adaptive
suite). UNCONFIRMED: this list is what the author enumerated; a reviewer may find another constant.

## Not verified

- No live systemd timer, no real labeller, no kernel without PSI (only an overlay that hides `/proc/pressure`).
- The production test was not run on a host without bwrap or user namespaces, nor as root.
- `ps` exiting 0 with no output is not tested (only a failing `ps`).
- P1 (the §11.4.285 promotion rule) is untouched and still owed. The literal username in other tracked documents is still owed.
- The mutants inside the test files stop at the first batch with a mismatch; a `KILLED` line is not a total over all cells.

## Review follow-ups (independent review of `c42be7eb`, verdict GO-with-follow-ups)

Fixed after that review (no source behaviour changed; the exit-2 line is untouched):

- F1: the T10 unit check is whitespace-tolerant (`SuccessExitStatus = 2`, indented `SuccessExitStatus=2`, spaced and indented `ExecStart = -`); three new golden-bad fixtures; the reviewer mutants RM7 and RM10 applied to `jev-calibrate.service.in` now fail T10.
- F2/F4: the documents are linked from `docs/jev/README.md` and `docs/findings/README.md`; revision headers bumped.
- F3: the two r10 survivor `.py` files moved to `r10_2026-12-16/survivors/fixtures/` with `fixture` rows in `config/full_suite_manifest.tsv`.
- F6: `scan_username.sh` is case-insensitive and reads binary files (`grep -rial`), with an upper-case and a NUL-binary positive needle; `scan_result.txt` regenerated.
- F7(b): the scheduler help text lists `stale` and says 4 timers (comment text only).
- F8: the matrix and production tests pin the exact refusal line.
- `SHA256SUMS` of this directory was regenerated after the edits above (coherently: every file but itself, sorted `LC_ALL=C`).
