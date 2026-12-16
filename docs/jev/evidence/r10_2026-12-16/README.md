# Round 10 evidence (review round 5, the last round of the budget; structural)

Code head under test: `35270d33` (scripts unchanged since `14c8cdbe`; tests last changed in `35270d33`). Base of the previous round: `2a2d742a`.
Both full runs below were made on this head in the worktree, one file at a time, `nice -n 10`, load gate < 25, 600 s cap per file.

## Result: two full runs, identical (runs.tsv)
13 suite files (the adaptive suite as 3 shards), run 1 and run 2: every file rc 0, identical pass counts in both runs:
per_endpoint 15, calibration_math 42, gate_rows 9, live 0 (1 skip: nonexistent alias, no real CLI called), samples 22, schedule 426,
skeleton 12, calibration_contract 50, calibration_safety 25, pi_gate_calibration_sample 23, adaptive shard1 185, shard2 248, shard3 267. Fail 0 everywhere.
The "KILLED" lines count 192 in both runs; schedule-suite verdict lines are byte-identical between runs (timing figures masked).

## Classes (F1-F5, F7), each with a table, control needles and a mutant
1. **Signal x path (F1).** N6b in the adaptive suite: INT/TERM first signal x none/INT/TERM second signal = 6 cases (INT:, TERM:, INT:TERM, TERM:INT, INT:INT, TERM:TERM).
   Control needles: a plain `sleep 30 &` shows SIGINT set in `SigIgn` (the F1 root cause: an async job of a non-interactive shell ignores INT, so the old test sent a no-op);
   every case asserts the launched calibrator has the INT bit CLEAR (python launcher resets SIGINT then execs, same pid). Mutants `rv10-exit-trap-ignores-term-only`, `rv10-exit-trap-ignores-int-only`, `rv9-rvR-exit-trap-no-shield` all KILLED.
2. **Input x malformation x path (F2, F3, F4).** T5m in the schedule suite: 3 inputs (cpu PSI, memory PSI, loadavg) x 5 malformations (missing, empty, garbage, non-numeric, directory) x 3 paths (quiet, busy-skip, forced) = 45 cases + 3 golden-false (valid inputs on each path).
   Expected: cpu/load unreadable -> one note on stdout, one `warn` in the log, run continues; memory unreadable -> calibrator NOT run on any path, log `skip ... reason=fail-closed-memory-ceiling`, exit 0.
   Control needles: positive and negative needle per table plus an arithmetic assertion that the table has 45 + 3 rows. 10 mutants (note-only-on-quiet-path, note-call-removed, numeric-check-off, mem-fail-open, mem-refusal-only-when-quiet, mem-refusal-overridden-by-starvation, mem-refusal-skipped-on-forced-window, cpu-note-dropped, load-note-dropped, stderr-not-silenced), all KILLED.
3. **Warning emitters (F5).** T9 census of the scheduler's 6 emitter lines with positive and negative needles; reset-warning golden-false (no warning on success), positive control (state dir made unwritable; skipped for root) and the always-warn mutant KILLED.
   Calibrator emitters (scratch dir, staged copy, prune) keep their existing failure, golden-false and mutant cases from earlier rounds (re-run, green).
4. **F7**: `psi_avg10` has `2>/dev/null` (mutant `stderr-not-silenced`). **Mutant self-checks**: every inline mutant now goes through `mutate_or_fail` (exactly one occurrence required, `bash -n` of the mutant, otherwise a loud MUTANT-SETUP-ERROR failure).

## Policy implemented (operator decision 2026-12-16)
Memory PSI unreadable/empty/non-numeric: the scheduler fails CLOSED on every path, including the forced starvation-bound path: it logs `skip kind=... reason=fail-closed-memory-ceiling`, prints a "fail closed" line and exits 0. cpu PSI or loadavg unreadable: logged, run continues. See `docs/findings/jev_scheduler_unreadable_psi_policy.md`, `troubleshooting.md`, `user-manual.md`. P1 (11.4.285 promotion rule) is untouched and still owed.

## RED honesty (RED_*.log, run against the round-9 scripts `2a2d742a` with the new tests)
- Schedule matrix: pass=329 fail=97. Only part of the 97 are behavioural REDs; at least 10 are MUTANT-SETUP-ERROR (the old scripts lack the mutant targets) and more are cascades of the same. I did not separate every one; do not read 97 as 97 behavioural REDs.
- N6b matrix vs old scripts: pass=37 fail=0, NOT RED: the calibrator is unchanged this round. The test is proven by mutants, not by a RED. 
- SURVIVOR_*: f1 (old N6b, mutant) and f5 (old tests, always-warn) survive on the OLD tests (fail=0) as the review said. s1/s2/s3 show fail=1 each, but only the old test's own text-coupled "target text not found" check, which is not proof that the old tests were behaviourally blind; they show the text-coupling the review flagged.

## Open operator questions
- Unit exit code when memory PSI is unreadable: chosen 0 (the existing skip convention) so a kernel without PSI does not put the unit in failed state; exit 2 would make it visibly fail. Not decided by the operator.
- The memory refusal is NOT counted in `busy_skips`: the starvation bound counts busy skips only; documented in the policy doc. 
- The N6b "still cleaning up" control is timing-dependent.

## Disclosures: my own mistakes this round
1. Wrong mutant target text after the scheduler refactor; the new loud MUTANT-SETUP-ERROR caught 4, and three older scheduler mutants broke and were retargeted.
2. A first mutant run without `JEV_ADAPTIVE_CASES` ran every case and hit the 120 s limit; I stopped my own job.
3. The first r10 full run failed `test_jev_calibration_safety` (6 fails): its fixture used `/dev/null` PSI, which now fails closed. Fixed in `35270d33` (fixture models a quiet host with readable files). That was a regression I introduced and the full run found it, not the review.
4. The second full run failed 2 cases in each of shard 2 and shard 3 (FF1i, FC1 INT: rc 0 instead of 130, "commit was completed first" missing) because I started the runner as an async job of a non-interactive shell: SIGINT ignored on entry, the same class as F1. The same cases pass in the foreground and passed in an earlier partial run. The runner now resets SIGINT per file; both failed-launch runs are kept in `failed_launch_run/` (not part of the verdict). Honest note: that earlier partial run passed with the same launch style, so the exact trigger is not fully pinned; I only know the INT ignore state matters.
5. The runs were made in the worktree at the final head, not on a separate detached checkout.
6. I started several waiters whose own command line matched their `pgrep -f` pattern (never ending); I killed those (mine) by pid.
7. A generated RED log initially carried the local username; sanitised, and a stale README hash line was left in the r8/r9 SHA256SUMS; both fixed below.

## Sanitisation (F6)
The username is replaced by `<U>` in r8 (4 files), r9 (7 files) and the r10 logs. `scan_username.sh <dir>`: positive needle (name in a scratch file) must be 1, negative needle (fabricated token) must be 0, then reports files carrying the name; result for the whole `docs/jev/evidence` tree is recorded in `scan_result.txt`. The r8/r9 file hashes changed through sanitisation; their `SHA256SUMS` were regenerated.
