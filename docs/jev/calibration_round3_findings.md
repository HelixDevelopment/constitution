# Calibration review round 3: owed items

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-15 |
| Last modified | 2026-12-15 |
| Status | active |
| Scope | `scripts/jev/jev-calibrate.sh`, `scripts/jev/jev-calibrate-schedule.sh`, `tests/jev/test_jev_calibrate_adaptive.sh` |

Items found during review round 3 of the adaptive calibration work that were not fixed in that round. None has a
tracker id yet: each is recorded as `UNFILED - owed` and must be filed through the workable-items engine (never by a
hand-minted id) before it can be worked (§11.4.197, §11.4.302).

| # | Item | State | Evidence or reason |
| --- | --- | --- | --- |
| 1 | `samples_watermark_ts` unit mismatch (milliseconds against seconds) between the value the calibrator records and the sample `ts` the trigger compares with | UNFILED - owed | Named by the round-2 review. Not re-measured in round 3: the exact producer and consumer lines are UNCONFIRMED here. |
| 2 | `bootstrap.stamp` can go stale (a second bootstrap run with changed inputs may read an old stamp as current) | UNFILED - owed | Named by the round-2 review. Not re-measured in round 3. |
| 3 | S6: `cmd_failed` carries no closed-set cause class (quota, auth, missing tool, killed). Optional nit; no labeller text may ever be logged to make it | UNFILED - owed | Not done in round 3 (the brief marked it optional). |
| 4 | The `pgid > 1` and "not my own group" guards in `reap_group` have static evidence only: no mutation removes them, because a mutant without the guard could signal process group 1 or the test's own group (§11.4.263) | UNFILED - owed | A safe test needs a fake `kill` on `PATH` that records its arguments instead of signalling; not built in round 3. |
| 5 | Residual race: the call's process-group id is read from a pid file after the group leader may already have exited. If the kernel reused that id for a new group before the reap, the reap would signal the wrong group | UNFILED - owed (accepted residual) | Measured `pid_max = 4194304` on this host; the window is the time between the leader's exit and the reap (milliseconds). Not reproduced. |
| 6 | The round-2 commit `4a158d78` keeps its `wip(recovery)` subject | UNFILED - owed (cannot be fixed) | That commit is already on `github/vehicle/jev-calib-adaptive`. Replacing its message would rewrite pushed history (§11.4.113 forbids). The round-3 commit message records what it contains instead. |
| 7 | Before round 3 the test's labeller fakes named `"$T/..."` but `T` was not exported, so those paths pointed at `/...`: the `squeeze` fake never tightened memory and `leak.pid` / `hold.pid` were never written | Fixed in round 3 | `fake()` now writes `T` into each script. Whether H2 and L3 ever passed before is UNCONFIRMED: round 2 was a static review and the suite was not run at `4a158d78`. |
| 8 | The per-fake call counters (`calls.<fake>`) were never reset between cases, so a case that asserts "no call" counted the earlier cases' calls; H1, H3 and U failed on the round-3 code for that reason alone | Fixed in round 3 | First GREEN run of round 3: `H1 ... expected [0] got [68]`, `H3 ... got [71]`, `U ... got [14]` (`green0_adaptive_nomut.log`). `begin()` now truncates every counter. |
| 9 | Code defect: when a run-wide stop (labeller down, or host refused) skipped a later question type, that type reported `not_attempted: 0` instead of all its rows (the loop index was set to the row count) | Fixed in round 3 | `U the second type is unavailable and fully not_attempted (expected [true 4] got [true 0])` in `green1_adaptive_nomut.log`; new case H4 covers the host-refusal member; mutants `skipped-type-attempted-0` and `refused-type-attempted-0`. |
| 10 | jq 1.8.1 keeps a stored number literal as written (`1.0000`), so a test that compares the agreement as a string fails although the value is 1 | Fixed in round 3 (test side) | E1 and E10 now compare `agreement + 0`. |
| 11 | Author mutant `hard-mem-overridable` was a no-op (it inserted a second `hard=0`), so it could never be killed | Fixed in round 3 | It now flips `then hard=1; fi` to `then hard=0; fi`. Seen as SURVIVED in `green2_adaptive_full.log`. |
| 12 | Author mutant `label-unmapped` named only case E1, which uses the labels `true`/`false`; no selected case sent the label `yes` or `no` on a true/false question, so it survived | Fixed in round 3 | Its case list is now `E1 E10` (E10 sends the label `no`). Seen as SURVIVED in `green2_adaptive_full.log`. |
| 13 | Runtime of `test_jev_calibrate_adaptive.sh` with its mutants is close to `run_all.sh`'s 600 s per-test cap on a loaded host | UNFILED - owed if a measured run exceeds 600 s | Measured 576 s at load about 40 to 54 (`runs.tsv`). See the round-3 runtime table. |
