# Fixed_Summary

| Field | Value |
|---|---|
| Revision | 26 |
| Created | 2026-11-04 |
| Last modified | 2026-12-06T14:59:37Z |
| Status | active |

## Table of contents

- [Counts by Type × Status](#counts-by-type-status)
- [Items](#items)

Closed workable items (current_location = Fixed), regenerated from the SQLite single-source-of-truth (§11.4.53).

## Counts by Type × Status

| Type | Status | Count |
|---|---|---|
| Bug | Fixed (→ Fixed.md) | 35 |
| Bug | Obsolete (→ Fixed.md) | 1 |
| Feature | Implemented (→ Fixed.md) | 3 |
| Task | Completed (→ Fixed.md) | 24 |
| Task | Obsolete (→ Fixed.md) | 2 |
| **TOTAL** | | **65** |

## Items

| # | Level | Status | Type | Fixed-In Tag(s) | One-line description | Reproduction | Investigation |
|---|---|---|---|---|---|---|---|
| 1 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-020 — label-sync wrapper F-LS5: a USR1 before traps are installed kills the wrapper (pre-existing) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 2 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-023 — test_gate_env_overrides_guarded.sh reports 116 passed / 1 failed | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 3 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-035 — env-census BASH misses: line continuation after a builtin, quote-spliced name, string-literal false positives | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 4 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-037 — replica_for lacks a symlink-write guard — replica_for can write through a symlink at the replica path. | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 5 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-038 — ownership wave 1 M1: rollback preflight does not check the ledger dir is writable | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 6 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-041 — ownership wave 1 M4: preflight may create an empty .constitution dir before refusal | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 7 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-044 — the '# basis:' line is not enforced by cm_oracle_strategy_named_and_independent.sh | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 8 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-054 — five default-tier multitrack guard tests build their RED artifact from 'git show HEAD:' and fail on main | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 9 | Low | Fixed (→ Fixed.md) | Bug | — | CON-066 — Env census does not report double-quoted jq dump programs (jq -n "env \| keys", jq -n "\$ENV") | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 10 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-071 — multitrack_sessions.sh: 'shift 2>/dev/null \|\| true' is fatal under dash on an empty argument list, so the no-argument call prints nothing | reproduced-live — REPRODUCED | root-cause-found-with-evidence |
| 11 | Medium | Completed (→ Fixed.md) | Task | — | CON-083 — parse_mutation.py had no test; its full-suite excluded note named the wrong importer and a test that does not cover it | UNSET | UNSET |
| 12 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-084 — capture_fc_timer_triplet.sh checks the consumer pre-build file before refusing the stand-in-only override, so test (H15) fails in a standalone clone | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 13 | Medium | Completed (→ Fixed.md) | Task | — | CON-092 — Fastcycle consumer-data guard: skip per section, not the whole test (review F3) | UNSET | UNSET |
| 14 | Medium | Completed (→ Fixed.md) | Task | — | CON-093 — Nine more fastcycle tests fail on canon alone for missing consumer data, not converted (review F13) | UNSET | UNSET |
| 15 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-096 — Two multitrack RED tests pinned to history fail when their dependency is present (review F12) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 16 | Low | Completed (→ Fixed.md) | Task | — | CON-097 — 62 fastcycle tests hard-code $ROOT/constitution/, so they run only when the canon directory is named constitution (inventory class A) | UNSET | UNSET |
| 17 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-099 — Eleven fastcycle tests show behaviour mismatches that need a root cause (inventory class C) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 18 | Low | Fixed (→ Fixed.md) | Bug | — | CON-100 — test_host_attribute_red.sh fails btrfs_binary_unavailable when the tool is absent (reported, not reproduced) (inventory class D) | reproduced-live — REPRODUCED | root-cause-found-with-evidence |
| 19 | medium | Fixed (→ Fixed.md) | Bug | — | CON-116 — review_record_genuine.sh used a bash array while sourced by /bin/sh tests (dash syntax error) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 20 | medium | Fixed (→ Fixed.md) | Bug | — | CON-117 — multitrack ruler suite discovered zero tests on a standalone canon, and leaked RED_MODE=0 into redpin's children | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 21 | medium | Fixed (→ Fixed.md) | Bug | — | CON-118 — persistent-launch test read a present systemd user bus as absent under a clean environment and exited 2 | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 22 | low | Fixed (→ Fixed.md) | Bug | — | CON-119 — fc_supervisor_unit spy socket bound a full path and failed with AF_UNIX path too long under a deep TMPDIR | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 23 | medium | Fixed (→ Fixed.md) | Bug | — | CON-120 — select_sample.py lost the retroactive_state tri-state (unparseable history) when f77a7851 replaced the file from a held snapshot | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 24 | medium | Fixed (→ Fixed.md) | Bug | — | CON-121 — env-read census reported cm_github_issues_source_anchor_wired.sh:334 eval as UNCOVERED since 090e8062 | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 25 | high | Fixed (→ Fixed.md) | Bug | — | CON-122 — skill-activation liveness probe read a live session as dead under pipefail, so a skill another session held could be stripped | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 26 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-127 — test_round8_git_env CM-2/CM-3 fail: fixture copy lacks .gitignore, hook leaves scripts/deps_manifest/__pycache__ untracked | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 27 | low | Fixed (→ Fixed.md) | Bug | — | CON-129 — test_reopen_rate_red.sh needle #2 needed the sqlite3 CLI and the vendored DB path, so it failed (rc 1) in a clean environment while calling it a SKIP | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 28 | medium | Fixed (→ Fixed.md) | Bug | — | CON-144 — Env-read gate CM-GATE-ENV-READS-ALLOWLISTED fails on main: BLK read-before-assign in the PR-delivery and release-gate anchor-wired gates | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 29 | High | Fixed (→ Fixed.md) | Bug | — | CON-146 — custody_sweep.py: stash patch from git stash show -p is garbled on git 2.53.0, so every stash land is refused | reproduced-live — REPRODUCED | root-cause-found-with-evidence |
| 30 | Low | Completed (→ Fixed.md) | Task | — | CON-159 — CON-158 census wording overstates coverage: every decision point matched by the closed operator list, not every decision point | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 31 | Low | Completed (→ Fixed.md) | Task | — | CON-160 — EP2V does not pin stash_index_unpatched True vs None and no fixture makes git fail (reviewer mutants Y12, Y14 survive) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 32 | Low | Completed (→ Fixed.md) | Task | — | CON-161 — host_report probe_thread_headroom arithmetic and thr-is-None guard have no canon-runnable test (reviewer mutants Y4, Y5, Y6 survive) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 33 | Low | Completed (→ Fixed.md) | Task | — | CON-162 — fsfix6 review nits: census timeout kill misses timeout's process groups, ledger KILLED-key staleness, porcelain git diff in stash_index_unpatched, vehicle items left Queued | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 34 | Low | Obsolete (→ Fixed.md) | Task | — | CON-172 — Operator question: should the codegraph_safe.sh writer default (fkidx1,resolve1) follow the CON-147 Option A runner default (fkidx1,resolve1,resolve2)? (review I6-2) | UNSET | UNSET |
| 35 | Low | Completed (→ Fixed.md) | Task | — | CON-213 — Link CON-172 to CON-211 (same review question I6-2) and close CON-172 once the operator decision record is confirmed (cg117 review M1) | UNSET | UNSET |
| 36 | Low | Fixed (→ Fixed.md) | Bug | — | CON-216 — CON-161 follow-up: pin reason=unmeasured when FC_GUARD_THREADS is unset and ps fails (reviewer mutant RD survives) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 37 | Low | Completed (→ Fixed.md) | Task | — | CON-217 — CON-162 follow-up: pin the section 11.4.263 refusal of kill_session for sid 0, 1, negative and non-int (reviewer mutant RG survives) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 38 | Low | Completed (→ Fixed.md) | Task | — | CON-218 — CON-162 follow-up: test the STALE-on-KILLED wiring in main() of the decision-mutant census (reviewer mutant RI survives) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 39 | Low | Completed (→ Fixed.md) | Task | — | CON-219 — CON-159 follow-up: the census wording guard only matches the three historical phrases (reviewer mutant RH survives) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 40 | Low | Completed (→ Fixed.md) | Task | — | CON-220 — CON-162 follow-up: decide whether a ledger key whose mutant is KILLED-TIMEOUT is flagged STALE | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 41 | Low | Completed (→ Fixed.md) | Task | — | CON-236 — Full-suite mutation harness runs a duplicate mutant id twice instead of refusing it | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 42 | Low | Obsolete (→ Fixed.md) | Task | — | CON-243 — CON-222 follow-up: run_all.sh counts the new exit 77 of the helper test as FAIL and has no tier awareness for the heavy L29 test | UNSET | UNSET |
| 43 | Medium | Completed (→ Fixed.md) | Task | — | CON-256 — store tier: no case kills reviewer mutant RVM-B (ledger_path dropped from _store_tier's paths) (review R2-F2) | UNSET | UNSET |
| 44 | Low | Completed (→ Fixed.md) | Task | — | CON-258 — fc_timer mutation FTM-3 is killed by the SigIgn check only on bash 5.2: record it (review R2-F4) | UNSET | UNSET |
| 45 | Low | Completed (→ Fixed.md) | Task | — | CON-259 — sweep red test: no HUP/INT exit case, no N_ROWS != N_TODO refusal case; two suites missing from SUITES (review R2-F5) | UNSET | UNSET |
| 46 | Low | Completed (→ Fixed.md) | Task | — | CON-260 — dispatch stamp: reviewer mutant DSM-B (policy precedence swapped) survives all five suites (review R2-F6) | UNSET | UNSET |
| 47 | Low | Completed (→ Fixed.md) | Task | — | CON-270 — README-link review F2: no gate CM-README-DOC-ENTRYPOINT-COMPLETE (silent gate debt, section 11.4.227(A)) | UNSET | UNSET |
| 48 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-312 — Installer SIGPIPE behaviour under set -o pipefail, closed 2026-12-04 on a reconstructed pre-fix RED. RED reproduced on the fix commit's own parent 763726e0 (installer blob dd70e9d1, byte-identical to the b5a1815a copy the original session measured), same harness and N=3000: hi_push_changed reads b == a as a push (real_small 92/3000, real_medium 107/3000, real_large 3/3) and the Z fail-closed line is not seen (z_fail_closed_large 0/3). GREEN at HEAD 05344682 with the same harness and N: 0/3000, 0/3000, 0/3 and 3/3, plus tests/install/test_sigpipe.sh -> sigpipe: PASS 67 FAIL 0 three times identical. Harness controls hold in both runs: control_needle 3/3 (it can see a SIGPIPE death) and positive_needle 3/3 (it still sees a real change), so the RED is not a blind instrument. Note tests/install/test_sigpipe.sh was CREATED by the fix and does not exist at the pre-fix tree, so the pre-fix-capable instrument is the red_harness.sh the original record already names. Evidence docs/qa/con-312/VERIFICATION.md. | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 49 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-313 — workable-items engine: close and sync md-to-db rewrite items.created_at; restore-created-at repairs rewritten rows | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 50 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-314 — Installer timeouts hang under uutils timeout when the command touches the terminal (SIGTTIN/SIGTTOU not ignored at every timeout reachable from install, update, post-update hook and bootstrap) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 51 | Medium | Completed (→ Fixed.md) | Task | — | CON-379 — v73.4 wrap-up: README.md and docs/CONTINUATION.md are stale (badge row, latest tag, remotes, pin table, release table, rev 3 of 2026-11-05) | UNSET | UNSET |
| 52 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-411 — Full-suite manifest lacked rows for the 3 sonarqube registry-login tests on main bd0036bd (recurrence of the CON-086 class); gate CM-FULL-SUITE-MANIFEST-COMPLETE added at the pull seam | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 53 | Medium | Fixed (→ Fixed.md) | Bug | — | CON-514 — render_release_entry.py retest verdict vocabulary (PASS-FULL, PARTIAL-TOPOLOGY, FAIL, NOT RUN) differs from run_full_suite.sh's, so a true result can only be written as a wrong word (rehearsal B-M1) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 54 | High | Fixed (→ Fixed.md) | Bug | — | CON-515 — tag_and_release.sh gitea leg passes no --token-var, so the m3w token is sent to whatever https host a gitea spec names (codeberg included) (rehearsal B-M2) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 55 | Medium | Obsolete (→ Fixed.md) | Bug | — | CON-549 — run_all.sh counts rc 77 (SKIP) as FAIL while run_full_suite.sh reports SKIP (lander item C-2) | none — UNREPRODUCED | not-started |
| 56 | Medium | Completed (→ Fixed.md) | Task | — | CON-599 — Two ratchet gates FAIL for missing consumer data: CM-ZERO-FINDINGS-MONOTONE-RATCHET (no docs/findings/zero_findings_ratchet.tsv) and the escape ratchet (no docs/requests/discovery_channel.jsonl) | UNSET | UNSET |
| 57 | High | Implemented (→ Fixed.md) | Feature | — | CON-612 — Convergence program: pre-build and every later delivery step converge in about one run; delivery cycle of 2 to 3 days per deployment | UNSET | UNSET |
| 58 | Medium | Implemented (→ Fixed.md) | Feature | — | CON-613 — Real-time pull-request and Issue event watch across every supported forge | UNSET | UNSET |
| 59 | Medium | Implemented (→ Fixed.md) | Feature | — | CON-614 — Toolkit aliases as one system: cluster of Claude Toolkit aliases, Kimi Code and llmctl integration, and honest alias labels | UNSET | UNSET |
| 60 | Medium | Completed (→ Fixed.md) | Task | — | CON-615 — Universal storage-safety and never-stuck rules (free-space floors, scratch byte budgets, no full clones in scratch, waiting for background jobs) | UNSET | UNSET |
| 61 | — | Completed (→ Fixed.md) | Task | — | CON-630 — Record the duplicate badge tool in the discovery-channel ledger from the verifier seam | UNSET | UNSET |
| 62 | — | Fixed (→ Fixed.md) | Bug | — | CON-631 — env-read census is still red for two gates after CON-121 was fixed | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 63 | — | Completed (→ Fixed.md) | Task | — | CON-633 — Agent-label switch: the two guide updates lost in the reset are owed (11.4.18 doc sync) | UNSET | UNSET |
| 64 | — | Fixed (→ Fixed.md) | Bug | — | CON-636 — Severity important for release gating. The full-suite run at 97e7edad reported: scripts/codegraph/tests/test_codegraph_mcp.sh FAIL (W1 'wrapper serves a real read-only MCP session' raises json.JSONDecodeError: Expecting value: line 1 column 1 - the wrapper returns nothing when there is no prepared codegraph DB in the copied tree; W3 and W4 cascade), test_codegraph_mcp_mutations.sh FAIL (same subject), and run_scope_tests.sh FAIL on T17 only ('scan mode is reported: git on the pristine runner, walk_fallback:ENOBUFS' - git's listing overflowed the buffer under a loaded host, so the fallback was taken and the assertion rejected it). These are TOPOLOGY failures, not product defects: the tests need a topology they do not declare. Per section 11.4.69 a test whose topology is absent must report SKIP with a closed reason code (topology_unsupported / hardware_not_present), never FAIL; and T17 must accept a documented fallback reason rather than demanding the git path when git itself reports ENOBUFS. Until fixed, the full suite can never be green on a pristine checkout, which blocks every production tag. | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| 65 | — | Fixed (→ Fixed.md) | Bug | — | CON-637 — Severity important - blocks the codegraph MCP suite. Reproduced 2026-12-04 on main: bash scripts/codegraph/tests/test_codegraph_mcp.sh -> W1 FAIL with err='codegraph_mcp: cannot provide the read-only runner (no fallback to the PATH codegraph): {"status": "REFUSED", "reason": "mcpro1: anchor 'daemonOptOutSet -> always direct' occurs 0x in lib/dist/mcp/index.js (expected exactly 1) - upstream shape changed, re-derive the patch"}'. So the wrapper refuses correctly (fail-closed, no PATH fallback - that part works), but the vendored codegraph upstream changed shape and our mcpro1 receipt no longer matches, which makes every W1/W3/W4-style case and both MCP mutation suites fail. Second effect: run_scope_tests.sh fails T17 only, with walk_fallback:ENOBUFS (git's listing overflowed the buffer under a loaded host) - the case demands the git scan path and does not accept a documented fallback reason. Work needed: re-derive the mcpro1 patch against the current upstream (section 11.4.79/11.4.80 runner-patch discipline: a patch without its own RED->GREEN plus paired mutation never touches a live index), and let T17 accept a documented fallback reason. Until then the full suite cannot be green on a clean checkout. | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
