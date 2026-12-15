# Review round 5 evidence (2026-12-15)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-15 |
| Last modified | 2026-12-15 |
| Branch | `vehicle/jev-calib-adaptive` |
| Code commit under test | `687a15a2682a5dba217c30a232792783d53dd865` |
| Parent of that commit | `4b37d07c429cfd45ab8193d0790acfd9136b6801` (the round-4 review target) |
| Class | UNIT / GATE-LOGIC (§11.4.289(C)(2)): every labeller is a local fake. Nothing here is evidence that a real model labels well. |

The local username is shown as `<U>` in every log. The logs were rewritten from the real home path: the real name
occurred 8 times before the rewrite and 0 times after it. A fabricated needle also returned 0, as a negative control.
A secret-pattern scan of this directory returned 0 hits; the same scan returned 1 hit on a copy with a planted canary
line. `SHA256SUMS` covers every other file in this directory.

## Files

| File | What it is |
| --- | --- |
| `red_new_cases_vs_4b37d07c.log` | RED: the round-5 new and changed cases of `tests/jev/test_jev_calibrate_adaptive.sh` (final test file) run against the scripts of `4b37d07c` (`JEV_ADAPTIVE_SRC`, mutants off). |
| `red_m2_pre_fix.log` | RED for case `M2` against the round-5 intermediate code, before the per-call fresh-directory fix (the defect only exists in round-5 code). |
| `green_m2_post_fix.log` | GREEN for case `M2` after that fix, before the commit. |
| `red_contract_old_schema_doc.log` | RED: `tests/jev/test_jev_calibration_contract.sh` with the round-5 scripts and tests but `docs/jev` from `4b37d07c`: the schema document does not name `latency_censoring` and `reason`. |
| `adaptive_full_pre_commit.log` | The whole adaptive suite with 82 mutants on the working tree before the `M2` fix (350 pass, 0 fail, 82 KILLED). Superseded by the committed-head runs; kept for the runtime figure. |
| `run1_<suite>.log`, `run2_<suite>.log` | The 11 calibration suites, each run twice on the committed head `687a15a2`, one at a time, `nice -n 10`, `timeout 600`, load recorded before and after. |
| `runs.tsv` | One row per suite run: rc, wall seconds, 1-minute load before and after, the suite's own summary line, the head. |

## RED (before the fix)

| Log | Result | What failed |
| --- | --- | --- |
| `red_new_cases_vs_4b37d07c.log` | pass=60 fail=23, rc 1, 37 s | A8 (6 rows not attempted, 7 expected); S5 x5 (budget refusal ignored 2 x grace); W1 a, b, c, d, f, g (rc 1 instead of 3); W1 e (rc 2, no "internal error"); W1 a, e (something written or left behind); R1 (group ids 12345678901 and 4194305 signalled; a signal sent while the run's own group was unknown); A10 x3 (admission used the first timeout, not the grown one); O1 (a 3 MiB reply was not cut at the write cap) |
| `red_m2_pre_fix.log` | pass=1 fail=3 | case M2: rc 3, `mkfifo: ... call/0/pipe: File exists` when two question types reuse call index 0 |
| `red_contract_old_schema_doc.log` | pass=48 fail=2 | P1: the producer writes `latency_censoring` and `reason`, the schema document names neither |

Cases X1, L3b, M2, C3 and C5 pass on the `4b37d07c` scripts. Their RED evidence is the named mutants they kill. For
M2, the RED evidence is also `red_m2_pre_fix.log`.

## GREEN (committed head `687a15a2`, two runs)

| Suite | Run 1 | Run 2 | Wall run 1 / run 2 |
| --- | --- | --- | --- |
| test_calibration_math | 42/0 | 42/0 | 37 s / 38 s |
| test_calibrate_per_endpoint | 15/0 | 15/0 | 17 s / 17 s |
| test_jev_calibrate_gate_rows | 9/0 | 9/0 | 6 s / 6 s |
| test_jev_calibrate_live | skip=1 | skip=1 | 0 s / 0 s |
| test_jev_calibrate_samples | 22/0 | 22/0 | 17 s / 18 s |
| test_jev_calibrate_schedule | 42/0 | 42/0 | 38 s / 38 s |
| test_jev_calibrate_skeleton | 12/0 | 12/0 | 2 s / 2 s |
| test_jev_calibration_contract | 50/0 | 50/0 | 34 s / 34 s |
| test_jev_calibration_safety | 25/0 | 25/0 | 55 s / 56 s |
| test_pi_gate_calibration_sample | 23/0 | 23/0 | 4 s / 5 s |
| test_jev_calibrate_adaptive | 354/0, 83 mutants KILLED | 354/0, 83 mutants KILLED | 466 s / 472 s |

Every run exited 0 and every suite stayed under 600 s. The 1-minute load was between 3.84 and 7.02 during these runs.
Whether the adaptive suite stays under 600 s at the higher loads seen in earlier rounds is UNCONFIRMED.

## The live suite

`test_jev_calibrate_live.sh` labels through the REAL main-LLM alias. This round forbids real model calls and network,
so it was run with `JEV_LIVE_ALIAS=r5-no-live-run`, an alias whose config directory does not exist. The suite stops at
its own recorded precondition (`SKIP precondition=alias_config_dir_absent`) before any call. That SKIP is not a PASS,
and the live behaviour is UNCONFIRMED in this round.
