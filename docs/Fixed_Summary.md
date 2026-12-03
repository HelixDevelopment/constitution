# Fixed_Summary

**Revision:** 7
**Last modified:** 2026-12-03T22:42:32Z

Closed workable items (current_location = Fixed), regenerated from the SQLite single-source-of-truth (§11.4.53).

## Counts by Type × Status

| Type | Status | Count |
|---|---|---|
| Bug | Fixed (→ Fixed.md) | 16 |
| Bug | Obsolete (→ Fixed.md) | 1 |
| Feature | Implemented (→ Fixed.md) | 3 |
| Task | Completed (→ Fixed.md) | 17 |
| Task | Obsolete (→ Fixed.md) | 2 |
| **TOTAL** | | **39** |

## Items

| # | Level | Status | Type | Fixed-In Tag(s) | One-line description | Reproduction | Investigation |
|---|---|---|---|---|---|---|---|
| 1 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-023 — test_gate_env_overrides_guarded.sh reports 116 passed / 1 failed | UNSET | UNSET |
| 2 | Medium | Completed (→ Fixed.md) | Task | — | CON-083 — parse_mutation.py had no test; its full-suite excluded note named the wrong importer and a test that does not cover it | UNSET | UNSET |
| 3 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-084 — capture_fc_timer_triplet.sh checks the consumer pre-build file before refusing the stand-in-only override, so test (H15) fails in a standalone clone | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 4 | medium | Fixed (→ Fixed.md) | Bug | — | CON-116 — review_record_genuine.sh used a bash array while sourced by /bin/sh tests (dash syntax error) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 5 | medium | Fixed (→ Fixed.md) | Bug | — | CON-117 — multitrack ruler suite discovered zero tests on a standalone canon, and leaked RED_MODE=0 into redpin's children | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 6 | medium | Fixed (→ Fixed.md) | Bug | — | CON-118 — persistent-launch test read a present systemd user bus as absent under a clean environment and exited 2 | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 7 | medium | Fixed (→ Fixed.md) | Bug | — | CON-120 — select_sample.py lost the retroactive_state tri-state (unparseable history) when f77a7851 replaced the file from a held snapshot | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 8 | medium | Fixed (→ Fixed.md) | Bug | — | CON-121 — env-read census reported cm_github_issues_source_anchor_wired.sh:334 eval as UNCOVERED since 090e8062 | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 9 | high | Fixed (→ Fixed.md) | Bug | — | CON-122 — skill-activation liveness probe read a live session as dead under pipefail, so a skill another session held could be stripped | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 10 | medium | Fixed (→ Fixed.md) | Bug | — | CON-144 — Env-read gate CM-GATE-ENV-READS-ALLOWLISTED fails on main: BLK read-before-assign in the PR-delivery and release-gate anchor-wired gates | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 11 | High | Fixed (→ Fixed.md) | Bug | — | CON-146 — custody_sweep.py: stash patch from git stash show -p is garbled on git 2.53.0, so every stash land is refused | reproduced-live — REPRODUCED | root-cause-found-with-evidence |
| 12 | Low | Completed (→ Fixed.md) | Task | — | CON-159 — CON-158 census wording overstates coverage: every decision point matched by the closed operator list, not every decision point | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 13 | Low | Completed (→ Fixed.md) | Task | — | CON-160 — EP2V does not pin stash_index_unpatched True vs None and no fixture makes git fail (reviewer mutants Y12, Y14 survive) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 14 | Low | Completed (→ Fixed.md) | Task | — | CON-161 — host_report probe_thread_headroom arithmetic and thr-is-None guard have no canon-runnable test (reviewer mutants Y4, Y5, Y6 survive) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 15 | Low | Completed (→ Fixed.md) | Task | — | CON-162 — fsfix6 review nits: census timeout kill misses timeout's process groups, ledger KILLED-key staleness, porcelain git diff in stash_index_unpatched, vehicle items left Queued | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 16 | Low | Obsolete (→ Fixed.md) | Task | — | CON-172 — Operator question: should the codegraph_safe.sh writer default (fkidx1,resolve1) follow the CON-147 Option A runner default (fkidx1,resolve1,resolve2)? (review I6-2) | UNSET | UNSET |
| 17 | Low | Completed (→ Fixed.md) | Task | — | CON-213 — Link CON-172 to CON-211 (same review question I6-2) and close CON-172 once the operator decision record is confirmed (cg117 review M1) | UNSET | UNSET |
| 18 | Low | Fixed (→ Fixed.md) | Bug | — | CON-216 — CON-161 follow-up: pin reason=unmeasured when FC_GUARD_THREADS is unset and ps fails (reviewer mutant RD survives) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 19 | Low | Completed (→ Fixed.md) | Task | — | CON-217 — CON-162 follow-up: pin the section 11.4.263 refusal of kill_session for sid 0, 1, negative and non-int (reviewer mutant RG survives) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 20 | Low | Completed (→ Fixed.md) | Task | — | CON-218 — CON-162 follow-up: test the STALE-on-KILLED wiring in main() of the decision-mutant census (reviewer mutant RI survives) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 21 | Low | Completed (→ Fixed.md) | Task | — | CON-219 — CON-159 follow-up: the census wording guard only matches the three historical phrases (reviewer mutant RH survives) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 22 | Low | Completed (→ Fixed.md) | Task | — | CON-220 — CON-162 follow-up: decide whether a ledger key whose mutant is KILLED-TIMEOUT is flagged STALE | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 23 | Low | Completed (→ Fixed.md) | Task | — | CON-236 — Full-suite mutation harness runs a duplicate mutant id twice instead of refusing it | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 24 | Low | Obsolete (→ Fixed.md) | Task | — | CON-243 — CON-222 follow-up: run_all.sh counts the new exit 77 of the helper test as FAIL and has no tier awareness for the heavy L29 test | UNSET | UNSET |
| 25 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-255 — fc_timer_run keeps a caller's ignored INT/QUIT only for the 'SIGINT' trap -p spelling; posix mode prints 'INT' (review R2-F1) | UNSET | UNSET |
| 26 | Medium | Completed (→ Fixed.md) | Task | — | CON-256 — store tier: no case kills reviewer mutant RVM-B (ledger_path dropped from _store_tier's paths) (review R2-F2) | UNSET | UNSET |
| 27 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-257 — review_record suites that skip proof legs print NOTE SKIPPED and exit 0, read as PASS (review R2-F3) | UNSET | UNSET |
| 28 | Low | Completed (→ Fixed.md) | Task | — | CON-258 — fc_timer mutation FTM-3 is killed by the SigIgn check only on bash 5.2: record it (review R2-F4) | UNSET | UNSET |
| 29 | Low | Completed (→ Fixed.md) | Task | — | CON-259 — sweep red test: no HUP/INT exit case, no N_ROWS != N_TODO refusal case; two suites missing from SUITES (review R2-F5) | UNSET | UNSET |
| 30 | Low | Completed (→ Fixed.md) | Task | — | CON-260 — dispatch stamp: reviewer mutant DSM-B (policy precedence swapped) survives all five suites (review R2-F6) | UNSET | UNSET |
| 31 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-514 — render_release_entry.py retest verdict vocabulary (PASS-FULL, PARTIAL-TOPOLOGY, FAIL, NOT RUN) differs from run_full_suite.sh's, so a true result can only be written as a wrong word (rehearsal B-M1) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 32 | High | Fixed (→ Fixed.md) | Bug | — | CON-515 — tag_and_release.sh gitea leg passes no --token-var, so the m3w token is sent to whatever https host a gitea spec names (codeberg included) (rehearsal B-M2) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 33 | Medium | Obsolete (→ Fixed.md) | Bug | — | CON-549 — run_all.sh counts rc 77 (SKIP) as FAIL while run_full_suite.sh reports SKIP (lander item C-2) | none — UNREPRODUCED | not-started |
| 34 | High | Implemented (→ Fixed.md) | Feature | — | CON-612 — Convergence program: pre-build and every later delivery step converge in about one run; delivery cycle of 2 to 3 days per deployment | UNSET | UNSET |
| 35 | Medium | Implemented (→ Fixed.md) | Feature | — | CON-613 — Real-time pull-request and Issue event watch across every supported forge | UNSET | UNSET |
| 36 | Medium | Implemented (→ Fixed.md) | Feature | — | CON-614 — Toolkit aliases as one system: cluster of Claude Toolkit aliases, Kimi Code and llmctl integration, and honest alias labels | UNSET | UNSET |
| 37 | — | Completed (→ Fixed.md) | Task | — | CON-630 — Record the duplicate badge tool in the discovery-channel ledger from the verifier seam | UNSET | UNSET |
| 38 | — | Fixed (→ Fixed.md) | Bug | — | CON-631 — env-read census is still red for two gates after CON-121 was fixed | UNSET | UNSET |
| 39 | — | Completed (→ Fixed.md) | Task | — | CON-633 — Agent-label switch: the two guide updates lost in the reset are owed (11.4.18 doc sync) | UNSET | UNSET |
