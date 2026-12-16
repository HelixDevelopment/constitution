# Round 7 evidence (fixer, review round 2 of a fresh 5-round budget)

Code head under test: `52710a542107aea1ee0d927df5d1cff8d0f1a607` (code commit `28a9408c` plus the test fix `52710a54`; the scripts did not change between them). Local username redacted as `<U>`.

Files: `run1_*.log`, `run2_*.log` (13 suite files twice; the adaptive suite in 3 shards), `runs.tsv` (run, test, rc, seconds, load before/after, summary, head), `RED_new_cases_vs_round6_scripts.log` (new cases against the round-6 scripts: R1 empty id, R2 tick 1, RP2, FC1 x2 fail), `RED_r1_old_filter_misses_8_of_10.txt` (the round-6 filter on the 10 bypass forms: 8 not refused), `superseded_28a9408c/` (first full run, see below).

Result (this head): all 13 files rc 0 in both runs; adaptive shards pass=185 / 243 / 151, fail=0; 146 mutants KILLED, 0 SURVIVED in each run (sum over the 3 shards).

Deviations, stated honestly:
- The first full run (`superseded_28a9408c/`) had 3 survivors, all defects of MY new mutants, not of the scripts: `rv6r-reset-failure-silent` was equivalent (my replacement text still ran the warning); `rv7-mypgid-eight-digits` could not reach the checked line (fixed: MG1e now feeds 8 digits through the ps fallback); `rv6r-mypgid-six-digits-mg1a` was killed by MG1a in one run and survived in the other (its kill depends on the host shell's group having 7 digits), so it is NOT adopted; `rv7-mypgid-stat-six-digits` is the host-independent form. That is 9 of the 10 reviewer mutants adopted by name plus this host-dependent one replaced.
- I edited comments in `jev-calibrate.sh` while a shard-1 development run was executing (the round-6 finding 18 hazard). That run passed, and the evidence runs were started after the commit.
- Test count of cases: R2 and the 7-digit tick in it, RP2, FC1, PF1a, MV2, MG1e are new. R1's own-group-empty expectation changed to `none PGFILE-LEFT`.
- M-E is equivalent (no kill). Optional S5 (`mv -T` probe) was NOT done.
- Count corrections forward (never amended): commit dc76cb07 said 6 re-anchored logs, its README says 7; commit 2fc642a2 said "verbatim" for logs of which 13 are verbatim and 3 re-anchored.
- The R1 text filter is a best-effort tripwire; a command built from plain variables with no `${` is not refused (stated in the test); containment is the PID namespace. No live containment demo was run.
- P1 (pre-existing CRITICAL shadow-first promotion defect) is recorded, not fixed: `docs/findings/jev_calibration_owed_2026-12-16.md`.
