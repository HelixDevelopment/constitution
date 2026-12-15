# Review round 6 evidence (2026-12-15)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-15 |
| Last modified | 2026-12-15 |
| Branch | `vehicle/jev-calib-adaptive` |
| Commit under test | `43eab24e`: `2fc642a2` (the round-6 production and test changes), `ab2a7df4` (the adaptive suite split into 3 shard files, its manifest rows, findings rev 5), `dc76cb07` (the exact run-budget clock, the S5 flake fix) and `43eab24e` (a comment and findings correction of the measured gap, no behaviour change) |
| Parent of that commit | `ff065862` (the round-5 evidence commit; its code commit is `687a15a2`, the round-5 review target) |
| Class | UNIT / GATE-LOGIC (§11.4.289(C)(2)): every labeller is a local fake. Nothing here is evidence that a real model labels well. |

The local username is shown as `<U>` in every log. Before the commit, 34 occurrences of the local username were rewritten to `<U>` (0 left after; the 34 found before show the search sees the name, and a fabricated needle was found 0 times, so it does not match everything). A secret-pattern scan of this directory found 0 hits; the same scan on a copy with one planted canary token found 1. `SHA256SUMS` covers every other file in this directory and its subdirectories.

## Tools on the host that produced these logs

| Tool | Default PATH | GNU-first PATH (`/usr/bin/gnu<tool>`, used by O1g, L3bg, PF1b) |
| --- | --- | --- |
| dd | `dd (uutils coreutils) 0.10.0` | `dd (coreutils) 9.7` |
| head | `head (uutils coreutils) 0.10.0` | `head (GNU coreutils) 9.7` |
| timeout | `timeout (uutils coreutils) 0.10.0` | `timeout (GNU coreutils) 9.7` |
| mv | `mv (GNU coreutils) 9.7` | `mv (GNU coreutils) 9.7` |
| python3 | Python 3.14.4 | same |
| bash / bubblewrap | 5.3.9 / 0.11.1 (R1 PID namespace: inner pid 2) | same |

The first lines of each adaptive log print the dd, head, mv and python3 identities, whether the GNU shim was found
(`GNU_OK=yes`), the R1 namespace result and the measured host slack (`SL=1s` in every log here).

## Why the reader was replaced (F-A)

`dd_measure.txt` (made by `dd_measure.sh`): 1.5 MiB is written to a pipe as 1536 writes of 1 KiB and read with the
round-5 reader `dd bs=65536 iflag=count_bytes count=2097152`.

| dd | Bytes kept | Writer |
| --- | --- | --- |
| uutils 0.10.0 | 1572864 of 1572864 | wrote everything |
| GNU 9.7 | 32768 of 1572864 | EPIPE after 32768 bytes |

On a pipe, GNU dd stopped after 32768 bytes although the byte cap was 2097152, while uutils dd kept all 1572864 bytes.
So the round-5 cap depended on which coreutils was installed. Round 6 replaces the reader with a python3
`os.read`/`os.write` loop that counts bytes. Before any call, each run checks the reader once by its behaviour (cases
PF1*): four single-byte writes, each awaited, then six more bytes against a cap of 6. The reader must keep exactly
`xxxxyy` and stop on its own, otherwise the run refuses with rc 2. Measured cost of that check on this host: 11 runs,
median 39.7 ms, max 54.5 ms.

PF1b runs the check against three readers that are wrong on a pipe: GNU `dd iflag=count_bytes`, GNU `head -c` and GNU
`dd iflag=count_bytes,fullblock`. The check refuses all three. An informational line in PF1b (no assertion) shows that
the round-5 dd reader on this host's default uutils dd passes the check. The calibrator does not use it any more.

## Files

| File | What it is |
| --- | --- |
| `red_new_cases_vs_ff065862.log` | RED: the round-6 new and changed cases of the final `tests/jev/test_jev_calibrate_adaptive.sh`, run against the scripts of `ff065862` (`JEV_ADAPTIVE_SRC`, mutants off). Case T, a static check, always runs. |
| `fe_red_filter_demo.txt` | RED for F-E: the 21 bypass forms of R1's self-test, judged by the round-5 R1 filter and by the round-6 filter. |
| `dd_measure.sh`, `dd_measure.txt` | The dd measurement above. |
| `adaptive_full_pre_commit.log` | The whole adaptive suite on the working tree before the FG1 oracle fix: pass 489, fail 1 (mutant `worker-no-stop-check` survived), rc 1, 540 s, load 4.14 -> 7.72. Each line starts with a timestamp. It is the RED for that oracle fix and the runtime figure before the commit. Superseded by the committed-head runs. |
| `run1_<suite>.log`, `run2_<suite>.log` | The 13 calibration suite files (10 suites plus the 3 shards of the adaptive suite), each run twice on the committed head, one at a time, `nice -n 10`, `timeout 600` (as `tests/jev/run_all.sh` runs each test), with the load recorded before and after. |
| `runs.tsv` | One row per suite run: run, suite, rc, wall seconds, 1-minute load before and after, the suite's own summary line, the head. |
| `shard_map_checks.txt` | The shard map's own checks, run on the committed head in a scratch copy: a case listed in two shards, a mutant whose cases span two shards and a mutant with no case ids each FAIL; an unknown shard value exits 2; the unchanged file passes. |
| `superseded_2fc642a2/` | The two committed-head runs of `2fc642a2`, kept as the RED for the runtime fix: in run 2 the single adaptive file was killed at the 600 s cap (rc 124). Same layout as above, 11 suites. |
| `superseded_ab2a7df4/` | The first committed-head run of `ab2a7df4`, stopped after shard 1 failed once (`S5 golden-false: and labels`, expected 3 got 0, line 56 of its adaptive log) and shard 2 had reached `ok 184`. The 10 other suites passed. Kept as the RED that found the S5 flake. |
| `superseded_dc76cb07/` | The start of a run on `dc76cb07`, stopped by me after its first suite (math, rc 0) to correct a measured range quoted in a comment (`43eab24e`). Not evidence of anything; kept so that nothing is removed. |
| `s5_exp_driver.sh`, `s5_exp_instrumentation.diff` | The S5 experiment: the loop that ran it (copied from the session) and the two-hunk patch that made the scratch copy of the `ab2a7df4` calibrator align its start and log its clock reads. Not run by any suite. |
| `s5_exp_late.log`, `s5_exp_early.log`, `s5_exp_none.log`, `s5_exp_runs.txt` | The experiment records: one line per calibrator run (start time, first admission, the whole-second values the calibrator read), and one line per S5 run (alignment, rc, FAIL count). |
| `red_s5_fix_vs_ab2a7df4.log` | RED for the S5 fix: the final test file, cases S5 S5c A10 A8, run against the `ab2a7df4` scripts (`JEV_ADAPTIVE_SRC`, extracted with `git archive`, hash checked), mutants off. |
| `green_s5_fix_pre_commit.log`, `mutants_s5_fix_pre_commit.log` | The same cases on the new scripts, then with the 15 mutants that target the budget code. Run on the working tree that became `dc76cb07` (no code or test edit between these runs and that commit, per the session record). Superseded by the committed-head runs. |

## RED (before the fix)

`red_new_cases_vs_ff065862.log`: pass=73 fail=56, rc 1, 64 s, load 4.16 -> 4.12.

| Case | Fails on `ff065862` | What failed |
| --- | --- | --- |
| O1g | 2 | with GNU coreutils first on PATH, the round-5 dd reader lost even a label that sat inside both caps (after 0.5 MiB of padding), and a label after 1.5 MiB of padding was not reported as past the read cap |
| PF1r, PF1u, PF1n, PF1o | 3 each | there is no reader check: a reader that counts reads instead of bytes, has no cap, never exits, or keeps one byte over the cap is not refused (rc 0, 3 calls made) |
| PF1b | 9 | the three wrong GNU readers are not refused before the calls (rc 0, 3 calls made) |
| MG1a, MG1b, MG1c | 1, 1, 7 | see the note below the table: these fail because the round-6 test seams do not exist in `ff065862` |
| FF1t, FF1i | 3, 3 | the TERM or INT sent from inside the rename of the config copy killed that rename (the shim died before it could log, so the control reads 0); the run exited 143 or 130 with the new results not stored and no message |
| FG1 | 5 | TERM during wave launch: no stop mark; the run exited while its worker was still setting up a call; the worker then started a call to the labeller and a call directory was left in TMPDIR |
| FG2 | 1 | no stop mark after the TERM |
| MV1 | 6 | a directory at the evidence copy's path: exit 0 instead of 3, the config copy and the status were updated anyway, and the staged file was moved into the directory; a directory created just before a rename: exit 0, no `COMMIT INCOMPLETE`, the temp moved into it |
| P1 | 3 | with a config directory whose path holds a space, the backup prune deleted the file named by the path's first word and kept the wrong copies |
| C7 | 3 | the scheduler exits 0 and says nothing when `busy_skips` cannot be written (rc 2 expected, with the reason and the failed reset reported) |

MG1a, MG1b and MG1c are not RED for a defect in `ff065862`. Its process-group code was already correct: it cuts
everything up to the last `) `, takes the pgrp field, falls back to `ps` and refuses with rc 2 on garbage or a group
`<= 1`. Round 6 added the `JEV_TEST`-only seams `JEV_SELF_STAT_FILE` and `JEV_SELF_PGID_REPORT` so that this code can
be tested. Without the seams the MG1 cases cannot feed a crafted stat line or read the derived group, so they fail on
`ff065862`. Their real evidence is the mutants they kill: `rv5-mypgid-field6`, `rv5-mypgid-refusal-off`,
`mypgid-first-paren`, `mypgid-no-ps-fallback` and `mypgid-le1-dropped`.

These cases pass on the `ff065862` scripts: O1, L3b, L3bg, R1, RVC, RVE2, RG1, MG1d, PF1c, PF1p, A6, C4, and the
group-reap assertion of FG2. Their RED evidence is the mutants they kill and, for R1, the F-E filter demo.

## F-E: the R1 filter (`fe_red_filter_demo.txt`)

| Filter | Bypass forms refused |
| --- | --- |
| round 5 (`ff065862`): `(builtin\|command\|env\|exec) kill`, `/kill`, `unset` | 5 of 21 (`command -p kill -9 -1`, `eval`, `source`, `$'\057bin\057kill'`, `python3` and 11 more pass through) |
| round 6 `r1_refuses` | 21 of 21 |

R1 also runs `reap_group` only inside a new PID namespace (bubblewrap), where pid and group 1 belong to the sandbox.
Without bubblewrap R1 is SKIPPED, never passed.

## The 600 s cap (runtime RED and fix)

`superseded_2fc642a2/runs.tsv`: on `2fc642a2` all 11 suites passed in run 1, the adaptive suite in 535 s (pass 491, all
119 mutants KILLED) at load 5.4 -> 6.3. In run 2 the first 10 suites passed again, and the adaptive suite was killed
by the 600 s cap (rc 124) after `ok 483` of 491 assertions, none failing, while the 1-minute load rose from 7.72 to
36.07. The load came from other processes on the host; none of this suite's processes were left running afterwards.
That is the round-3 finding (row 13 of `docs/jev/calibration_round3_findings.md`) coming true.

Fix (`ab2a7df4`): the suite is 3 test files, each under its own 600 s cap. `test_jev_calibrate_adaptive.sh` is shard
1; `test_jev_calibrate_adaptive_shard2.sh` and `_shard3.sh` set the shard and source it, so cases, mutants and the
shard map stay in one file. A shard runs its own cases unmutated first (the control), then every mutant whose case
list lies in that shard. The static check `SH` asserts in every shard that each of the 85 (84 at `ab2a7df4`; S5c was added in `dc76cb07`) cases is in exactly one
shard. A mutant whose case list is empty, names an unknown case or spans two shards is a FAIL.

## The S5 flake (found on `ab2a7df4`, fixed in `dc76cb07`)

The first committed-head run of `ab2a7df4` failed once in shard 1: `S5 golden-false: and labels (expected [3] got [0])`,
rc 1 (`superseded_ab2a7df4/`). S5's golden-false ran a call whose whole bound (timeout + 2 x grace) was EQUAL to the run
budget, which the validators allowed, and expected 3 labels.

Root cause. The run budget was measured as the difference of two whole-second reads (`date +%s` at the run start and at
each admission). That difference is the true elapsed time rounded down or up to a whole second, depending on whether a
second boundary falls between the two reads. Between the run start and the first admission the round-6 reply-reader
check (python3) runs, so some time always passes there.

Decisive experiment (`s5_exp_*`): a scratch copy of the `ab2a7df4` calibrator waits for a chosen clock position before
its run start and logs its clock reads; S5 ran 5 times per alignment, interleaved.

| Alignment of the run start | Start fraction of the second | Gap to the first admission | Elapsed the calibrator read | S5 result |
| --- | --- | --- | --- | --- |
| late (>= .97 s) | .970 to .988 | 0.089 to 0.349 s | 1 s in 15 of 15 reads | FAIL 5 of 5 (both golden-falses: 0 labels) |
| early (just after a boundary) | .000 to .007 | 0.086 to 0.366 s | 0 s in 15 of 15 reads | PASS 5 of 5 |
| none | .033 to .855 | 0.102 to 0.239 s | 0 s in 15 of 15 reads | PASS 5 of 5 |

Toggling only the boundary crossing toggled the failure, so the whole-second clock is the cause. In the other direction
the same rounding let a call start that ends up to 1 s past the budget: case A10 with its bound 1 s below the budget
made 4 calls instead of 1 on `ab2a7df4` (`red_s5_fix_vs_ab2a7df4.log`).

Fix (`dc76cb07`): the run clock is read in nanoseconds (`date +%s%N`; digits only, no leading zero, at most 19 digits,
otherwise exit 3); admission compares exact nanoseconds; both up-front validators refuse a bound EQUAL to the budget
(exit 2), because no call could start inside the budget with an exact clock.

New and changed cases: S5c drives a `date` shim as a fake clock (a run whose call ends exactly at the budget starts it;
1 ns later it does not and the 3 rows are not attempted; a clock that answers `garbage`, `0123456789` or 20 digits is
exit 3 with no call and no thresholds file). S5 now also refuses the equal bound in four forms, and its golden-falses sit
5 s below the budget. A10's bound moved 1 s below the budget.

| Run | Cases | Result |
| --- | --- | --- |
| RED, `ab2a7df4` scripts | S5 S5c A10 A8 | pass 20, fail 19, rc 1, 32 s |
| GREEN, new scripts (pre-commit) | S5 S5c A10 A8 | pass 39, fail 0, rc 0, 12 s, load about 20 |
| Mutants, new scripts (pre-commit) | the same cases plus 15 mutants | pass 54, fail 0, rc 0, 98 s, load 23.8 -> 23.3; all 15 KILLED |

The RED's 19 failures: the four equal-bound refusals (exit 0 instead of 2), S5c's 1 s + 1 ns run (2) and its three bad
clock answers (3 each), A10 (3), and the S5 golden-false `and labels` (expected 3, got 12). That last one is not an
independent RED: it counts the calls the four wrongly admitted equal-bound runs made before it. A8 passed.

## GREEN (committed head `43eab24e`, two runs)

| Suite file | Run 1: rc, wall, load before -> after | Run 1 summary | Run 2: rc, wall, load before -> after | Run 2 summary |
| --- | --- | --- | --- | --- |
| `test_calibration_math.sh` | 0, 67 s, 24.45 -> 27.12 | pass=42 fail=0 skip=0 | 0, 52 s, 22.55 -> 23.20 | pass=42 fail=0 skip=0 |
| `test_calibrate_per_endpoint.sh` | 0, 25 s, 22.86 -> 21.16 | pass=15 fail=0 skip=0 | 0, 28 s, 23.20 -> 26.12 | pass=15 fail=0 skip=0 |
| `test_jev_calibrate_gate_rows.sh` | 0, 10 s, 21.16 -> 20.35 | pass=9 fail=0 skip=0 | 0, 8 s, 23.65 -> 23.12 | pass=9 fail=0 skip=0 |
| `test_jev_calibrate_live.sh` | 0, 0 s, 20.35 -> 20.35 | pass=0 fail=0 skip=1 | 0, 0 s, 23.12 -> 23.12 | pass=0 fail=0 skip=1 |
| `test_jev_calibrate_samples.sh` | 0, 30 s, 20.35 -> 20.45 | pass=22 fail=0 skip=0 | 0, 30 s, 23.12 -> 26.10 | pass=22 fail=0 skip=0 |
| `test_jev_calibrate_schedule.sh` | 0, 74 s, 20.45 -> 26.71 | pass=42 fail=0 skip=0 | 0, 44 s, 22.45 -> 20.85 | pass=42 fail=0 skip=0 |
| `test_jev_calibrate_skeleton.sh` | 0, 2 s, 24.65 -> 24.65 | pass=12 fail=0 skip=0 | 0, 2 s, 20.85 -> 20.46 | pass=12 fail=0 skip=0 |
| `test_jev_calibration_contract.sh` | 0, 41 s, 24.65 -> 18.95 | pass=50 fail=0 skip=0 | 0, 41 s, 20.46 -> 21.51 | pass=50 fail=0 skip=0 |
| `test_jev_calibration_safety.sh` | 0, 80 s, 18.95 -> 22.04 | pass=25 fail=0 skip=0 | 0, 80 s, 21.51 -> 29.82 | pass=25 fail=0 skip=0 |
| `test_pi_gate_calibration_sample.sh` | 0, 6 s, 22.04 -> 21.31 | pass=23 fail=0 skip=0 | 0, 5 s, 23.75 -> 23.21 | pass=23 fail=0 skip=0 |
| `test_jev_calibrate_adaptive.sh` | 0, 258 s, 21.31 -> 20.26 | pass=180 fail=0 skip=0 | 0, 242 s, 23.21 -> 24.63 | pass=180 fail=0 skip=0 |
| `test_jev_calibrate_adaptive_shard2.sh` | 0, 178 s, 20.26 -> 20.52 | pass=195 fail=0 skip=0 | 0, 174 s, 24.63 -> 22.65 | pass=195 fail=0 skip=0 |
| `test_jev_calibrate_adaptive_shard3.sh` | 0, 220 s, 20.52 -> 29.44 | pass=146 fail=0 skip=0 | 0, 201 s, 22.65 -> 21.89 | pass=146 fail=0 skip=0 |

Every suite file exited 0 in both runs with no FAIL line; the longest file took 258 s (adaptive shard 1, run 1), under
the 600 s cap. The live suite's `skip=1` is its own recorded precondition SKIP (see below), not a pass. Head in every row:
`43eab24e23970bb581eecccbefe6e42d38a23a94`. The runner waited before each suite until the 1-minute load was below 25; the load after a suite was
sometimes higher (other processes on the host).

## Mutants

The adaptive suite carries 126 mutants. 16 are the round-5 reviewer's mutants (15 `mutant rv5-*` lines plus
`r1mutant rv5-r1-regex-dropped`): 13 keep the reviewer's target text verbatim, and 3 were re-anchored because the code
they target was replaced, each keeping its mutation (`rv5-out-cap-is-read-cap` in `2fc642a2`, whose dd text is gone;
`rv5-admission-ge` and `rv5-admission-no-elapsed` in `dc76cb07`, the nanosecond admission). 27 are new in round 6
(20 for findings F-A to F-J, 7 `r6c-*` for the S5 flake fix).
Each runs in the one shard that holds its cases: 43 in shard 1, 40 in shard 2, 43 in shard 3. In each committed-head
run the three shards together report all 126 KILLED, each once, and none SURVIVED. A mutant runs only the cases listed for it, one at a
time in source order, and stops at the first case that kills it. An unknown case id is a FAIL.

## The live suite

`test_jev_calibrate_live.sh` labels through the REAL main-LLM alias. This round forbids real model calls and network,
so the suite ran with `JEV_LIVE_ALIAS=r6-no-live-run`, an alias whose config directory does not exist. It stops at its
own recorded precondition (`SKIP precondition=alias_config_dir_absent`) before any call. That SKIP is not a PASS, and
the live behaviour is UNCONFIRMED in this round.

## Disclosures

- The production changes were written before their tests. RED was then taken by running the final test file against
  the `ff065862` scripts (`red_new_cases_vs_ff065862.log`).
- Three existing mutants were retargeted to the new code: `no-write-cap`, `call-dir-reused`,
  `rv5-out-cap-is-read-cap`. Some round-5 reviewer mutants run a shorter case list than before. Each list still
  holds a case that kills the mutant.
- To keep the adaptive suite under 600 s, the mutant runner stops at the first killing case, a failing case stops
  at its first failure during a mutant, A6 calls last `SL` s instead of `SL+1` s, C4 uses 4 windows instead of 6, the
  FG1/FG2 waits scale with `SL`, and the L3b label timeout is `6 + 4*SL` s.
- FG1 oracle race (found and fixed before the commit): the "never called the labeller" assertion could pass under the
  mutant `worker-no-stop-check`, because the EXIT trap kills the started call before the fake labeller writes its
  marker. The mutant survived one whole-suite run (`adaptive_full_pre_commit.log`) and 1 of 3 runs of FG1 alone.
  FG1 now also asserts, through a `setsid` shim, that no call was started. After the fix the mutant was killed 5 of 5.
- During one pre-commit run case A5 failed while the calibrator header was being edited. Run alone afterwards it
  passed 3 of 3. The cause is UNCONFIRMED (bash reads scripts incrementally).
- The reader check uses fixed deadlines (5 s for the first byte, 2 s for each later one). Under very heavy load it
  could refuse a good reader (rc 2, never a wrong result). This is owed work.
- A signal sent to the whole process group in the instant between forking a commit `mv` and that `mv` ignoring INT
  and TERM can still stop one rename. The run then reports COMMIT INCOMPLETE (rc 3, naming the signal). No test
  injects that instant. That residual is owed work (findings row 17).
- The suites ran at a 1-minute load between 18.95 and 29.82. Whether each shard stays under 600 s at a load
  far above 36 is UNCONFIRMED.
- S5 flake fix: seven existing mutants were re-anchored to the new budget text with the same mutation (the commit
  message of `dc76cb07` says six; seven is the count in its diff)
  (`budget-max-unchecked`, `budget-ignores-grace`, `fixed-ignores-grace`, `rv4-budget-uses-TO0`, `admission-one-grace`,
  `rv5-admission-ge`, `rv5-admission-no-elapsed`; the last two are round-5 reviewer mutants, so their literal text
  changed). `rv5-admission-ge` now lists S5c instead of `S5 A10`: with an exact clock only the fake clock can put a
  call exactly at the budget, and S5c kills it.
- Behaviour change: a timeout bound (timeout + 2 x grace) EQUAL to the run budget is now refused with exit 2, both for
  a fixed timeout and for the adaptive MIN and MAX. Before, it was accepted and the run labelled nothing or something
  depending on where a second boundary fell.
- Owed (findings row 23): the run clock is the wall clock, not a monotonic clock, so a clock step during a run shifts the
  measured elapsed time; and a call admitted at the very edge can end past the budget by the time between the admission
  check and the call's own start (milliseconds). No test injects either.
- The S5 experiment's gap figures come from one host on one day (45 calibrator runs). They show why the old clock
  failed; they are not a bound for other hosts.
- The shard split was made after the committed-head runs of `2fc642a2`, in a new commit; it is not a change of the
  production scripts. While adding the manifest rows, `run_full_suite.sh --verify-manifest` still reports 34 census
  files without a row. All 34 are also at `main` `a420d8c7` without a row and are not this vehicle's files (findings
  row 21, owed elsewhere).
