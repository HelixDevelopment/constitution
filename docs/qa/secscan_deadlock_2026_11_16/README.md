# CON-423 evidence: exact-match pass deadlock in history_secret_scan.sh (2026-11-16)

Evidence class: gate-logic, host-only, hermetic (§11.4.289): fake gitleaks, local
repositories, real git and python3. PROVISIONAL (§11.4.290). Reasoning effort of
the producing agent: UNKNOWN.

| File | What it shows |
| --- | --- |
| `red_deadlock_test_on_prefix.txt` | RED: the deadlock suite **as it stood when the RED ran, 16 cases**, against the unfixed script (sha256 e03c80988748a0cd...), `HSS_DL_TIMEOUT=60`: **4 of 16 cases pass**, so 12 fail. Case 1 is the case that proves the deadlock: it fails with rc 124 after the gitleaks stage reported "control OK" |
| `red_wchan_prefix.txt` | RED, root cause: after 25 s the python3 matcher and `git cat-file --batch` both wait in `anon_pipe_write`; the script is still running |
| `green_wchan_fixed.txt` | decisive experiment: the same probe on the fixed script; the run ends before 25 s and prints the exact-match result |
| `history_secret_scan_deadlock_run{1,2}.txt` | GREEN: **17 of 17 cases**, two runs |
| `history_secret_scan_run{1,2}.txt` | the existing 45-case suite still passes, two runs |
| `history_secret_scan_deadlock_mutations_run{1,2}.txt` | 14 own paired mutants killed (DM1 re-introduces the deadlock), control passes, two runs |
| `hash_compare.txt` | sha256 of run 1 and run 2 of each suite: identical |
| `existing_hm_mutants.txt` | the 21 existing history-script mutants of `test_security_scripts_mutations.sh` on the fixed script |
| `class_census.md` | §11.4.276(C) census of the same deadlock class in `scripts/` |
| `wchan_probe.sh.txt` | the probe used for the two wchan files (stored as text, not a tracked script). The stored copy adds the git-env scrub line after `set -uo pipefail` (required by the git-env census); the runs above used the copy without it, in a shell with no GIT_* variable set |

## The RED/GREEN pair (§11.4.292(E))

Same suite, same target, same symptom, one command, two artifact states:

| | Suite case count when run | Script artifact | Result |
| --- | --- | --- | --- |
| RED | **16** | the unfixed script, sha256 `e03c80988748a0cd...` | 4 of 16 pass; case 1 fails rc 124 (the deadlock) |
| GREEN | **17** | the fixed script | 17 of 17 pass, two runs, identical sha256 (`history_secret_scan_deadlock_run1.txt`, `run2.txt`) |

Case 17 was **added after the RED run**, so the RED never exercised it: the two
runs did not run the same number of cases, and the pass counts above are not a
straight 4-versus-17 comparison. The RED's verdict rests on case 1, the case that
proves the deadlock. The first GREEN run had 16 cases and is not kept; the kept
run-1 file was recorded after case 17 was added.
