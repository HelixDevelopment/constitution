# Fixed_Summary

**Revision:** 6
**Last modified:** 2026-12-09T14:19:57Z

Closed workable items (current_location = Fixed), regenerated from the SQLite single-source-of-truth (§11.4.53).

## Counts by Type × Status

| Type | Status | Count |
|---|---|---|
| Bug | Fixed (→ Fixed.md) | 58 |
| Bug | Obsolete (→ Fixed.md) | 2 |
| Feature | Implemented (→ Fixed.md) | 4 |
| Task | Completed (→ Fixed.md) | 44 |
| Task | Obsolete (→ Fixed.md) | 7 |
| **TOTAL** | | **115** |

## Items

| # | Level | Status | Type | Fixed-In Tag(s) | One-line description | Reproduction | Investigation |
|---|---|---|---|---|---|---|---|
| 1 | Low | Completed (→ Fixed.md) | Task | — | CON-008 — killpg N-2: gitlink with no recorded name falls to the HEAD rule (documented limit) | UNSET | UNSET |
| 2 | Low | Completed (→ Fixed.md) | Task | — | CON-009 — atm1220 surviving reviewer mutants A, C, G, H, I (baseline_replay trusted parent) | UNSET | UNSET |
| 3 | Low | Completed (→ Fixed.md) | Task | — | CON-011 — atm1220 N8: census SH_EXEMPT row trusts $BASH without proving it | UNSET | UNSET |
| 4 | Low | Completed (→ Fixed.md) | Task | — | CON-018 — codegraph_guard.sh misses a variable subcommand (codegraph "$OP" \|\| true) F-CG3 | UNSET | UNSET |
| 5 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-020 — label-sync wrapper F-LS5: a USR1 before traps are installed kills the wrapper (pre-existing) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 6 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-023 — test_gate_env_overrides_guarded.sh reports 116 passed / 1 failed | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 7 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-035 — env-census BASH misses: line continuation after a builtin, quote-spliced name, string-literal false positives | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 8 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-037 — replica_for lacks a symlink-write guard — replica_for can write through a symlink at the replica path. | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 9 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-038 — ownership wave 1 M1: rollback preflight does not check the ledger dir is writable | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 10 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-041 — ownership wave 1 M4: preflight may create an empty .constitution dir before refusal | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 11 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-044 — the '# basis:' line is not enforced by cm_oracle_strategy_named_and_independent.sh | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 12 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-046 — auto-commit tooling downgraded the Containers submodule pin (724d818); restored in 84084a2 | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 13 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-054 — five default-tier multitrack guard tests build their RED artifact from 'git show HEAD:' and fail on main | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 14 | Low | Fixed (→ Fixed.md) | Bug | — | CON-066 — Env census does not report double-quoted jq dump programs (jq -n "env \| keys", jq -n "\$ENV") | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 15 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-071 — multitrack_sessions.sh: 'shift 2>/dev/null \|\| true' is fatal under dash on an empty argument list, so the no-argument call prints nothing | reproduced-live — REPRODUCED | root-cause-found-with-evidence |
| 16 | Low | Completed (→ Fixed.md) | Task | — | CON-078 — CARRIER_IMMUNE comment overclaims: its worker half is an equivalent mutant on this path (review R2-8, nit) | UNSET | UNSET |
| 17 | Medium | Completed (→ Fixed.md) | Task | — | CON-083 — parse_mutation.py had no test; its full-suite excluded note named the wrong importer and a test that does not cover it | UNSET | UNSET |
| 18 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-084 — capture_fc_timer_triplet.sh checks the consumer pre-build file before refusing the stand-in-only override, so test (H15) fails in a standalone clone | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 19 | Medium | Completed (→ Fixed.md) | Task | — | CON-092 — Fastcycle consumer-data guard: skip per section, not the whole test (review F3) | UNSET | UNSET |
| 20 | Medium | Completed (→ Fixed.md) | Task | — | CON-093 — Nine more fastcycle tests fail on canon alone for missing consumer data, not converted (review F13) | UNSET | UNSET |
| 21 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-096 — Two multitrack RED tests pinned to history fail when their dependency is present (review F12) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 22 | Low | Completed (→ Fixed.md) | Task | — | CON-097 — 62 fastcycle tests hard-code $ROOT/constitution/, so they run only when the canon directory is named constitution (inventory class A) | UNSET | UNSET |
| 23 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-099 — Eleven fastcycle tests show behaviour mismatches that need a root cause (inventory class C) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 24 | Low | Fixed (→ Fixed.md) | Bug | — | CON-100 — test_host_attribute_red.sh fails btrfs_binary_unavailable when the tool is absent (reported, not reproduced) (inventory class D) | reproduced-live — REPRODUCED | root-cause-found-with-evidence |
| 25 | Low | Completed (→ Fixed.md) | Task | — | CON-104 — test_multitrack_sessions_balance_autoselect.sh: align with siblings (mock override, honest SKIP) (review R2-4) | UNSET | UNSET |
| 26 | Low | Completed (→ Fixed.md) | Task | — | CON-111 — ownership wave 2 FU (round 4): extensions FAQ item 10 still says the /constitution command is planned, not landed | UNSET | UNSET |
| 27 | medium | Fixed (→ Fixed.md) | Bug | — | CON-116 — review_record_genuine.sh used a bash array while sourced by /bin/sh tests (dash syntax error) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 28 | medium | Fixed (→ Fixed.md) | Bug | — | CON-117 — multitrack ruler suite discovered zero tests on a standalone canon, and leaked RED_MODE=0 into redpin's children | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 29 | medium | Fixed (→ Fixed.md) | Bug | — | CON-118 — persistent-launch test read a present systemd user bus as absent under a clean environment and exited 2 | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 30 | low | Fixed (→ Fixed.md) | Bug | — | CON-119 — fc_supervisor_unit spy socket bound a full path and failed with AF_UNIX path too long under a deep TMPDIR | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 31 | medium | Fixed (→ Fixed.md) | Bug | — | CON-120 — select_sample.py lost the retroactive_state tri-state (unparseable history) when f77a7851 replaced the file from a held snapshot | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 32 | medium | Fixed (→ Fixed.md) | Bug | — | CON-121 — env-read census reported cm_github_issues_source_anchor_wired.sh:334 eval as UNCOVERED since 090e8062 | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 33 | high | Fixed (→ Fixed.md) | Bug | — | CON-122 — skill-activation liveness probe read a live session as dead under pipefail, so a skill another session held could be stripped | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 34 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-127 — test_round8_git_env CM-2/CM-3 fail: fixture copy lacks .gitignore, hook leaves scripts/deps_manifest/__pycache__ untracked | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 35 | medium | Fixed (→ Fixed.md) | Bug | — | CON-128 — multitrack supervisor watch left its sleep child running after SIGTERM, and its wiring test checked orphans by the parent pid only | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 36 | low | Fixed (→ Fixed.md) | Bug | — | CON-129 — test_reopen_rate_red.sh needle #2 needed the sqlite3 CLI and the vendored DB path, so it failed (rc 1) in a clean environment while calling it a SKIP | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 37 | medium | Fixed (→ Fixed.md) | Bug | — | CON-144 — Env-read gate CM-GATE-ENV-READS-ALLOWLISTED fails on main: BLK read-before-assign in the PR-delivery and release-gate anchor-wired gates | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 38 | High | Fixed (→ Fixed.md) | Bug | — | CON-146 — custody_sweep.py: stash patch from git stash show -p is garbled on git 2.53.0, so every stash land is refused | reproduced-live — REPRODUCED | root-cause-found-with-evidence |
| 39 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-147 — host_guard.sh: live thread limit unreadable under dash (ulimit -u), so every shard plan is clamped to N=1 | reproduced-live — REPRODUCED | root-cause-found-with-evidence |
| 40 | Low | Fixed (→ Fixed.md) | Bug | — | CON-149 — test_fc_common_run_gate_reaped_r6: dash echo turns the literal backslash-n into a newline | reproduced-live — REPRODUCED | root-cause-found-with-evidence |
| 41 | Low | Completed (→ Fixed.md) | Task | — | CON-159 — CON-158 census wording overstates coverage: every decision point matched by the closed operator list, not every decision point | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 42 | Low | Completed (→ Fixed.md) | Task | — | CON-160 — EP2V does not pin stash_index_unpatched True vs None and no fixture makes git fail (reviewer mutants Y12, Y14 survive) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 43 | Low | Completed (→ Fixed.md) | Task | — | CON-161 — host_report probe_thread_headroom arithmetic and thr-is-None guard have no canon-runnable test (reviewer mutants Y4, Y5, Y6 survive) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 44 | Low | Completed (→ Fixed.md) | Task | — | CON-162 — fsfix6 review nits: census timeout kill misses timeout's process groups, ledger KILLED-key staleness, porcelain git diff in stash_index_unpatched, vehicle items left Queued | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 45 | Low | Fixed (→ Fixed.md) | Bug | — | CON-170 — fk_index_patch.py fkidx1 counts LIST_RE matches, not list openers: a commented opener before the real list merges into one match (review I1-2) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 46 | Low | Fixed (→ Fixed.md) | Bug | — | CON-171 — fk_index_patch.py REUSED path removes <dst>.partial without a lock; a concurrent --force build of the same key could lose its .partial (review I1-3) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 47 | Low | Obsolete (→ Fixed.md) | Task | — | CON-172 — Operator question: should the codegraph_safe.sh writer default (fkidx1,resolve1) follow the CON-147 Option A runner default (fkidx1,resolve1,resolve2)? (review I6-2) | UNSET | UNSET |
| 48 | Low | Completed (→ Fixed.md) | Task | — | CON-176 — fastcycle tests: patch-machinery whole-tree manifest does not pin the launcher bin/codegraph content (reviewer mutant RP3 survives) | UNSET | UNSET |
| 49 | Medium | Obsolete (→ Fixed.md) | Bug | — | CON-2009 — Candidate refuted: Pi does not default to a Fable model; the fable ids are only entries of Pi's built-in model catalog | not-reproducible-with-evidence — UNREPRODUCED | closed-no-defect |
| 50 | Low | Completed (→ Fixed.md) | Task | — | CON-212 — test_unit_safe.sh U59 fails when TMPDIR is long: r1 matches the untruncated limits-file path text while codegraph_safe.sh echoes it through san (cut -c1-200) | UNSET | UNSET |
| 51 | Low | Completed (→ Fixed.md) | Task | — | CON-213 — Link CON-172 to CON-211 (same review question I6-2) and close CON-172 once the operator decision record is confirmed (cg117 review M1) | UNSET | UNSET |
| 52 | Low | Fixed (→ Fixed.md) | Bug | — | CON-216 — CON-161 follow-up: pin reason=unmeasured when FC_GUARD_THREADS is unset and ps fails (reviewer mutant RD survives) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 53 | Low | Completed (→ Fixed.md) | Task | — | CON-217 — CON-162 follow-up: pin the section 11.4.263 refusal of kill_session for sid 0, 1, negative and non-int (reviewer mutant RG survives) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 54 | Low | Completed (→ Fixed.md) | Task | — | CON-218 — CON-162 follow-up: test the STALE-on-KILLED wiring in main() of the decision-mutant census (reviewer mutant RI survives) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 55 | Low | Completed (→ Fixed.md) | Task | — | CON-219 — CON-159 follow-up: the census wording guard only matches the three historical phrases (reviewer mutant RH survives) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 56 | Low | Completed (→ Fixed.md) | Task | — | CON-220 — CON-162 follow-up: decide whether a ledger key whose mutant is KILLED-TIMEOUT is flagged STALE | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 57 | Low | Completed (→ Fixed.md) | Task | — | CON-236 — Full-suite mutation harness runs a duplicate mutant id twice instead of refusing it | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 58 | Low | Obsolete (→ Fixed.md) | Task | — | CON-243 — CON-222 follow-up: run_all.sh counts the new exit 77 of the helper test as FAIL and has no tier awareness for the heavy L29 test | UNSET | UNSET |
| 59 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-252 — SPECKIT004 diagrams: mmd-08 and mmd-09 images missing on main | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 60 | Medium | Completed (→ Fixed.md) | Task | — | CON-256 — store tier: no case kills reviewer mutant RVM-B (ledger_path dropped from _store_tier's paths) (review R2-F2) | UNSET | UNSET |
| 61 | Low | Completed (→ Fixed.md) | Task | — | CON-258 — fc_timer mutation FTM-3 is killed by the SigIgn check only on bash 5.2: record it (review R2-F4) | UNSET | UNSET |
| 62 | Low | Completed (→ Fixed.md) | Task | — | CON-259 — sweep red test: no HUP/INT exit case, no N_ROWS != N_TODO refusal case; two suites missing from SUITES (review R2-F5) | UNSET | UNSET |
| 63 | Low | Completed (→ Fixed.md) | Task | — | CON-260 — dispatch stamp: reviewer mutant DSM-B (policy precedence swapped) survives all five suites (review R2-F6) | UNSET | UNSET |
| 64 | Low | Completed (→ Fixed.md) | Task | — | CON-269 — README-link review F1: 164 docs/*.md are not linked from README, contradicting the R18 'no orphan under docs/' claim (section 11.4.212) | UNSET | UNSET |
| 65 | Low | Completed (→ Fixed.md) | Task | — | CON-270 — README-link review F2: no gate CM-README-DOC-ENTRYPOINT-COMPLETE (silent gate debt, section 11.4.227(A)) | UNSET | UNSET |
| 66 | Low | Completed (→ Fixed.md) | Task | — | CON-271 — README-link review F3: commits carry 'Roadmap-Item: none-doc-only', which is not an item id (section 11.4.293(A)) | UNSET | UNSET |
| 67 | Low | Completed (→ Fixed.md) | Task | — | CON-272 — README-link review F4: README Fixed header cell lists revisions only up to R14 (R15 to R23 missing) | UNSET | UNSET |
| 68 | Low | Completed (→ Fixed.md) | Task | — | CON-300 — CON-234 follow-up: derive_release_facts.sh in a shallow clone prints a silently truncated commit count (G6 of review fix227 round 2) | UNSET | UNSET |
| 69 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-312 — Installer SIGPIPE under pipefail: a pipe into an early-exit reader (grep -q) reads a match as no match | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 70 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-313 — workable-items engine: close and sync md-to-db rewrite items.created_at; restore-created-at repairs rewritten rows | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 71 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-314 — Installer timeouts hang under uutils timeout when the command touches the terminal (SIGTTIN/SIGTTOU not ignored at every timeout reachable from install, update, post-update hook and bootstrap) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 72 | Low | Fixed (→ Fixed.md) | Bug | — | CON-373 — Destructive-path guard allows 'sh -s foo' (code from stdin, P07) | reproduced-live — REPRODUCED | root-cause-found-with-evidence |
| 73 | Medium | Completed (→ Fixed.md) | Task | — | CON-379 — v73.4 wrap-up: README.md and docs/CONTINUATION.md are stale (badge row, latest tag, remotes, pin table, release table, rev 3 of 2026-11-05) | UNSET | UNSET |
| 74 | Low | Completed (→ Fixed.md) | Task | — | CON-399 — apply_restore_plan.sh applies plan rows one by one, not atomically across rows (documented in its header) | UNSET | UNSET |
| 75 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-411 — Full-suite manifest lacked rows for the 3 sonarqube registry-login tests on main bd0036bd (recurrence of the CON-086 class); gate CM-FULL-SUITE-MANIFEST-COMPLETE added at the pull seam | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 76 | High | Fixed (→ Fixed.md) | Bug | — | CON-423 — history_secret_scan.sh exact-match pass deadlocks on a repository with a few thousand blobs | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 77 | High | Fixed (→ Fixed.md) | Bug | — | CON-425 — history_secret_scan.sh: a refs/replace entry hides a secret blob from the exact-match pass and from gitleaks (CON-423 review NEW-1) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 78 | Low | Completed (→ Fixed.md) | Task | — | CON-428 — CON-423 evidence README: the RED note (4/16 pass, 16 vs 17 cases) is unclear (review F4) | UNSET | UNSET |
| 79 | medium | Fixed (→ Fixed.md) | Bug | — | CON-436 — history_secret_scan.sh: a ref that two remotes both name under refs/fetched/r1/ is overwritten by the second forced fetch and hides a commit (CON-425 review F2) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 80 | medium | Fixed (→ Fixed.md) | Bug | — | CON-437 — history_secret_scan.sh: a shallow source repository yields a silent clean verdict; add a history-incomplete signal (CON-425 review F3) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 81 | low | Fixed (→ Fixed.md) | Bug | — | CON-438 — history_secret_scan.sh: caller global/system git config (for example core.attributesFile with -diff) is not neutralised (CON-425 review F4) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 82 | High | Completed (→ Fixed.md) | Task | — | CON-443 — Drift-seam checks do not run on the pull-request landing path (GitHub PR merges bypass land_vehicle.sh publish step 6b) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 83 | High | Fixed (→ Fixed.md) | Bug | — | CON-450 — CON-402 git-env scrub preamble in fc_supervisor.py:239-240 breaks the fastcycle path-operation census; test_fc_safepath_v4r12..v4r15 FAIL on main (audit F1) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 84 | High | Fixed (→ Fixed.md) | Bug | — | CON-453 — gitleaks_run_scan.sh and history_secret_scan.sh: git attributes (-diff, binary, any attribute source) and textconv hide secrets from gitleaks detect, false PASS (found while fixing CON-435; CON-438 class) | reproduced-live — REPRODUCED | root-cause-found-with-evidence |
| 85 | Low | Completed (→ Fixed.md) | Task | — | CON-487 — fastcycle consumer-section tests: reviewer mutants RV4 (sticky section skip) and RV7 (skip count reset by a later present section, false PASS) survive test_consumer_section_con092_red.sh (fc097 review F1) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 86 | Low | Fixed (→ Fixed.md) | Bug | — | CON-488 — fastcycle lib/consumer_section.sh reads FC_CONSUMER_SECTIONS_SKIPPED from the caller environment; an inherited -1 plus one real skip exits 0 (false PASS), an inherited 1 gives a false SKIP (fc097 review F2) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 87 | High | Completed (→ Fixed.md) | Task | — | CON-496 — Declare pull-request delivery (§11.4.297) for this repository and its own submodules (operator decision 2026-11-16) | UNSET | UNSET |
| 88 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-514 — render_release_entry.py retest verdict vocabulary (PASS-FULL, PARTIAL-TOPOLOGY, FAIL, NOT RUN) differs from run_full_suite.sh's, so a true result can only be written as a wrong word (rehearsal B-M1) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 89 | High | Fixed (→ Fixed.md) | Bug | — | CON-515 — tag_and_release.sh gitea leg passes no --token-var, so the m3w token is sent to whatever https host a gitea spec names (codeberg included) (rehearsal B-M2) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 90 | Medium | Obsolete (→ Fixed.md) | Task | — | CON-523 — CON-443 review F2: drift checks run from the candidate tree, so a pull request that rewrites its own check passes while stale; state the limit and consider running the base tree's copy | UNSET | UNSET |
| 91 | High | Fixed (→ Fixed.md) | Bug | — | CON-539 — tests/security: '! grep -v … \| grep -q .' under pipefail false-passes on SIGPIPE, so gh --hostname checks pass intermittently with the forbidden line present (mutant R3G1 survives; found while landing CON-453) | reproduced-live — REPRODUCED | root-cause-found-with-evidence |
| 92 | Medium | Obsolete (→ Fixed.md) | Bug | — | CON-549 — run_all.sh counts rc 77 (SKIP) as FAIL while run_full_suite.sh reports SKIP (lander item C-2) | none — UNREPRODUCED | not-started |
| 93 | Low | Obsolete (→ Fixed.md) | Task | — | CON-553 — Multiforge r4 follow-up U3: the fg_scrub multi-line test checks substrings, not the exact output, so reviewer mutants V2 (lines joined by a space) and V3 (blank lines dropped) survive | UNSET | UNSET |
| 94 | High | Fixed (→ Fixed.md) | Bug | — | CON-590 — secret_canon.hits() misses credential keys with an unlisted tail word (PR #21 review finding 1) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 95 | High | Fixed (→ Fixed.md) | Bug | — | CON-591 — Secret readers miss an unquoted IDENTIFIED BY value, heredoc values and leet or rot13 key names (PR #21 review finding 2) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 96 | Medium | Completed (→ Fixed.md) | Task | — | CON-599 — Two ratchet gates FAIL for missing consumer data: CM-ZERO-FINDINGS-MONOTONE-RATCHET (no docs/findings/zero_findings_ratchet.tsv) and the escape ratchet (no docs/requests/discovery_channel.jsonl) | UNSET | UNSET |
| 97 | High | Implemented (→ Fixed.md) | Feature | — | CON-612 — Convergence program: pre-build and every later delivery step converge in about one run; delivery cycle of 2 to 3 days per deployment | UNSET | UNSET |
| 98 | Medium | Implemented (→ Fixed.md) | Feature | — | CON-613 — Real-time pull-request and Issue event watch across every supported forge | UNSET | UNSET |
| 99 | Medium | Implemented (→ Fixed.md) | Feature | — | CON-614 — Toolkit aliases as one system: cluster of Claude Toolkit aliases, Kimi Code and llmctl integration, and honest alias labels | UNSET | UNSET |
| 100 | Medium | Completed (→ Fixed.md) | Task | — | CON-615 — Universal storage-safety and never-stuck rules (free-space floors, scratch byte budgets, no full clones in scratch, waiting for background jobs) | UNSET | UNSET |
| 101 | High | Completed (→ Fixed.md) | Task | — | CON-624 — Pull requests 48, 49 and 50 against anchor 11.4.301: no collision on main (measured), 48 and 49 closed as superseded, 50 merged | UNSET | UNSET |
| 102 | — | Completed (→ Fixed.md) | Task | — | CON-630 — Record the duplicate badge tool in the discovery-channel ledger from the verifier seam | UNSET | UNSET |
| 103 | — | Fixed (→ Fixed.md) | Bug | — | CON-631 — env-read census is still red for two gates after CON-121 was fixed | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 104 | — | Completed (→ Fixed.md) | Task | — | CON-633 — Agent-label switch: the two guide updates lost in the reset are owed (11.4.18 doc sync) | UNSET | UNSET |
| 105 | — | Fixed (→ Fixed.md) | Bug | — | CON-636 — Three codegraph suite entries FAIL in a pristine runner copy because they need a prepared DB/index (must SKIP-with-reason) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 106 | — | Fixed (→ Fixed.md) | Bug | — | CON-637 — mcpro1 runner receipt is stale: its patch anchor no longer exists in the codegraph upstream | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 107 | high | Implemented (→ Fixed.md) | Feature | — | CON-638 — DeepWiki 'Ask DeepWiki' badge auto-inserted for every Constitution consumer, only when the repo is verified indexed | UNSET | UNSET |
| 108 | High | Obsolete (→ Fixed.md) | Task | — | CON-644 — A fresh checkout has 0 of 27 submodules initialised and no gate reports which capabilities that removes | UNSET | UNSET |
| 109 | Medium | Completed (→ Fixed.md) | Task | — | CON-647 — The readiness badge is a composite of the other badges, not the 11.4.260 invariant set, and no machine gate reads the component x invariant ledger | UNSET | UNSET |
| 110 | High | Obsolete (→ Fixed.md) | Task | — | CON-648 — No machine check binds the four mandated status documents to reality: an absent SLSA record, capability matrix, readiness tracker or request ledger was invisible | UNSET | UNSET |
| 111 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-652 — full-suite tree_ident: the submodule foreach command became TWO argv entries in a lint change, so every checkout with an initialised submodule reports dirty=unknown (PARTIAL-DIRTY-TREE rc 10, never a 11.4.40 retest) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 112 | high | Obsolete (→ Fixed.md) | Task | — | CON-669 — The §11.4.40 retest blocker was mis-diagnosed: not the working tree (rotation cursor relocated, artefacts exist on clean trees, --snapshot freezes the certified tree) but the recent-work verdict FAIL; premise refuted, residual re-attributed to CON-642 | UNSET | UNSET |
| 113 | — | Fixed (→ Fixed.md) | Bug | — | CON-673 — Route verdict-steering ambient env reads through cm_gate_env_set (gate was BLIND 2026-12-05..07) | reproduced-live — REPRODUCED | root-cause-found-with-evidence |
| 114 | critical | Fixed (→ Fixed.md) | Bug | — | CON-674 — Destructive-path guard: class H does not fire on the 2026-10-23 incident shape when the delete uses ${HOME:?} | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 115 | high | Fixed (→ Fixed.md) | Bug | — | CON-675 — Destructive-path guard allows a shell whose script word names the stdin stream (sh /dev/stdin, P08) | reproduced-live — REPRODUCED | root-cause-found-with-evidence |
