# Issues_Summary

**Revision:** 12
**Last modified:** 2026-12-22T02:39:40Z

Open workable items (current_location = Issues), regenerated from the SQLite single-source-of-truth (§11.4.12).

## Counts by Type × Status

| Type | Status | Count |
|---|---|---|
| Bug | In progress | 9 |
| Bug | Queued | 116 |
| Bug | Ready for testing | 11 |
| Bug | Reopened | 3 |
| Feature | In progress | 1 |
| Feature | Queued | 20 |
| Task | In progress | 18 |
| Task | Operator-blocked | 5 |
| Task | Queued | 353 |
| Task | Ready for testing | 15 |
| **TOTAL** | | **551** |

## Items

| ATM ID | Type | Status | Severity | Description | Reproduction | Investigation |
|---|---|---|---|---|---|---|
| CON-001 | Task | Queued | Low | speckit F-A: assert the REDUCED label in the PASS verdict line | UNSET | UNSET |
| CON-002 | Task | Queued | Low | speckit F-B: net_probe_state must have an undetermined state, plus an up golden-TRUE | UNSET | UNSET |
| CON-003 | Task | Queued | Low | speckit F-C: NET-LIVE reduced child must record and assert net_probe_state=down | UNSET | UNSET |
| CON-004 | Task | Queued | Low | speckit F-D: classify the network signature only on the failing step's output | UNSET | UNSET |
| CON-005 | Task | Queued | Low | speckit F-E: scp-shaped path warning gives advice that does not work | UNSET | UNSET |
| CON-006 | Task | Queued | Low | Default ROOT three levels up writes qa-results outside a standalone clone (~40 scripts) | UNSET | UNSET |
| CON-007 | Task | Queued | Low | killpg N-1: fixture for the uncommitted git mv (index-only name source) | UNSET | UNSET |
| CON-010 | Task | Queued | Low | atm1220: group Ctrl-C is delayed by a hung caller-side check (needs timeout -s KILL) | UNSET | UNSET |
| CON-012 | Task | Queued | Low | atm1220 N9 / RW5: the guide and notes under-claim whether RW5 is killed | UNSET | UNSET |
| CON-013 | Task | Queued | Low | atm1220: RW6 and RW7 are not registered as r6 rows | UNSET | UNSET |
| CON-014 | Task | Queued | Low | atm1220: the full ~100-minute r6 mutation run has not been done | UNSET | UNSET |
| CON-015 | Task | Ready for testing | Medium | env census F-EC1: jq detection false negatives (variable, ${X:-jq}, array, function, trailing pipe) (implemented, PROVISIONAL-DONE) | UNSET | UNSET |
| CON-016 | Task | Ready for testing | Low | env census F-EC2: surviving mutants E1 (yq\|gojq) and E5 ($'...' owner) (implemented, PROVISIONAL-DONE) | UNSET | UNSET |
| CON-017 | Task | Queued | Low | codegraph resync F-CG2: surviving mutants A, B, C of the resync tests | UNSET | UNSET |
| CON-019 | Task | Queued | Low | label-sync wrapper F-LS3: surviving mutants L1, L2, L4, L6 (no latency or hang assertions) | UNSET | UNSET |
| CON-021 | Task | Queued | Low | label-sync lost-status branch untested (R2-1) | UNSET | UNSET |
| CON-022 | Task | Queued | Low | jvm-daemons test: missing header cross-reference and evidence dir written under the parent toplevel | UNSET | UNSET |
| CON-024 | Task | Queued | Low | full-suite runner R5-3: ignored files can change the code that runs while ident says dirty=clean | UNSET | UNSET |
| CON-025 | Task | Queued | Low | full-suite runner R5-4: an orphan gitlink (no .gitmodules entry) is not a topology gap | UNSET | UNSET |
| CON-026 | Task | Queued | Low | full-suite runner R5-5: status-model residuals and an inaccurate guide sentence | UNSET | UNSET |
| CON-027 | Task | Queued | Low | full-suite runner R5-7: a forged re-chained results.jsonl record is resumed without re-judging its log | UNSET | UNSET |
| CON-028 | Task | Queued | Low | full-suite runner R5-8: commit trailers name the wrong model (nit, process-doc) | UNSET | UNSET |
| CON-029 | Task | Queued | Low | full-suite runner Q2-Q5: unpinned reviewer mutants need self-test rows | UNSET | UNSET |
| CON-030 | Bug | In progress | Medium | full-suite runner: sub_paths splits the status line on whitespace (submodule path with a space) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| CON-031 | Task | Queued | Medium | OPERATOR ACTION: review the full-suite runner excluded list and run --accept-excluded-change i@mvasic.ru | UNSET | UNSET |
| CON-032 | Task | Queued | Low | post_update_hook.sh captures CONST_DIR, _pu_owner and PROJECT_ROOT with plain $(...) (newline class) | UNSET | UNSET |
| CON-033 | Task | Queued | Medium | Retire ref atm1220_r9 (13 unique commits incl. the HELD snapshot) after an operator decision | UNSET | UNSET |
| CON-034 | Bug | Queued | Medium | atm1217 redirect-target class: appends to /dev/stdin or "$0" are credited by the baseline-delta check | reproduced-host-fixture — UNREPRODUCED (missing env) | root-cause-found-with-evidence |
| CON-036 | Bug | Queued | Medium | census blind spots: sed-produced jq program run later; bash -c with inner single quote inside double quotes; per-line interpreter detection; literal-path alias false-disown | reproduced-host-fixture — UNREPRODUCED (missing env) | root-cause-found-with-evidence |
| CON-039 | Task | Queued | Medium | ownership wave 1 M2: mutant N9 survives (guard stopping rollback from unlinking json-entry rows) | UNSET | UNSET |
| CON-040 | Task | Queued | Low | ownership wave 1 M3: mutants N2, N3, N4, N8, N10, N11 survive | UNSET | UNSET |
| CON-042 | Task | Queued | Low | ownership wave 1 F6: TOCTOU only narrowed; refs never pruned; gc/doctor handling of X.refs (wave 4) | UNSET | UNSET |
| CON-043 | Task | Ready for testing | Medium | frozen-evidence exclusion gate for the 64 oracle-baseline entries (implemented, PROVISIONAL-DONE) | UNSET | UNSET |
| CON-045 | Task | Queued | Medium | re-run Sonnet-reviewed independent reviews on Opus-xhigh (§11.4.209) | UNSET | UNSET |
| CON-047 | Bug | Queued | Medium | Env census false positive: awk -f program attributed to jq (closure N3 negative) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| CON-049 | Task | Queued | Medium | CON-043 FU-1 (NF1): adopt reviewer mutants N1-N4 as killing mut() cases in test_oracle_frozen_exclusions.sh | UNSET | UNSET |
| CON-050 | Task | Queued | Medium | CON-043 FU-2 (NF2): hash fixtures in the owning repository in test_oracle_frozen_exclusions.sh and add a run-from-sha256-cwd case | UNSET | UNSET |
| CON-051 | Task | Queued | Low | CON-043 FU-3 (NF3): the RED steps in test_oracle_frozen_exclusions.sh assert the exit code, not the reason | UNSET | UNSET |
| CON-052 | Task | Queued | Low | CON-043 FU-4 (NF4): print a stderr NOTE when an explicit --exclusions path is not a regular file | UNSET | UNSET |
| CON-053 | Task | Queued | Low | CON-043 FU-5 (NF5): report a voided exclusion entry before rule 3 resolves the base | UNSET | UNSET |
| CON-055 | Task | Queued | Medium | atm1217-base FU-1 (R2-1): widen the shell= directive value list in precheck_pack_run.py to the table measured against shellcheck, with a bats parse rule | UNSET | UNSET |
| CON-056 | Task | Queued | Medium | atm1217-base FU-2 (R2-2 and R2-5): map shebang ash to dash and busybox sh to busybox, adopt reviewer mutant NM5 | UNSET | UNSET |
| CON-057 | Task | Queued | Medium | atm1217-base FU-3 (R2-3 and R2-4): adopt reviewer mutants NM1, NM2 and NM3 verbatim as killing cases | UNSET | UNSET |
| CON-058 | Task | Queued | Low | atm1217-base FU-4 (R2-6): assert rc == 0 in the D14 RM1 flip of test_precheck_pack_build_red.sh | UNSET | UNSET |
| CON-059 | Task | Queued | Low | atm1217-base FU-5 (R2-7 and R2-8): correct the _shell_dialect docstring and decide the unknown shell= directive fall-through | UNSET | UNSET |
| CON-060 | Task | Queued | Medium | atm1217-base FU-6 (R2-10): route _symlink_is_script and base_is_shell through the main shell detector | UNSET | UNSET |
| CON-061 | Task | Queued | Low | atm1217-base FU-7 (N1, N2, N4 carried from round 1): shellcheck-absent skipped PASS, LOCAL ONLY commit subject, accepted keyboard-mash disable justification | UNSET | UNSET |
| CON-062 | Task | Queued | Low | atm1217-base note (R2-9): Roadmap-Item trailers missing on bc0953e, 3be7f1a, 8ad0e53 and 17dd803 | UNSET | UNSET |
| CON-063 | Task | Queued | Low | atm1217-base observation: test_precheck_pack_build_red.sh C2 chmod 000 on the live checkout breaks parallel suites | UNSET | UNSET |
| CON-064 | Task | Queued | Low | CON-047 census FU-1 (R3-1, R3-2): pin the separator's $'..' member and its neutrality in test_gate_env_census_jq_regions.sh | UNSET | UNSET |
| CON-065 | Task | Queued | Low | CON-047 census FU-2 (R3-4, R3-5): record the known-failure row rule (reason:rc_3) and the no-allowlist-cure rule for census false positives | UNSET | UNSET |
| CON-067 | Task | Queued | Low | CON-047 census FU-3 (R3-7): record the attribution and out-of-scope reasons for the census-safe vehicle commits | UNSET | UNSET |
| CON-068 | Task | Queued | Low | CON-047 census FU-4 (R3-12): durable evidence for the census-safe rounds (bundle ref, probe corpora) | UNSET | UNSET |
| CON-069 | Task | Queued | Low | CON-047 census FU-5 (R3-8 to R3-11): nits from review round 3 of vehicle/census-safe | UNSET | UNSET |
| CON-070 | Bug | Queued | Medium | CON-030 class follow-up: whitespace and line splitting of git submodule names/paths in validate_submodule.py, three gates, baseline_replay.sh and helix_deps_manifest.py | UNSET | UNSET |
| CON-072 | Task | Queued | Low | Vendor the RB-05 mock claude into the constitution so the two mock-driven multitrack guards and the redpin carrier legs run standalone | UNSET | UNSET |
| CON-073 | Task | Queued | Low | Census guard tests/test_no_head_red_builder.sh scans its own positive-control copies when TMPDIR is inside tests/ (third self-carrier, review R2-2) | UNSET | UNSET |
| CON-074 | Task | Queued | Low | Adopt reviewer mutant RM-1 (census file filter drops _mutation_test.sh) as a leg of the census mutation test (review R2-3) | UNSET | UNSET |
| CON-075 | Task | Queued | Low | Census guard scope is narrower than the full-suite runner's census: 18 runner-run sh/py units are never scanned (review R2-4) | UNSET | UNSET |
| CON-076 | Task | Queued | Low | HEAD-red builder detector: 25 further blind-spot shapes, header overclaims Python coverage; invert the default instead of closing shapes one at a time (review R2-5) | UNSET | UNSET |
| CON-077 | Task | Queued | Low | Adopt reviewer mutant RM-3 (delete the SKIP-to-77 block) as a leg: the round-1 F4 fix has no regression guard (review R2-6) | UNSET | UNSET |
| CON-079 | Task | Queued | Low | Carrier visibility control needle in the redpin mutation suite is tautological (review R2-9, nit) | UNSET | UNSET |
| CON-080 | Task | Queued | Low | Stale 'measured 5.6 s' timing note on the census mutation test manifest row (review R2-10, nit) | UNSET | UNSET |
| CON-081 | Task | Queued | Low | Redpin carrier process is visible host-wide for about 40 s and can be counted by other sessions' bare-pgrep guards (review R2-11, nit) | UNSET | UNSET |
| CON-082 | Bug | Queued | Low | tests/layout/test_generator_atomic.sh SIGTERM legs (4) and (10e) give different verdicts on the same committed file (nondeterministic, cause UNCONFIRMED) | none — UNREPRODUCED | not-started |
| CON-085 | Bug | Queued | Medium | parse_mutation.py keeps the trailing double quote of the echo in the description when a mutation banner has no closing em-dash | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| CON-086 | Bug | In progress | Medium | full-suite manifest lacked rows for 25 census files on main ecfe4325 (26 on 7f72395), so --verify-manifest ended MANIFEST-MISMATCH and the operator could not run --accept-excluded-change | reproduced-host-fixture — REPRODUCED | root-cause-unconfirmed |
| CON-087 | Task | Queued | Low | CON-031 excluded FU-1 (review F5, F6): adopt the 7 surviving reviewer mutants of test_parse_mutation.sh and report LOAD-FAILED separately | UNSET | UNSET |
| CON-088 | Task | Queued | Low | CON-031 excluded FU-2 (review F1): have a test run render_keys_ref.py against the render_keys key fixtures | UNSET | UNSET |
| CON-089 | Task | In progress | Medium | CON-031 excluded FU-3 (review X1, X4): test_gen_lumenignore.sh prints SKIP but exits 2, cannot find lumen under the runner's sandbox HOME, and deletes without ${W:?} | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| CON-090 | Task | Queued | Low | CON-031 excluded FU-4 (review X3): workable-items update records an evidence path but no sha256 | UNSET | UNSET |
| CON-091 | Task | Operator-blocked | Low | CON-031 excluded X2: two orphan reference copies under scripts/fastcycle/lib/ diverge from the copies the test uses (awaiting operator decision O2) | UNSET | UNSET |
| CON-094 | Task | Queued | Low | Manifest-triage wording nits: 24 not 26 tests, census 844 not 843, row order (review F10) | UNSET | UNSET |
| CON-095 | Task | Queued | Low | Bisect escape probe: compute the ../ depth from TMPDIR and use a per-run victim file (review F11) | UNSET | UNSET |
| CON-098 | Bug | Queued | Medium | Eleven fastcycle tests pass alone but fail in the batch (inventory class B) | none — UNREPRODUCED | not-started |
| CON-101 | Bug | Queued | Low | test_precheck_shellcheck_red.sh times out under load with an M11 mutation-flip traceback (inventory class D2) | none — UNREPRODUCED | not-started |
| CON-102 | Task | Queued | Low | Fastcycle consumer-data helper test: directory case, absolute-path-with-space, pin commit_stage/prebuild_tsv/metatest_r4/monday effective paths (review R2-1, R2-2) | UNSET | UNSET |
| CON-103 | Task | Queued | Low | Superspec exclusion topology guard: add a blinded-gate layout and a missing-carrier failure layout (review R2-3) | UNSET | UNSET |
| CON-105 | Task | Queued | Low | Map reason=rb05_mock_absent to a section 11.4.69 closed reason on main (review R2-6) | UNSET | UNSET |
| CON-106 | Task | Queued | Low | Tracker hygiene for CON-092..CON-101: split the per-test bundles, correct created_by, parent links (review R2-7) | UNSET | UNSET |
| CON-107 | Task | Queued | Low | Clear CDPATH in the consumer-data helper root cd (review R2-5); name more sourcing tests in its manifest note (R2-8) | UNSET | UNSET |
| CON-108 | Bug | Queued | Medium | ownership F1: a byte copy of a checkout can remove the shared extension tree | UNSET | UNSET |
| CON-109 | Task | Queued | Medium | WIT-C02 stays open: confirm the hermetic-suite remedy with an independent review and a full-suite run | UNSET | UNSET |
| CON-110 | Task | Queued | Low | ownership wave 2 FU (round 4 N1): on budget expiry timeout --foreground signals only the engine, not its git children | UNSET | UNSET |
| CON-112 | Bug | Queued | Low | ownership wave 2 FU (round 4 N8): gates run cm_label_sync_render hangs forever at a terminal under uutils timeout; structural terminal handling for every delegated route plus a class-wide pty probe | UNSET | UNSET |
| CON-113 | Task | Queued | Low | ownership wave 2 FU (round 4 N10): adopt the reviewer's surviving mutants RV4-2, RV4-3, RV4-4, RV4-7, RV4-8 as killing legs | UNSET | UNSET |
| CON-114 | Task | Queued | Low | ownership wave 2 FU (round 4 N11): three documentation overclaims about the dispatcher budget and the pty test coverage | UNSET | UNSET |
| CON-115 | Task | Queued | Low | ownership wave 2 FU (round 4 N5): make the C02 hermetic property hold by construction (the lint stays advisory) | UNSET | UNSET |
| CON-123 | Bug | Queued | medium | label-sync opencode adapter is not loaded by opencode 2.x (plugin path must be a directory; serve needs auth) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| CON-124 | Bug | Queued | medium | test_run_all.sh signal cases fail when the test has no controlling terminal (full-suite units run in a new session) | reproduced-host-fixture — REPRODUCED | root-cause-unconfirmed |
| CON-125 | Bug | Queued | medium | systemd user-bus callers do not find a live bus when XDG_RUNTIME_DIR is unset (clean environments, full-suite units) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| CON-126 | Bug | Queued | medium | test_precheck_pack_build_red.sh fails when run alone (not only in a batch), and it chmods real repository files during its run | reproduced-host-fixture — REPRODUCED | root-cause-unconfirmed |
| CON-130 | Bug | Queued | low | test_adapters.sh 'no orphan sleep left' check is vacuous: pgrep -P of a dead parent, global 'sleep 30' token | none — UNREPRODUCED | root-cause-unconfirmed |
| CON-131 | Bug | Queued | low | test_select_sample_r5_regression.sh S3, S5 and S6 report NOT ok in a clean clone (live tracker DB / live snapshot unavailable) | none — UNREPRODUCED | not-started |
| CON-132 | Bug | Queued | low | SQLite readers opened with immutable=1 are blind to rows still in the WAL (F121-1, F047-3, and two older codegraph readers) | none — UNREPRODUCED | not-started |
| CON-133 | Bug | Queued | low | Env-read gate eval pin hashes the first physical line only, so a continuation line of an eval can change unseen (F113-2) | none — UNREPRODUCED | not-started |
| CON-134 | Task | Queued | low | Env-read gate documents one row per eval but keys rows by (var, kind), so an identical copy shares a row (F113-3, N113-1) | none — UNREPRODUCED | not-started |
| CON-135 | Task | Queued | low | Full-suite self-test lets two reviewer mutants survive: foreign-only tracked token and unreadable DB (F047-4) | none — UNREPRODUCED | not-started |
| CON-136 | Task | Queued | low | user_bus_env.sh unit test lets two helper mutants survive (F117-1) | none — UNREPRODUCED | not-started |
| CON-137 | Task | Queued | low | Ruler aggregator unstated-reason branch has no discriminating case (F109-4, N109-1) | none — UNREPRODUCED | not-started |
| CON-138 | Task | Queued | low | Supervisor wiring test sends only SIGTERM, not SIGINT or SIGHUP (F120-1, N120-1..3) | none — UNREPRODUCED | not-started |
| CON-139 | Bug | Queued | low | test_reopen_rate_red.sh falls back to the canon DB whenever the consumer DB is absent, without saying so (F121-2) | none — UNREPRODUCED | not-started |
| CON-140 | Task | Queued | low | Slicer test C2a parse leg is still a carrier match: any FAIL evidence that contains "syntax error" satisfies it (F099-4, N099-5) | none — UNREPRODUCED | not-started |
| CON-141 | Task | Queued | low | C2a mutants harness lets 7 of 8 reviewer mutants survive and never proves its cases reached their precondition (F099-5, F099-6, N099-1, N099-3) | none — UNREPRODUCED | not-started |
| CON-142 | Bug | Queued | low | C2a mutants harness leaks its temp tree on SIGTERM under dash because it traps EXIT only (F099-8, N099-2, N099-4) | none — UNREPRODUCED | not-started |
| CON-143 | Task | Queued | low | Slicer test C2a FAIL message does not say BLIND and does not quote the shellcheck check verdict, files_linted or the pack error (F099-7) | none — UNREPRODUCED | not-started |
| CON-145 | Task | Queued | low | Full-suite manifest auto note of scripts/fastcycle/tests/run_all.sh says 12 heavy members while 14 are listed (N099-7) | none — UNREPRODUCED | not-started |
| CON-148 | Bug | Queued | Low | test_custody_sweep_r6: guard-viability pattern misses the Python 3.14 TypeError wording | reproduced-live — REPRODUCED | root-cause-found-with-evidence |
| CON-150 | Bug | Queued | Low | handoff_i4, handoff_r9, custody_sweep_r17: prose with fail words after the summary line, runner reads ERROR | reproduced-live — REPRODUCED | root-cause-found-with-evidence |
| CON-151 | Bug | Queued | Low | test_gate_shard_r3 B1: the M3c mutant copy cannot import fc_common, never plans, and is misread as not flipped | reproduced-live — REPRODUCED | root-cause-found-with-evidence |
| CON-152 | Bug | Queued | Medium | test_foundational_mutations.sh spins one CPU after a process-group TERM and leaks its work dir (up to 334 MB) on KILL | UNSET | UNSET |
| CON-153 | Bug | Queued | Low | triple harness fails standalone on the signal-window checks (postwait, postcanary), about 815 s at load about 30 | UNSET | UNSET |
| CON-154 | Bug | Queued | Low | test_foundational_mutations.sh 900 s bound is too tight on a loaded 16-CPU host | UNSET | UNSET |
| CON-155 | Task | Queued | Low | test_host_guard_red.sh no-prlimit branch lowers the limit with sh -c 'ulimit -u', which dash rejects | UNSET | UNSET |
| CON-156 | Task | Queued | Low | Census gate for test PASS branches that print fail words after the summary line | UNSET | UNSET |
| CON-157 | Task | Queued | Low | custody_sweep stash_files_touched lists only the source path of a rename and misses C-quoted paths | UNSET | UNSET |
| CON-158 | Bug | Ready for testing | High | meta_test_verification.sh renamed a submodule and sed -i edited the tracked gate in place, and its mutation 2 was a syntax error  **Verification:** provisional (section 11.4.290) -- job: bash scripts/validation/test_meta_test_verification_r1_regression.sh -- checks: scripts/validation/test_meta_test_verification_r1_regression.sh pass=75 fail=0 rc=0 -- layer: host-only plus gate-logic -- target: host, repo checkout -- artifact: main@23fa04b6 -- due: 2026-12-29 -- note also pass=75 fail=0 at 0b7abe25; VERIFIED needs the same run at the frozen retest HEAD; the decision-mutant census was not re-run. Evidence: docs/qa/trackref_2026_12_22/con158.log sha256 cdab1b9034cb7222a38d6dfd863cfb1e65c6d53940273fea9df093a13740de06 | reproduced-live — REPRODUCED | root-cause-found-with-evidence |
| CON-163 | Bug | Queued | Medium | fk_index_patch.py: REUSED could reuse a damaged runner (whole-tree + launcher check), duplicate list anchors were not refused, stale .partial kept, corrupt-receipt error did not name --force | UNSET | UNSET |
| CON-164 | Task | In progress | Medium | CON-147 decided Option A: default runner patch set of fk_index_patch.py is the tested set fkidx1,resolve1,resolve2 (lockfix1, datafrag1 opt-in by name) | UNSET | UNSET |
| CON-165 | Bug | Queued | Low | test_resolve1.sh: R5 probe used a cpp ref the 1.6.2 vue resolver rejects; helper exit statuses were discarded (P5 ran test_resolve1_dump.py / _fixture.py alone) | UNSET | UNSET |
| CON-166 | Bug | Queued | Medium | test_unit_safe.sh U01-U46 read the host's real /proc/meminfo and df, so a busy or small host failed ~32 cases | UNSET | UNSET |
| CON-167 | Bug | Queued | Low | test_unit_safe.sh U28 and U35 fail intermittently under host load (newly visible once CON-149 removed the preflight failures) | UNSET | UNSET |
| CON-168 | Bug | Queued | Low | test_unit_safe.sh U59 fails when TMPDIR is deep: the r1 check greps the full source path the tool truncates to 200 characters | UNSET | UNSET |
| CON-169 | Bug | Queued | Low | full-suite runner: a Go unit whose module dependency is not in the offline module cache was FAIL; now a named SKIP (closest reason code network_unreachable_external, flagged) | UNSET | UNSET |
| CON-173 | Bug | Queued | Low | full-suite runner Go units are not fully offline: with GOPROXY=off and no GOSUMDB, a partial go.sum made Go contact sum.golang.org (review observation) | UNSET | UNSET |
| CON-174 | Bug | Queued | Low | fastcycle tests: test_check_deps.sh signal race and cost; test_cycle_report_red/s12 FAIL in canon and give empty mutation kills on a red baseline | UNSET | UNSET |
| CON-175 | Bug | Queued | Low | full-suite runner Go units: a go.sum with only the zip line plus an empty module cache hides the go.sum gap (SKIP where a full cache gives FAIL) | UNSET | UNSET |
| CON-177 | Task | Queued | Low | fastcycle tests: U65 reads only the first logged df path, so a df on the target followed by a df on HOME survives (reviewer mutant N3c) | UNSET | UNSET |
| CON-178 | Task | Queued | Low | fc_require_items residual nits: NULL-id rows count as items present, LIKE is case-insensitive, a foreign register with any ATM-* row runs the checks | UNSET | UNSET |
| CON-179 | Task | Queued | Low | full-suite runner Go classifier nits: file paths with a space give a false FAIL; the mutation harness decodes anchors with unicode_escape and prints DeprecationWarning | UNSET | UNSET |
| CON-180 | Task | Queued | Low | status of items fixed in the full-suite vehicle must be set at landing (CON-146, CON-149, CON-152 and others stay Queued) | UNSET | UNSET |
| CON-181 | Task | Queued | Low | cycle_report s12 wrapper: the temp copy of stdout is not removed when the outer process is killed (no trap) | UNSET | UNSET |
| CON-182 | Task | Queued | Low | full-suite vehicle merge messages must say how a census conflict was resolved | UNSET | UNSET |
| CON-183 | Task | Ready for testing | Low | Mutation harness cannot see Part 4: test_consumer_required_helper.sh skips Part 4 when FC_HELPER_UNDER_TEST is set, so a mutant only Part 4 kills is reported survived (review round 8 R8-1) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| CON-184 | Task | Ready for testing | Low | fc_require_items id contract: a lowercase letter inside the prefix (AtM-5) is a usage error but no fixture asserts it; mutant M3 [[:alnum:]] survives (review round 8 R8-3) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| CON-185 | Task | Ready for testing | Low | L29 calls bad, not SKIP-with-reason, on a host with no UTF-8 locale that classes A-umlaut as [:upper:] (review round 8 N8-1) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| CON-186 | Task | Ready for testing | Low | fixu landing review follow-ups M1, M2, M3: case 11c closure-by-location, runner guide acceptance wording, tracked resolve1 proposal | UNSET | UNSET |
| CON-187 | Task | Queued | Low | CON-099 reached GO-with-follow-ups at round 3 with no section 11.4.276(E) convergence assessment recorded (fixu landing review M4) | UNSET | UNSET |
| CON-188 | Task | Queued | Low | fixu landing review notes N1 and N2: no CHANGELOG entry for the landing; main red on the env-reads allowlist gate until CON-144 | UNSET | UNSET |
| CON-189 | Task | Ready for testing | Low | Case 11c pins no unknown-id-only stale row: reviewer mutant Y3 (drop stale += 1 for an unknown id) survives (fixu follow-ups review F1, Y1 nit) | UNSET | UNSET |
| CON-190 | Task | In progress | Low | Runner guide acceptance paragraph: per-commit relay wording, unsupported instance label, stale 44-row opening, undersold enforcement (fixu follow-ups review F2, F3, N2) | UNSET | UNSET |
| CON-191 | Task | In progress | Low | Tracked resolve1 proposal says not applied though e6b16598 applied it; CON-187 should cite the tracked round-3 inputs (fixu follow-ups review N3, N4) | UNSET | UNSET |
| CON-192 | Task | Queued | Low | Census CLI gate_env_census.py crashes with a traceback on --help; reject unknown options with exit 64 and a test (CON-144 review F1) | UNSET | UNSET |
| CON-193 | Task | Queued | Low | Guard test_con144_blk_read_order.sh mutant M1 re-checks the census rather than mutating the gate under test (CON-144 review F3) | UNSET | UNSET |
| CON-2001 | Bug | Queued | High | Item ids are used in commit trailers, branch names and evidence without being minted in docs/workable_items.db, so the next free id collides | UNSET | UNSET |
| CON-2002 | Feature | Queued | Low | pi-multi-account hardcodes the Kimi base URL https://api.kimi.com/coding with no override (enhancement; no failure observed) | UNSET | UNSET |
| CON-2003 | Bug | Queued | Medium | pi-multi-account rejectDuplicateLogin keys Anthropic and Kimi logins by a hash of the access token, so one subscription logged in twice is not detected | UNSET | UNSET |
| CON-2004 | Bug | Queued | Medium | ory/lumen `lumen stdio` exits 1 with 'server is closing: EOF' when stdin reaches EOF before the initialize reply, so Claude Code shows 'lumen exited with status 1' | reproduced-live — REPRODUCED | root-cause-unconfirmed |
| CON-2005 | Task | Queued | Low | lumen-pi-extension spawns `lumen diff`, but `lumen` on PATH is ory/lumen (no diff subcommand); extension removed on this host, upstream enhancement optional | UNSET | UNSET |
| CON-2006 | Task | Queued | Medium | CodeGraph runner-patch hazards against mainstream v1.6.7: decide upstream contribution or move per patch; a pre-existing public fork of colbymchenry/codegraph needs an operator disposition | UNSET | UNSET |
| CON-2007 | Bug | Queued | Medium | opencode user config points the MCP server `cloudflare-docs` at https://docs.mcp.cloudflare.com/sse, which answers HTTP 410 Gone | none — UNREPRODUCED | in-progress |
| CON-2008 | Bug | Queued | Medium | Pi 1.8.0 working spinner redraws the whole transcript 12 times a second (upstream plugin's measurement); mitigated by the declared no-spinner extension | UNSET | UNSET |
| CON-2010 | Task | Queued | Low | Kimi Code CLI 2.9.0: region file says mainland-cn while config.toml base_url is https://api.kimi.ai; effect unknown; upstream is MoonshotAI/kimi-code, not the archived kimi-cli | UNSET | UNSET |
| CON-2011 | Bug | Queued | Medium | Revision timestamps written before the time they state: two Kimi findings and pi_required_packages.tsv:101 carry 2026-12-08 in commits of 2026-12-07 | UNSET | UNSET |
| CON-2012 | Task | Queued | Medium | Land the third-party upstream fork register and its checker after the §11.4.305 anchor lands | UNSET | UNSET |
| CON-2013 | Bug | Queued | Medium | Full-suite manifest lacks rows for 4 census files on main bdc162a4 (verify-manifest MANIFEST-MISMATCH) | UNSET | UNSET |
| CON-2014 | Bug | Queued | Medium | CM-SCRIPT-DOCS-RATCHET fails with 10 classes over their ceilings (TOTAL live=158 > 19) in a worktree of main bdc162a4 | UNSET | UNSET |
| CON-2015 | Bug | Queued | Medium | gen_scripts_docs_index.py writes '\|---\|---\|' table separators, undoing the c67a0d89 normalisation on every --write | UNSET | UNSET |
| CON-2016 | Bug | Queued | Medium | Item CON-574's text holds a GitHub account name, so every re-export of docs/Issues.md (md, html, pdf, docx) carries it and CM-PR-DELIVERY-ACCOUNT-NAME-FREE cannot pass on a change that touches the tracker | UNSET | UNSET |
| CON-2017 | Bug | Queued | Medium | CM-README-DOC-ENTRYPOINT-COMPLETE fails: 51 in-scope documents are not reachable from README.md, 33 over the accepted baseline of 18 | UNSET | UNSET |
| CON-2018 | Bug | Queued | Medium | Tracker PDF exports drop items: pandoc reads '$' in item text as TeX math, so docs/Issues.pdf and docs/Issues_Summary.pdf are truncated | UNSET | UNSET |
| CON-2019 | Bug | Queued | Low | Regenerating docs/Issues.md and docs/Fixed.md never bumps their table-form Revision and Last modified header | UNSET | UNSET |
| CON-211 | Task | Ready for testing | Low | Writer default patch set of codegraph_safe.sh follows the fk_index_patch.py registry default (one source of truth: fkidx1,resolve1,resolve2); resolve2 was never deliberately excluded (review I6-2) | UNSET | UNSET |
| CON-214 | Task | Queued | Low | codegraph_safe.md: refresh or drop the stale line citations in the rows edited by CON-211 (cg117 review M2) | UNSET | UNSET |
| CON-215 | Task | Queued | Low | test_unit_safe.sh U38: add d6 for an empty CG_SAFE_PATCHES="" falling back to the registry default, plus the matching mutant (cg117 review M3, reviewer mutant R4 survived) | UNSET | UNSET |
| CON-221 | Task | Queued | Low | CON-162 n3 own item: stash_index_unpatched uses porcelain git diff --quiet (diff.ignoreSubmodules, external drivers) instead of plumbing git diff-tree | UNSET | UNSET |
| CON-222 | Task | Ready for testing | Low | CON-185 follow-up: a skipped L29 leg does not change the helper suite's result (reviewer mutants RV-E and RV-F survive) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| CON-223 | Task | Ready for testing | Low | CON-185 follow-up: an ambient FC_L29_CANDIDATES value is honoured silently and can turn L29 into a SKIP | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| CON-224 | Task | Ready for testing | Low | CON-183 follow-up: reviewer mutant RV-C (pwd -P in the consumer-root resolution) survives; add a symlinked consumer-root leg or record it equivalent | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| CON-225 | Task | Queued | Low | fu_b review nit N2: the CON-183 evidence file cites 2 failing checks for M4 at 0ca66af7, the vehicle head gives 6; the bundle head ref was fu-b, not main | UNSET | UNSET |
| CON-226 | Task | Ready for testing | Medium | v73.4 release tooling: tag_and_release, derive release facts, render release entry, killpg guards (vehicle rel734) | UNSET | UNSET |
| CON-227 | Task | In progress | Low | CON-226 follow-up: tests that kill the 7 surviving reviewer mutants T2-T6 (tag_and_release.sh) and D1, D5 (derive_release_facts.sh) | UNSET | UNSET |
| CON-228 | Task | In progress | Low | CON-226 follow-up: derive_release_facts.sh exits 0 with a partial set of facts when a tracker column is missing | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| CON-229 | Task | In progress | Low | CON-226 follow-up: the v73.4 entry template's waiver wording 'recorded operator override' overclaims a decision that may only be relayed | UNSET | UNSET |
| CON-230 | Task | In progress | Low | CON-226 follow-up: FINAL precondition 2 in the v73.4 template must not accept a section 11.4.271 waiver in place of the section 11.4.185 QA confirmation | UNSET | UNSET |
| CON-231 | Task | In progress | Low | CON-226 follow-up: template fixed status/severity keys let a new value at cut time drop silently from the release entry | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| CON-232 | Task | In progress | Low | CON-226 follow-up: the shipped-template smoke case in test_render_release_entry.sh is skipped silently unless RRE_FACTS is set | UNSET | UNSET |
| CON-233 | Task | In progress | Low | CON-226 follow-up: tag_and_release.sh counts gitea publisher exit code 3 as a gap, but rc 3 also covers configuration failures | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| CON-234 | Task | In progress | Low | CON-226 follow-up: review nits n-1 to n-5 (changelog marker count, shellcheck level, --release URL check, fetch stderr, gate text-match false positive) | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| CON-235 | Task | Ready for testing | Low | Full-suite runner: --accept-excluded-change replaces a symlinked excluded-set lock instead of refusing it | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| CON-237 | Task | Queued | Low | tests/test_consumer_required_helper.sh fails when run directly under dash (bash shebang, sourced bash library scripts/lib/safe_rm.sh: Bad substitution); decide fix or document | UNSET | UNSET |
| CON-238 | Task | Queued | Low | Consumer-required helper: L16 pins a NULL-only id register as SKIP; record the direction under section 11.4.201(4) (review cgs6 N6-2) | UNSET | UNSET |
| CON-239 | Task | Queued | Low | Consumer-required helper: L17 pins a leading-space id (' ATM-953') as SKIP, the non-conservative direction under section 11.4.201(4) (review cgs6 N6-2, CR6-2) | UNSET | UNSET |
| CON-240 | Task | Queued | Low | Apply operator decision 'allow and log' for vendor/ trees of undecidable ownership (G4-1, relayed 2026-11-11): treat as third-party by default and record in evidence | UNSET | UNSET |
| CON-241 | Task | Queued | Low | CON-216 follow-up: no test drives the success path of the thread read in _read_ulimit_threads (reviewer mutants RV2 and RV3 survive) | UNSET | UNSET |
| CON-242 | Task | Queued | Low | CON-218/CON-220 follow-up: the census main() message for a KILLED-TIMEOUT ledger entry overstates (says the equivalence proof is false) and the branch is untested | UNSET | UNSET |
| CON-244 | Task | Queued | Low | CON-219 follow-up: the census wording guard uses a closed verb list (reviewer RV6b 'exercises all decision points' passes); record the limit | UNSET | UNSET |
| CON-245 | Task | Queued | Low | CON-216 follow-up: ps with exit 0 and empty output reads as 0 threads (full headroom) in _read_ulimit_threads; optional hardening | UNSET | UNSET |
| CON-246 | Task | Queued | Low | CON-235 follow-up (review M-1): excl_accept opens its temp file lock_path+'.tmp.<pid>' with a plain open that follows a symlink | UNSET | UNSET |
| CON-247 | Task | Queued | Low | CON-235 follow-up (review M-2): a lock reached through a symlinked config/ directory passes the islink check and the lock is never checked as tracked or equal to HEAD | UNSET | UNSET |
| CON-248 | Task | Queued | Low | CON-235 follow-up (review N-1): the full-suite guide should state that a symlink swapped in between the islink check and os.replace is replaced, never written through | UNSET | UNSET |
| CON-249 | Task | Queued | Low | CON-033 M5: owed anchors seam (regenerate_if_stale + index_commit_seam + post_update index freshness) | UNSET | UNSET |
| CON-250 | Task | Queued | Low | CON-033 RM1: land the review-round budget boundary suite | UNSET | UNSET |
| CON-251 | Task | Queued | Low | CON-033: regenerate the review_record sub-clause kill ledger under the new sweep name, and schedule the sweep | UNSET | UNSET |
| CON-253 | Task | Queued | Low | kedge gitlink removal: operator ratification (section 11.4.122) | UNSET | UNSET |
| CON-254 | Bug | Queued | Medium | select_sample: stale mutation anchor SS_N3_negative_gap_retroactive | UNSET | UNSET |
| CON-255 | Bug | Reopened | Medium | fc_timer_run keeps a caller's ignored INT/QUIT only for the 'SIGINT' trap -p spelling; posix mode prints 'INT' (review R2-F1) | UNSET | UNSET |
| CON-257 | Bug | Reopened | Medium | review_record suites that skip proof legs print NOTE SKIPPED and exit 0, read as PASS (review R2-F3) | UNSET | UNSET |
| CON-261 | Bug | Queued | Medium | test_review_record_backfill_evidence_r2_regression.sh exits 2 when run as sh (its shebang), on main 9eea893 too | UNSET | UNSET |
| CON-262 | Task | In progress | Low | Wider SKIP class: suites and runners that print SKIP but exit 0, and run_all.sh labels exit 77 FAIL | UNSET | UNSET |
| CON-263 | Task | Operator-blocked | Low | CON-033 round 4: accept two excluded-lock rows (review_record_guard_analyzer.py, sweep_review_record_subclauses.sh) | UNSET | UNSET |
| CON-264 | Task | Queued | Low | CON-033: run the review_record R4-CAP proof legs on a schedule (they SKIP when TMPDIR is under a home directory) | UNSET | UNSET |
| CON-265 | Task | Ready for testing | Medium | CON-033 round 4 (structural): path-resolution and store-tier class fixed against a kernel oracle; the R4-CAP legs run on this host | UNSET | UNSET |
| CON-266 | Task | Queued | Low | CON-033 R7-M1: extend mutate_tier_legs.py to the module constants the tier reads and to cmd_gate's consumption of the tier result, and cross-check the call-site census against an independent token count | UNSET | UNSET |
| CON-267 | Task | Queued | Low | CON-033 R7-M2: self-test RED for mutate_tier_legs.py (a planted survivor must make it exit 1; a generator that drops mutation kinds must be noticed) | UNSET | UNSET |
| CON-268 | Task | Queued | Low | CON-033 R7-N1: mutate_tier_legs.py --keys must compute equivalence-key staleness against the full enumeration, not the filtered list | UNSET | UNSET |
| CON-290 | Bug | Queued | Medium | full-suite runner: tree_state hashes ignored files in the root only, so an ignored write inside a submodule is not detected (CON-030 review r3 H4) | UNSET | UNSET |
| CON-291 | Bug | Queued | Low | full-suite runner: tree_ident splits git status and submodule status output with str.splitlines() (CON-030 round 4 class sweep, no verdict effect) | UNSET | UNSET |
| CON-292 | Bug | Queued | Medium | full-suite runner: the resume context omits --timeout and the --env-extra variables, so a changed timeout or variable value reuses an earlier verdict (CON-030 review r4 K4) | UNSET | UNSET |
| CON-293 | Bug | Queued | Medium | full-suite runner self-test: one run lost files from its own mktemp tree mid-run (8 FAIL, cause unknown, re-run passed) | none — UNREPRODUCED | not-started |
| CON-294 | Bug | Queued | Low | full-suite runner: guide census near-marker test does not cover blank glyphs or look-alike letters that are not Default_Ignorable (CON-030 review r7 H3) | UNSET | UNSET |
| CON-295 | Task | Queued | Low | full-suite runner guide and test comment overstate the range-drop detection of section 2e (CON-030 review r8 N1) | UNSET | UNSET |
| CON-296 | Task | Queued | Low | full-suite runner self-test oracle shares the engine formula; compare marker_ignorable with the perl-derived set (CON-030 review r8 N2) | UNSET | UNSET |
| CON-297 | Task | Queued | Low | full-suite runner self-test NEG control does not prove the BAD comparison path can see a dropped range (CON-030 review r8 N3) | UNSET | UNSET |
| CON-298 | Task | Queued | Low | full-suite runner mutation table should adopt reviewer mutants M8c and M8b as rows (CON-030 review r8 N4) | UNSET | UNSET |
| CON-299 | Task | Queued | medium | land_vehicle lander: land reviewed vehicle bundles onto main of every upstream (scripts/release/land_vehicle.sh) | UNSET | UNSET |
| CON-301 | Task | Queued | Low | CON-234 follow-up: tag_and_release.sh prints the GitHub repository id returned by gh api without checking that it is a number | UNSET | UNSET |
| CON-302 | Task | Queued | Low | CON-234 follow-up: known limits of the redact-then-cut helper (parameter value with a raw blank or & # ; quote < >, a credential split over two lines, a bare-word secret) | UNSET | UNSET |
| CON-303 | Task | Queued | Low | CON-234 follow-up: the SIGINT trap of the release scripts is not exercised by a test | UNSET | UNSET |
| CON-304 | Task | Queued | Medium | CON-234 follow-up (J7): a guard that refuses pkill / killall / pgrep -f driven signals in agent sessions | UNSET | UNSET |
| CON-305 | Bug | Queued | Low | Incident (J7): unscoped pkill -f "sleep 30" -P 1 run by the round-4 release-tooling fixer; effect UNKNOWN | UNSET | UNSET |
| CON-306 | Task | Queued | Low | CON-234 follow-up: release scripts run network commands unbounded when timeout(1) is absent | UNSET | UNSET |
| CON-307 | Task | Queued | Low | CON-234 follow-up: after SIGKILL the release scripts leave their 0700 run directory (release notes, local stderr) | UNSET | UNSET |
| CON-308 | Task | Queued | Low | CON-234 follow-up: limits of the round-6 channel census (static instrument; runtime recorders only for the publisher) | UNSET | UNSET |
| CON-309 | Task | Queued | Low | CON-234 follow-up: rc_env_lockdown drops proxy variables, so the release scripts cannot reach a remote through a proxy | UNSET | UNSET |
| CON-310 | Task | Queued | Low | CON-234 follow-up (L7): a remote URL with an ssh user name or a token in its query string is not refused by the release scripts | UNSET | UNSET |
| CON-311 | Task | Queued | Low | Follow-up of CON-234 L5: 35 scripts outside tests/release trap INT or TERM with a cleanup handler that does not exit, so the script runs on after the signal | UNSET | UNSET |
| CON-315 | Task | Queued | Low | Follow-up filing wave 2026-11-15: register the approved review follow-ups through the engine (deduplicated per section 11.4.214) | UNSET | UNSET |
| CON-316 | Task | Queued | Low | Security scripts R4-1: forge branch-protect keys-file mode check is untested for mode 0604 (reviewer mutant V9 survives) | UNSET | UNSET |
| CON-317 | Task | Queued | Low | Security scripts R4-2: the '.netrc is not used' claim of the forge branch-protect script has no test (mutant V7 survives) | UNSET | UNSET |
| CON-318 | Task | Queued | Low | Security scripts R4-3: the test-only loopback exception is wider than documented (mutants V3, V13) | UNSET | UNSET |
| CON-319 | Task | Queued | Low | Security scripts R4-4: mutant V15 is probably equivalent; record the equivalence proof or add a killing test | UNSET | UNSET |
| CON-320 | Task | Queued | Low | Security scripts R4-5: re-run part 1 of the round-3 mutant set on the final tree | UNSET | UNSET |
| CON-321 | Task | Queued | Low | Security apply: record the second evidence leg on the next ordinary push | UNSET | UNSET |
| CON-322 | Task | Queued | Medium | Codeberg: force-push blocking cannot be read back (Forgejo 17.0.0 has no enable_force_push field) | UNSET | UNSET |
| CON-323 | Task | Queued | Low | Terminator: verify the GitHub Actions disable leg and that Dependabot runs stop | UNSET | UNSET |
| CON-324 | Task | Queued | Low | Terminator Dependabot change: mint a real id for the placeholder trailer CON-PENDING-TERMINATOR-DEPENDABOT (commits 347db45, 19fe5a7) | UNSET | UNSET |
| CON-325 | Bug | Queued | Medium | Host tmux scope hits pids.max=6000 repeatedly (pids.events max 285 to 380); uutils sort/comm fail with EAGAIN | none — UNREPRODUCED | not-started |
| CON-326 | Bug | Queued | Medium | llmctl svc_hook gate depends on /dev/shm ownership and leaves a failed unit that does not heal itself | none — UNREPRODUCED | not-started |
| CON-327 | Task | Queued | Low | llmctl-llama@decide-kev-08b: identify the sender of SIGTERM behind the about 82 s start/stop cycles | UNSET | UNSET |
| CON-328 | Bug | Queued | Medium | Jev gate: an uppercase HTTPS:// JEV_BASE_URL sends the decision body without the key pin to an unpinned origin (jev-gate.sh:353,454,466) | none — UNREPRODUCED | not-started |
| CON-329 | Bug | Queued | Low | Jev MCP: JEV_MCP_MAX_ATTEMPTS of 0 or less means 1 attempt while the gate maps the same values to 3 (jev_mcp.py:452 vs jev-gate.sh:444) | none — UNREPRODUCED | not-started |
| CON-330 | Task | Queued | Low | Jev toolkit tests: the default-value tests are one-sided, a larger default passes (mutants X03, X07, X09 survive) | UNSET | UNSET |
| CON-331 | Task | Queued | Low | Jev toolkit CHANGELOG over-claims the round-3 test coverage (request timeouts have no non-integer case) | UNSET | UNSET |
| CON-332 | Task | Queued | Low | Jev toolkit: the CMA_JEV_LIVE=1 default cites an operator decision of 2026-11-12 that cannot be resolved | UNSET | UNSET |
| CON-333 | Task | Queued | Low | fix227 honest limit N-2: under a client 'SendEnv *' the base-list values of the release scripts reach the network child undeclared | UNSET | UNSET |
| CON-334 | Bug | Queued | Low | Git identity guard F4: git autostash and rebase --root write commits with the config identity | none — UNREPRODUCED | not-started |
| CON-335 | Task | Queued | Low | Git identity guard F5: a carried placeholder author passes the PreToolUse mode (git am); only the git hooks catch it | UNSET | UNSET |
| CON-336 | Task | Queued | Low | Git identity guard F6: raw object writers (hash-object -t commit, mktag) are not in guide section 8, and the tag tagger is unchecked | UNSET | UNSET |
| CON-337 | Task | Queued | Low | Git identity guard F7: the guide's 'pull' class row disagrees with the code (--squash, --no-commit, pull.rebase) | UNSET | UNSET |
| CON-338 | Task | Queued | Low | Git identity guard F8: the class-table ground-truth script cited at guide line 113 is not in the repository | UNSET | UNSET |
| CON-339 | Task | Queued | Low | Git identity guard F9/F10: conservative-refusal wording; option table version GIT_OPT_VERSION is never compared with the running git | UNSET | UNSET |
| CON-340 | Task | Queued | Low | Git identity guard F11-F13 test gaps: rebase --continue (RV5), am --continue/--skip, tag -s/--sign (RV8), fallback word list (RV16) | UNSET | UNSET |
| CON-341 | Task | Queued | Low | Git identity guard: the identity source is the hook environment, not the Bash tool shell | UNSET | UNSET |
| CON-342 | Task | Queued | Low | Git identity guard survey: the 100-command sample rerun of r5 (64/100) is not reproduced; only 63 refusals were kept | UNSET | UNSET |
| CON-343 | Bug | Queued | Low | Git identity guard: a git command assembled from split variables (a=g; b=it; nice $a$b $c$d) is not recognised | none — UNREPRODUCED | not-started |
| CON-344 | Task | Queued | Low | Git identity guard: bash 3.2 decodes \c?, \c\\ and a trailing \c differently from the bash-5 value the guard uses | UNSET | UNSET |
| CON-345 | Task | Queued | Low | Lander round-2 nits: re-verify which of R2-F3, R2-F7 and R2-F10 are still open in scripts/release/land_vehicle.sh | UNSET | UNSET |
| CON-346 | Task | Queued | Low | Lander R2-F12: confirm the lander test's recursive deletes all go through safe_rm_rf (section 11.4.287(B)) | UNSET | UNSET |
| CON-347 | Bug | Queued | Low | Lander R7-C: LAND_VEHICLE_EXEC=$$ with exec bash -O nocasematch skips the clean re-run; an exported function 'env' blinds lv_dirty_env | none — UNREPRODUCED | not-started |
| CON-348 | Task | Queued | Low | Lander R7-M: add probe Q02 (case-insensitive newness check) | UNSET | UNSET |
| CON-349 | Task | Queued | Low | Lander R7-S: the static T5 force-push grep misses "+$local_main:..."; add a behavioural push-argv guard (also round-2 R2-F13, mutant N01) | UNSET | UNSET |
| CON-350 | Bug | Queued | Low | Lander R7-N: newness greps at land_vehicle.sh lines 721, 723 and 813 fail open on grep exit status 2 | none — UNREPRODUCED | not-started |
| CON-351 | Task | Queued | Low | Lander: a gitlink to a commit that exists on no remote lands (scenario A8); state the limit in the header | UNSET | UNSET |
| CON-352 | Task | Queued | Low | Installer timeout census refuses equivalent trap spellings (SIGTTIN SIGTTOU, "", reversed order; mutant RM-6) | UNSET | UNSET |
| CON-353 | Task | Queued | Low | Installer timeout census: the evidence tool census_new.py.txt differs from the census in the test; README sections 1 and 6 disagree (9 census-only sites) | UNSET | UNSET |
| CON-354 | Task | Queued | Low | scripts/label-sync/render/statusline.sh:91 sets the TTIN/TTOU ignore for head -n 1 too | UNSET | UNSET |
| CON-355 | Bug | Queued | Low | Installer lock pid read: check-then-open race in hi_lock_pid and up_lock_pid ([ -f ] && [ ! -L ] then timeout 5 head -c 20) | none — UNREPRODUCED | not-started |
| CON-356 | Task | Queued | Low | 1972 python3 invocations without -I repo-wide: classify each site and add a census gate | UNSET | UNSET |
| CON-357 | Bug | Queued | Low | cm_installer_no_push_no_force.sh reports SOURCE-FAILED on a relative --file | none — UNREPRODUCED | not-started |
| CON-358 | Task | Queued | Low | Timeout sites the installer census cannot see: binaries, submodule installers, run-time names and extensionless scripts | UNSET | UNSET |
| CON-359 | Task | Queued | Low | fix227 G2: C43b's label 'every caller-started git visible' is stronger than its needle (mutant RM9 survives C43b) | UNSET | UNSET |
| CON-360 | Task | Queued | Low | fix227 G3: N5b proves final_exit exists, not that the real end path calls it (mutant RM6 survives); RTM_EXIT_SELFTEST should print a marker | UNSET | UNSET |
| CON-361 | Task | Queued | Low | fix227 G4: c43 tools hard-code the scratch path; landing_gate14.sh has no standing test (LG2 survives); landing output outside the tree | UNSET | UNSET |
| CON-362 | Task | Queued | Low | fix227 K8 N2 accepts the loop-guard mutant B2 under a soft descriptor limit of 1024; count the passes | reproduced-live — REPRODUCED | root-cause-found-with-evidence |
| CON-363 | Task | Queued | Low | Installer SIGPIPE scanner false negatives: until read, while read ... && cond, od -N, xxd -l, jq input, tee >(early-exit) | UNSET | UNSET |
| CON-364 | Task | Queued | Low | Installer test_round8: the stale index.lock branch (a5ee2ab4) is never exercised (M9 survives); the pgid==pid guard has no needle | UNSET | UNSET |
| CON-365 | Bug | Queued | Low | Installer hi_reset_shell_state does not reset globskipdots or varredir_close | none — UNREPRODUCED | not-started |
| CON-366 | Task | Queued | Low | Installer SIGPIPE round-2 evidence directory is not linked from README or CHANGELOG (section 11.4.212) | UNSET | UNSET |
| CON-367 | Bug | Queued | Low | restore-created-at applier: a backslash in evidence_file gives a false BLIND (sha256sum escaping plus cut -c1-64) | none — UNREPRODUCED | not-started |
| CON-368 | Bug | Queued | Low | restore-created-at: whitespace normalisation differs between the applier and the engine (TrimSpace), giving exit 1 instead of BLIND | none — UNREPRODUCED | not-started |
| CON-369 | Task | Queued | Low | Engine created_at round 4 nits: MV12 text wrong, fileSHA256 unnamed, a refusal-table test missing from CENSUS_TESTS, tail -1, missing BLIND line on mkdir failure | UNSET | UNSET |
| CON-370 | Bug | Queued | Low | restore-created-at: --root / gives the glob //* and every row reads BLIND | none — UNREPRODUCED | not-started |
| CON-371 | Bug | Queued | Low | restore-created-at: the plan is read with IFS=$'\t', which collapses empty columns | none — UNREPRODUCED | not-started |
| CON-372 | Bug | Queued | Low | fastcycle_sibling_search_test.go leaves a wi-fastcycle-siblingsearch-bin-* temp dir behind | none — UNREPRODUCED | not-started |
| CON-374 | Bug | Queued | Low | Destructive-path guard allows a shell fed from a function body (f() ( sh ); echo P \| f 2>x, S08b) | none — UNREPRODUCED | not-started |
| CON-375 | Bug | Queued | Low | Destructive-path guard: "${x:-'}" is parsed differently than by an outer dash (A01) | none — UNREPRODUCED | not-started |
| CON-376 | Task | Queued | Low | Retest C-5/C-7: traceability and temp-dir leaks of test_check_deps (leaked=6) and repo_verify (leaked=2) | UNSET | UNSET |
| CON-377 | Task | Queued | Low | CON-030 merge 66ad6efe follow-ups: M1 run the mutation table on the merged engine, M2 CHANGELOG entry and re-mint map, N1-N3 | UNSET | UNSET |
| CON-378 | Task | Queued | Low | fix216 follow-ups F2 (CON-185 Verification line expects rc 0 where rc 77 is now by design) and F7 (CON-216 is Type Task although a source defect was fixed) | UNSET | UNSET |
| CON-380 | Task | In progress | Medium | v73.4 wrap-up: CHANGELOG first heading and release record for the cut (tag_and_release preflight requires the heading) | UNSET | UNSET |
| CON-381 | Task | Queued | Medium | v73.4: the section 11.4.40 --include-heavy retest and section 11.4.185 confirmation of the v73.4 candidate are owed (retest not yet run on the cut) | UNSET | UNSET |
| CON-382 | Task | In progress | Medium | v73.4 waiver: record the section 11.4.271 waiver (authoriser, expiry, source) and fix the draft wording 'relaxes (L7)' | UNSET | UNSET |
| CON-383 | Task | Queued | Medium | v73.4: the release template amendment conflicts with fix227 and is neither landed nor reviewed | UNSET | UNSET |
| CON-384 | Task | Queued | Medium | v73.4: the vasic-digital GitHub mirror release API returns 404 (record as a GAP and re-check at tag time) | UNSET | UNSET |
| CON-385 | Task | Queued | Medium | v73.4: register the audit-3 follow-ups M1-M7 and N1-N4 as tracked items | UNSET | UNSET |
| CON-386 | Bug | Queued | Low | A tests/jev/fixtures/jev_server.py process outlives its test (observed alive for about 4 h under systemd --user) | none — UNREPRODUCED | not-started |
| CON-387 | Task | Queued | Low | Restore CON-308's created_at when the tracker-intake vehicle lands (deliberately not applied with CON-243 in 464cd498) | UNSET | UNSET |
| CON-388 | Task | Queued | Low | Follow-up filing wave 2 2026-11-15: register the follow-ups the audit found missing (installer SIGPIPE r2 F2/F6, engine created_at register drafts) | UNSET | UNSET |
| CON-389 | Task | Queued | Low | Installer SIGPIPE scanner: a backtick command substitution inside an assignment makes the lexer report 'cannot lex' (rc 2, BLIND) for the whole file | UNSET | UNSET |
| CON-390 | Task | Queued | Low | Reviewer-process incident (SIGPIPE r2 F6): a sed range evaluated with empty SB/REPO/INSTALLER variables wrote to / (every write refused, no damage); harden extraction scripts and briefs | UNSET | UNSET |
| CON-391 | Bug | Queued | Medium | workable-items engine: an unchanged sync db-to-md then md-to-db round trip rewrites description on 38 rows and sets severity to NULL on 3 rows (silent data loss) | none — UNREPRODUCED | not-started |
| CON-392 | Task | Queued | Low | Decide the 226 tracker rows whose created_at is later than their first item_history event (restore with restore-created-at, or record why not) | UNSET | UNSET |
| CON-393 | Task | Queued | Low | CON-243 is restored to its Opened time but its same-second siblings CON-242 and CON-244 keep 15:38:57 (created_at non-uniform) | UNSET | UNSET |
| CON-394 | Task | Queued | Low | restore-created-at: evidence is checked only against the sha256 the caller names; read it from a committed git blob so a hand-built evidence file is refused | UNSET | UNSET |
| CON-395 | Bug | Queued | Low | workable-items: group set --item, repair-bodies, version-tags and sync md-to-db write no item_history rows | none — UNREPRODUCED | not-started |
| CON-396 | Bug | Queued | Medium | workable-items: close drops forensic_anchor, closure_criteria, composes_with, parent_atm_id, session_ref, version_tags; sync md-to-db drops destination, logic_group, parent_atm_id, session_ref, version_tags and resets last_modified | none — UNREPRODUCED | not-started |
| CON-397 | Task | Queued | Low | Tracker-intake vehicle b48091ea holds duplicated Obsolete history rows (ids 592/593, 614/615, 616/617); dedupe before or at its landing | UNSET | UNSET |
| CON-398 | Bug | Queued | Low | workable-items: subtask add and subtask status are not dispatched by main() | none — UNREPRODUCED | not-started |
| CON-400 | Task | Queued | Low | restore-created-at --dry-run needs write access to the live database (opens it like a real run) | UNSET | UNSET |
| CON-401 | Task | In progress | Medium | Security hardening scripts: forge branch protection (force-push and deletion of main), GitHub Actions inventory and pinned disable, read-only history secret scan (landed from the security-scripts vehicle, review r4 GO-with-follow-ups) | UNSET | UNSET |
| CON-402 | Bug | Ready for testing | High | Ambient git variables (GIT_DIR, GIT_INDEX_FILE and the rest of the 14-name class) redirect a write into a foreign repository: whole class closed with a closed-world census over every tracked code file (landed from the gitenv vehicle rounds 1-4, review r4 GO-with-follow-ups)  **Verification:** provisional (section 11.4.290) -- job: bash tests/test_git_env_class.sh -- checks: tests/test_git_env_class.sh pass=218 fail=0 skip=1 rc=0 -- layer: host-only plus gate-logic -- target: host, repo checkout -- artifact: merge 23fa04b6 -- due: 2026-12-29 -- note run at 23fa04b6; the census python3 -I scripts/validation/git_env_class_census.py printed PASS members=1342 hermetic=1095 exempt=247 unscrubbed=0 (RED was unscrubbed=18 at 0b7abe25); PR 95 review GO-with-follow-ups on f7745ba7 whose tree equals landed 5996ae61. Evidence: docs/qa/trackref_2026_12_22/test_git_env_class.log sha256 47f7d24f9c5479bd389e6a32d90fbdf03f06802d832ec10ec643d5a7577d091c | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| CON-403 | Task | Queued | Medium | git-env census: pinned-fixture rows are not checked against the file (a live gate or a new writer can be exempted by a row alone) | UNSET | UNSET |
| CON-404 | Task | Queued | Low | git-env census: placement of an own (LEGACY) scrub is not checked (reviewer mutant R505 survives) | UNSET | UNSET |
| CON-405 | Task | Queued | Low | git-env scrub lines moved 4 of 33 shellcheck directives: 3 disables became file-wide (56 findings hidden), 1 source= directive lost (SC1091) | UNSET | UNSET |
| CON-406 | Task | Queued | Low | Stale SHA256SUMS line docs/qa/engine_created_at_2026_11_13/round2 test_apply_restore_plan.sh after the git-env scrub | UNSET | UNSET |
| CON-407 | Task | Queued | Low | git-env census: no-git-execution rows are checked for writes only (a git read passes, R508); redact_cut.sh row wording imprecise | UNSET | UNSET |
| CON-408 | Bug | Queued | Low | workable-items Go reads under an ambient GIT_DIR read the wrong repository (closure_seam.go fingerprint, db.go timer fingerprint, version_tags.go) | UNSET | UNSET |
| CON-409 | Task | Queued | Medium | Release-tooling mutation suite: about 206 of 383 mutants carry no kill verdict on the merged tree; full run owed before the next release tag | UNSET | UNSET |
| CON-410 | Task | Queued | Low | git-env class scope note: GIT_CONFIG_COUNT/KEY/VALUE and GIT_CONFIG_PARAMETERS stay outside the 14-name class; core.hooksPath injection not measured | UNSET | UNSET |
| CON-412 | Feature | In progress | Medium | Multi-forge release tool: one REST-over-curl entry point (scripts/forge/forge.sh) for GitHub, GitLab, Codeberg, git.m3w.org, GitFlic and GitVerse releases, with live read-only evidence (landed from the multiforge vehicle, rounds 1-4, review r4 GO-with-follow-ups) | UNSET | UNSET |
| CON-413 | Task | Queued | Low | forge tests: U3 (fg_scrub multi-line) compares substrings only; reviewer mutants V2 and V3 survive | UNSET | UNSET |
| CON-414 | Task | Queued | Low | forge live evidence docs/qa/multiforge_2026_11_12 predates the tool fingerprint: re-run live_probe.sh on the landed main | UNSET | UNSET |
| CON-415 | Task | Queued | Low | multiforge landing doc nits: REPLAY GIT_DIR wording, review citation, replay.sh dedupe by title only, guide/manual/FAQ Last modified order, lib.sh lock note | UNSET | UNSET |
| CON-416 | Bug | In progress | Medium | GitLab release of a --prerelease cut looked final: mark it by title and description, --no-update, optional released_at, read back through nt (glpre) | UNSET | UNSET |
| CON-417 | Bug | In progress | Medium | v73.4 entry template asserted the retest never ran and let (L7) ride open: retest_statement key verdict-checked by the renderer, (L7) wording corrected (reltpl) | UNSET | UNSET |
| CON-418 | Task | Queued | Low | CON-416 follow-up: the GitLab notes-write failure path (GL_NOTES_OK=0, FAIL 'not attempted') has no test; reviewer mutant X1b survives | UNSET | UNSET |
| CON-419 | Task | Queued | Low | CON-416 follow-up: read-back parsing guards untested (first-line trim, multi-value JSON, trailing junk after an ISO released_at); reviewer mutants X6, X7, X10 survive | UNSET | UNSET |
| CON-420 | Task | Queued | Low | CON-417 follow-up: template wording guards are fixed-phrase greps; '(L7) is waived' (X12) and a false 'manual-QA confirmation is recorded' (X13) pass the suite | UNSET | UNSET |
| CON-421 | Bug | Queued | Low | CON-417 follow-up: retest_statement is checked by verdict token only; a hand-written PASS-FULL with no log makes the entry read (L6) closed | UNSET | UNSET |
| CON-422 | Task | Queued | Low | CON-416/CON-417 follow-up nits: GL_HOST post-strip check is dead defence (X3), create vs read-back host resolution, leading-whitespace retest_statement untested (X11) | UNSET | UNSET |
| CON-424 | Task | Queued | Medium | history_secret_scan.sh exact-match pass: values shorter than 12 characters are not searched | UNSET | UNSET |
| CON-426 | Task | Queued | Low | CON-423/CON-424: schedule the background verification job and move to the PROVISIONAL-DONE form with a Verification line (review F2) | UNSET | UNSET |
| CON-427 | Task | Queued | Low | CON-423 evidence: the reproduction tier and the evidence-class wording do not match (review F3) | UNSET | UNSET |
| CON-429 | Task | Queued | Low | CON-423 docs: the deadlock threshold wording (a few thousand blobs) is host-dependent (review F5) | UNSET | UNSET |
| CON-430 | Task | In progress | Low | CON-423 tests: reviewer mutants RV4, RV5, RV6 and RV16 survive the deadlock and history-scan suites (review F6/F7) | UNSET | UNSET |
| CON-431 | Bug | Queued | Low | codegraph_mcp_health.py: stderr=PIPE is never read while the session runs (bounded deadlock risk) | UNSET | UNSET |
| CON-432 | Bug | Queued | Low | test_review_record_gate_authority_r3_regression.sh:423 writes ev.bytes into a fifo before the reader starts (bounded deadlock shape) | UNSET | UNSET |
| CON-433 | Bug | Queued | Low | scripts/forge/lib/credentials.sh: bracket ranges and classes in bash regexes are locale-dependent (no LC_ALL=C) (review I1) | UNSET | UNSET |
| CON-434 | Bug | Queued | Low | tests/release/test_tag_and_release.sh C49: a /proc stderr race makes the case output nondeterministic (review) | UNSET | UNSET |
| CON-435 | Bug | Ready for testing | medium | scripts/gitleaks/gitleaks_run_scan.sh: gitleaks detect over the full history never exports GIT_NO_REPLACE_OBJECTS, so a replace ref can hide a secret (CON-425 review F1)  **Verification:** provisional (section 11.4.290) -- job: bash tests/security/test_gitleaks_run_scan_replace.sh -- checks: tests/security/test_gitleaks_run_scan_replace.sh pass=8 fail=0 rc=0 -- layer: host-only plus gate-logic -- target: host, repo checkout -- artifact: main@23fa04b6 -- due: 2026-12-29 -- note run with the pinned gitleaks 8.30.1 (env GLRS_GITLEAKS); R8 SKIP because the real binary does not log its environment; the mutation suite GM1-GM8 was not re-run; sha256 of the binary matches docs/qa/gitleaks_replace_2026_11_16. Evidence: docs/qa/trackref_2026_12_22/con435.log sha256 de84a79af88fb1db8890b194353de8ed8903d1b9d54821c4e60d0e01898c5657 | reproduced-live — REPRODUCED | root-cause-found-with-evidence |
| CON-439 | Task | Queued | low | CON-425 tests: reviewer mutant RVA6 (replace-ref count by grep instead of wc -l) survives the replace suites (review F5) | UNSET | UNSET |
| CON-440 | Task | Queued | low | CON-425 tests: reviewer mutant RVA5 (remote index regex r[0-9]+ narrowed to r[0-9]) survives (review F6) | UNSET | UNSET |
| CON-441 | Task | Queued | low | CON-425 tests: reviewer mutants RVA4 (unanchored refs/replace match) and RVA18 (refs/fetched/ narrowed to refs/fetched/r1/) survive (review F7) | UNSET | UNSET |
| CON-442 | Task | Queued | low | history_secret_scan.sh: decide whether harmless replace refs need an accept-list (CON-425 review F8, operator decision) | UNSET | UNSET |
| CON-444 | Task | In progress | Medium | land_vehicle drift step 6b: untested failure branches (D9 timeout, D10 BLIND exit 2, D11 moved main, D12 log present) and surviving reviewer mutants R01, R02, R03, R07 | reproduced-host-fixture — REPRODUCED | root-cause-found-with-evidence |
| CON-445 | Task | Queued | Low | codegraph test suite: a T4 SKIP is invisible in the SUMMARY line and an unexpected SKIP exits 0 (lib_test t_finish has no skip count) | UNSET | UNSET |
| CON-446 | Bug | Ready for testing | Medium | land_vehicle publish step 6b runs the drift-check scripts from the vehicle head, so a vehicle can weaken the check it is judged by  **Verification:** provisional (section 11.4.290) -- job: bash tests/release/test_con446_516_517.sh; bash tests/release/test_pr_landing_check.sh; bash tests/release/test_tag_and_release.sh -- checks: tests/release/test_con446_516_517.sh pass=128 fail=0 rc=0; tests/release/test_pr_landing_check.sh pass=33 fail=0 rc=0; tests/release/test_tag_and_release.sh pass=552 fail=0 rc=0 -- layer: host-only plus gate-logic -- target: host, repo checkout -- artifact: merge b73e8976 -- due: 2026-12-29 -- note run at 23fa04b6 on the host; PR 91 review GO-with-follow-ups on 1871545b; scoped-out class CON-PENDING-CON446-CHECK-ROBUSTNESS; reproduction UNREPRODUCED (nothing live-reproduced) and investigation UNSET, so reproduction debt. Evidence: docs/qa/trackref_2026_12_22/test_con446_516_517.sh.log sha256 469d75eba5351c485df8c610c922b53398018791b27001bf15c96686ae96c0ce; docs/qa/trackref_2026_12_22/test_pr_landing_check.sh.log sha256 167635f87bb29972a1a71e7e58f1a0f2fa0ef577e6cf979f4483224219c4afd6; docs/qa/trackref_2026_12_22/test_tag_and_release.sh.log sha256 2c3e8f39311d3e1548c886e27d666604b057620505ec67d008b0491d385a0aa9 | none — UNREPRODUCED | UNSET |
| CON-447 | Task | Queued | Low | drift-seam review nits n1-n3: T4 margin flake, topology_unsupported vs artifact_not_yet_built wording, undocumented FAIL-script-missing branch | UNSET | UNSET |
| CON-448 | Bug | In progress | Low | test_tripwire.sh T4 hard-coded --min-gib 400 and could not trip on a volume with more than 400 GiB free (audit F7) | UNSET | UNSET |
| CON-449 | Bug | In progress | Low | scanner_gate_false_positive_repairs_test.sh e2e canon legs FAILed when superspec/open_design are not checked out (audit F10) | UNSET | UNSET |
| CON-451 | Task | Queued | Medium | CON-402 made two guard-viability mutants blind: test_repo_verify_red.sh round-5 env strip and test_custody_sweep_r8_regression.sh R8-I2 (audit F2/F3) | UNSET | UNSET |
| CON-452 | Task | Queued | Low | test_guard_destructive_paths.sh: 4 cases (R4/R6 I1, R6 M2) FAIL under the full-suite runner's fresh HOME, PASS with the real HOME (audit F9) | UNSET | UNSET |
| CON-454 | Bug | Queued | Medium | gitleaks_run_scan.sh: gitleaks detect reads history without -m, so a secret added only in a merge commit (evil merge) is missed (CON-435 review F1) | UNSET | UNSET |
| CON-455 | Bug | Queued | Medium | gitleaks_run_scan.sh: .git/info/grafts and .git/shallow in the scanned repository hide history; GIT_NO_REPLACE_OBJECTS does not disable them (CON-435 review F2) | UNSET | UNSET |
| CON-456 | Bug | In progress | Medium | workable-items add accepts a placeholder id with a second hyphen (CON-PENDING-x2) that the Markdown round trip drops (heading regex [A-Z]{3}-[0-9A-Za-z]+) (CON-435 review F3) | reproduced-live — REPRODUCED | root-cause-found-with-evidence |
| CON-457 | Task | Queued | Low | CON-435 tests: the fake gitleaks scanner ignores --log-opts, so mutant RM6 survives the fake-scanner suite (CON-435 review F4) | UNSET | UNSET |
| CON-458 | Task | Queued | Low | CON-435 tests: no case asserts the scanned repository, refs/replace included, is unchanged after the scan (mutant RM15 survives) (CON-435 review F5) | UNSET | UNSET |
| CON-459 | Task | Queued | Low | CON-435 class census covers replace refs only, not grafts, shallow, attributes or textconv (CON-435 review F6) | UNSET | UNSET |
| CON-460 | Task | Queued | Medium | v73.5: land or retire the parked ref wip/continue-20261105/atm1217-replace (class D, work not on main) | UNSET | UNSET |
| CON-461 | Task | Queued | Medium | v73.5: land or retire the parked ref wip/review-pending-20261014/atm1217-r3-20261013 (class D, work not on main) | UNSET | UNSET |
| CON-462 | Task | Queued | Medium | v73.5: land or retire the parked ref wip/review-pending-20261014/atm1217-r4-20261013 (class D, work not on main) | UNSET | UNSET |
| CON-463 | Task | Queued | Medium | v73.5: land or retire the parked ref wip/review-pending-20261014/atm1217-r5-20261013 (class D, work not on main) | UNSET | UNSET |
| CON-464 | Task | Queued | Medium | v73.5: land or retire the parked ref wip/review-pending-20261014/atm1217_r6 (class D, work not on main) | UNSET | UNSET |
| CON-465 | Task | Queued | Medium | v73.5: land or retire the parked ref wip/review-pending-20261014/atm1217_r7 (class D, work not on main) | UNSET | UNSET |
| CON-466 | Task | Queued | Medium | v73.5: land or retire the parked ref wip/review-pending-20261014/atm1217_r8 (class D, work not on main) | UNSET | UNSET |
| CON-467 | Task | Queued | Medium | v73.5: land or retire the parked ref wip/review-pending-20261014/atm1217_r9 (class D, work not on main) | UNSET | UNSET |
| CON-468 | Task | Queued | Medium | v73.5: land or retire the parked ref wip/continue-20261105/census-followups (class D, work not on main) | UNSET | UNSET |
| CON-469 | Task | Queued | Medium | v73.5: land or retire the parked ref wip/evidence-con017-94a1d28 (class D, work not on main) | UNSET | UNSET |
| CON-470 | Task | Queued | Medium | v73.5: land or retire the parked ref wip/preserve-20261115/agentlabel_r7 (class D, work not on main) | UNSET | UNSET |
| CON-471 | Task | Queued | Medium | v73.5: land or retire the parked ref wip/preserve-20261115/issuerule_r7 (class D, work not on main) | UNSET | UNSET |
| CON-472 | Task | Queued | Medium | v73.5: land or retire the parked ref wip/preserve-20261115/stash2_anchors_11_4_205_206 (class D, work not on main) | UNSET | UNSET |
| CON-473 | Task | Queued | Medium | v73.5: land or retire the parked ref wip/review-pending-20261014/held_precheck-gate-20261012 (class D, work not on main) | UNSET | UNSET |
| CON-474 | Task | Queued | Medium | v73.5: land or retire the parked ref wip/review-pending-20261014/atm1041-v4-r7-20261013 (class D, work not on main) | UNSET | UNSET |
| CON-475 | Task | Queued | Medium | v73.5: land or retire the parked ref wip/continue-20261105b/ownership-wave2-r2 (class D, work not on main) | UNSET | UNSET |
| CON-476 | Task | Queued | Medium | v73.5: resume or retire the parked guard vehicle case-alt (destructive-path guard) | UNSET | UNSET |
| CON-477 | Task | Queued | Medium | v73.5: resume or retire the parked guard vehicle PE+G1 (destructive-path guard) | UNSET | UNSET |
| CON-478 | Task | Queued | Medium | v73.5: resume or retire the parked guard vehicle idguard (git identity guard) round 9 | UNSET | UNSET |
| CON-479 | Bug | In progress | High | forge.sh GitVerse leg: release-ensure ends UNVERIFIED-COMMIT (exit 5) for every annotated tag; the provider never reads the tag's commit (v73.4 rehearsal B-M6/Q-4) | reproduced-live — REPRODUCED | root-cause-found-with-evidence |
| CON-480 | Task | Queued | Medium | CON-479 tests: no assertion that the API token is absent from output on the new GitVerse commits/{tag-object-sha} fallback path (reviewer mutant RV06 survives) | UNSET | UNSET |
| CON-481 | Task | Queued | Medium | CON-479 tests: a 422, a 3xx and any other 2xx (201/204) answer carrying a sha in the body are not tested on the GitVerse fallback (reviewer mutants RV01, RV10, RV02 survive) | UNSET | UNSET |
| CON-482 | Task | Queued | Low | CON-479 tests: a nested sha (.commit.sha, .parents[0].sha) and a curl failure on the commits call are not tested (reviewer mutants RV04, RV05 survive; fail-closed but wrong error class) | UNSET | UNSET |
| CON-483 | Task | Queued | Low | GitVerse commits/{X} also resolves branch names: a 40-hex branch named like the tag-object sha would answer the fallback (pathological, CON-479 review N1) | UNSET | UNSET |
| CON-484 | Task | Queued | Medium | Probe whether GitFlic .commitId is the peeled commit for an annotated tag (UNCONFIRMED; CON-479 review) | UNSET | UNSET |
| CON-485 | Task | Queued | High | GitVerse release write path (POST /releases) is LIVE-UNPROVEN and the release list answers 404: prove it or SKIP it honestly at the real cut | UNSET | UNSET |
| CON-486 | Task | Queued | Low | Eight vehicle landings since v73.3 were squashed; the reviewed heads are not ancestors of main (sections 11.4.288(B)(3), 11.4.297(A)); operator decision open | UNSET | UNSET |
| CON-489 | Task | Queued | Low | CON-097 RED test live half resolves the canon from $(pwd): mutant RV8 survives when the test runs with cwd = canon root; run the live half from a neutral directory (fc097 review F3) | UNSET | UNSET |
| CON-490 | Task | Queued | Low | CON-097 census pattern covers only $ROOT/ and $REPO_ROOT/ prefixes; test_render_keys_wiring_red.sh:62 uses $REPO_ROOT_REAL/constitution and is missed (fc097 review F4) | UNSET | UNSET |
| CON-491 | Task | Queued | Low | full_suite manifest note for scripts/fastcycle/tests/lib/consumer_section.sh names only test_anchor_citations_red.sh; about five tests source it (fc097 review F6, nit) | UNSET | UNSET |
| CON-492 | Bug | Queued | Low | test_custody_sweep_red.sh: fixture proposal_golden_good_verified_hash.json derives REFUSED where ALLOWED is expected; also on named main (fc097 author follow-up CON-PENDING-4) | UNSET | UNSET |
| CON-493 | Task | Queued | Low | test_consumer_required_mutations.sh helper sweep reports 2 uncovered unset sites in the git-env scrub line of lib/consumer_required.sh (pre-existing on main; fc097 author follow-up CON-PENDING-5) | UNSET | UNSET |
| CON-494 | Bug | Queued | Low | context/governance_subset.py, cycle/collect_baseline.py, gates/batch_bisect.py and orchestration/handoff.py default the consumer root to the parent of the canon, which is not the project in a standalone clone (fc097 author follow-up CON-PENDING-6) | UNSET | UNSET |
| CON-495 | Feature | Queued | Low | workable-items engine: add a note / append-body subcommand so progress paragraphs can be added to an item body without the lossy md-to-db sync (fc097 author follow-up CON-PENDING-7) | UNSET | UNSET |
| CON-497 | Bug | In progress | Medium | CM-PR-DELIVERY-ACCOUNT-NAME-FREE cannot serve a repository that is its own consumer: own config not found by default, --changed-since flags the config itself and goes BLIND on the tracker DB | UNSET | UNSET |
| CON-498 | Task | Operator-blocked | High | Author-only reviewer list under §11.4.297(D)(2): keep the recorded report-and-merge consumer departure, amend the anchor, or add a second account? (follow-up question, operator decision 2026-11-16) | UNSET | UNSET |
| CON-499 | Task | Queued | Low | Section 11.4.297(D)(6) calls the operator quote verbatim, but the conductor relayed it; mark it '(relayed)' (PR-delivery r3 review finding 1) | UNSET | UNSET |
| CON-500 | Task | Queued | Low | Section 11.4.297 amendment wording nits: report-and-stop vs condition (c), 'quotes the platform's own text' with no reviewer request, pr_assignees missing from the DATA list (PR-delivery r3 review findings 2-4) | UNSET | UNSET |
| CON-501 | Task | Queued | Low | CM-PR-DELIVERY-ACCOUNT-NAME-FREE tests and coverage: adopt reviewer probes f2_glob_sibling and f1_newline_content_record (mutants V18, V19), fix the r2 header, scan conflict stages 2 and 3, document the compressed-BLOB limit (PR-delivery r3 review findings 5-8) | UNSET | UNSET |
| CON-502 | Bug | Queued | Low | The hub's tracked config/delivery.conf is now read by default in every consumer's post-update run: a consumer with no declaration of its own gets a PASS against this repository's accounts instead of a SKIP (PR-delivery r3 review finding 9) | UNSET | UNSET |
| CON-503 | Task | Queued | Low | PR-delivery config, guide and records: pr_repository vs own_repositories names disagree, guide conf() truncates values with '=', step-8 is-ancestor only echoes, vehicle commit records misdescribe and use mixed placeholder forms (PR-delivery r3 review findings 10-12) | UNSET | UNSET |
| CON-504 | Task | Queued | Low | Replace the account-name test fixtures (@-fixtures in attribution_test.go and testdata) with a dedicated fixture account (PR-delivery r3 review F4) | UNSET | UNSET |
| CON-505 | Task | Queued | Low | Review the personal email-like string in docs/research/quality/CROSS_PROJECT_HELIX_CODE.md (PR-delivery r3 review F4; file only, the document is not edited here) | UNSET | UNSET |
| CON-506 | Task | Queued | Low | config/delivery.conf line 131 says no rulesets were found, while HelixDevelopment/constitution has an active ruleset protect-main-no-force-no-delete (deletion, non_fast_forward; no review or pull-request rule) (live inventory finding b) | UNSET | UNSET |
| CON-507 | Task | Queued | Low | Jev bootstrap reports endpoints reachable=true from the toolkit cache while claude_toolkit and llmctl are unavailable; reachable=true is not live proof (live inventory finding c) | UNSET | UNSET |
| CON-508 | Task | Queued | Low | Section 11.4.291 note says llmctl capacity schema 1 does not carry RLIMIT_NPROC headroom, but live llmctl.capacity/1 output carries host.nproc.headroom (live inventory finding d) | UNSET | UNSET |
| CON-509 | Task | Queued | Low | Owner action: vasic-digital/HelixConstitution is private and its branch protection and rulesets cannot be read or set (HTTP 403, needs GitHub Pro or a public repository) (live inventory finding e) | UNSET | UNSET |
| CON-510 | Task | Queued | Low | test_io_trace_build_map_r6_regression.sh fails on this host because unshare cannot write uid_map; report SKIP-with-reason instead of FAIL, or fix the host cause | UNSET | UNSET |
| CON-511 | Task | Queued | Medium | ATM-1809 audit 3 follow-ups M1 to M7 and N1 to N4 of the section 11.4.297 / 11.4.298 series have no tracker item | UNSET | UNSET |
| CON-512 | Bug | Queued | Medium | Release template paragraph for section 11.4.297 says no config/delivery.conf and no mode: pr exist, but main declares mode=pr (merge 83d3808a) | UNSET | UNSET |
| CON-513 | Bug | Ready for testing | Medium | render_release_entry.py accepts DRAFT and placeholder text in manual keys (cut_date not checked as YYYY-MM-DD) and exits 0 (rehearsal B-M4) | reproduced-host-fixture — UNREPRODUCED (missing red-command; missing env; missing signature) | root-cause-found-with-evidence |
| CON-516 | Bug | Ready for testing | Medium | tag_and_release.sh verifies with git ls-remote, which reads the remote's fetch URL, while git push uses its push URL; a remote whose two differ is verified against another server (rehearsal B-M3)  **Verification:** provisional (section 11.4.290) -- job: bash tests/release/test_con446_516_517.sh; bash tests/release/test_pr_landing_check.sh; bash tests/release/test_tag_and_release.sh -- checks: tests/release/test_con446_516_517.sh pass=128 fail=0 rc=0; tests/release/test_pr_landing_check.sh pass=33 fail=0 rc=0; tests/release/test_tag_and_release.sh pass=552 fail=0 rc=0 -- layer: host-only plus gate-logic -- target: host, repo checkout -- artifact: merge b73e8976 -- due: 2026-12-29 -- note run at 23fa04b6 on the host; PR 91 review GO-with-follow-ups on 1871545b; scoped-out class CON-PENDING-CON446-CHECK-ROBUSTNESS; reproduction UNREPRODUCED (nothing live-reproduced) and investigation UNSET, so reproduction debt. Evidence: docs/qa/trackref_2026_12_22/test_con446_516_517.sh.log sha256 469d75eba5351c485df8c610c922b53398018791b27001bf15c96686ae96c0ce; docs/qa/trackref_2026_12_22/test_pr_landing_check.sh.log sha256 167635f87bb29972a1a71e7e58f1a0f2fa0ef577e6cf979f4483224219c4afd6; docs/qa/trackref_2026_12_22/test_tag_and_release.sh.log sha256 2c3e8f39311d3e1548c886e27d666604b057620505ec67d008b0491d385a0aa9 | none — UNREPRODUCED | UNSET |
| CON-517 | Bug | Ready for testing | Medium | tag_and_release.sh --dry-run skips the gh/glab auth check, the GitHub repository-id de-dup and the gitea token check, so a release leg that would be skipped or refused shows only in the real run (rehearsal B-M5)  **Verification:** provisional (section 11.4.290) -- job: bash tests/release/test_con446_516_517.sh; bash tests/release/test_pr_landing_check.sh; bash tests/release/test_tag_and_release.sh -- checks: tests/release/test_con446_516_517.sh pass=128 fail=0 rc=0; tests/release/test_pr_landing_check.sh pass=33 fail=0 rc=0; tests/release/test_tag_and_release.sh pass=552 fail=0 rc=0 -- layer: host-only plus gate-logic -- target: host, repo checkout -- artifact: merge b73e8976 -- due: 2026-12-29 -- note run at 23fa04b6 on the host; PR 91 review GO-with-follow-ups on 1871545b; scoped-out class CON-PENDING-CON446-CHECK-ROBUSTNESS; reproduction UNREPRODUCED (nothing live-reproduced) and investigation UNSET, so reproduction debt. Evidence: docs/qa/trackref_2026_12_22/test_con446_516_517.sh.log sha256 469d75eba5351c485df8c610c922b53398018791b27001bf15c96686ae96c0ce; docs/qa/trackref_2026_12_22/test_pr_landing_check.sh.log sha256 167635f87bb29972a1a71e7e58f1a0f2fa0ef577e6cf979f4483224219c4afd6; docs/qa/trackref_2026_12_22/test_tag_and_release.sh.log sha256 2c3e8f39311d3e1548c886e27d666604b057620505ec67d008b0491d385a0aa9 | none — UNREPRODUCED | UNSET |
| CON-518 | Task | Queued | Low | forge.sh release-ensure cannot be rehearsed before the release tag exists (tag_absent_on_forge, rc 3 on every forge), so the forge legs are only rehearsed against the previous tag (rehearsal B-M6) | UNSET | UNSET |
| CON-519 | Task | Queued | High | Sync-all-upstreams vehicle (sync_all_upstreams.py, round 11, NO-GO) has no tracker item on main | UNSET | UNSET |
| CON-520 | Task | Queued | Low | Per-unit timeout budget for slow codegraph tests: test_codegraph_mcp_preflight.sh and test_unit_safe.sh hit the runner's 300 s per-unit limit under host load 40-56 | UNSET | UNSET |
| CON-521 | Task | Queued | High | v73.4 rehearsal-fix vehicle (provisional-line checker, round 7): Verification-line checker, dry-run platform checks, DRAFT/cut_date refusal, remote de-dup (D2, D3, D4, D5, D9, D10) | UNSET | UNSET |
| CON-522 | Task | Queued | Low | CON-443 review F1: mutant V02 (LDC_REF=HEAD in the lander) is not equivalent; add case D11b (HEAD detached at the same commit, then main moved) and correct the V02 note and the drift-check-head-repoint follow-up text | UNSET | UNSET |
| CON-524 | Bug | Queued | Low | CON-443 review F3: pr_landing_check.sh builds the merge candidate under the caller's git config (system, global, GIT_CONFIG_COUNT, GIT_CONFIG_PARAMETERS); merge.renames=false turns a clean merge into a refusal | UNSET | UNSET |
| CON-525 | Task | Queued | Low | CON-443 review F4: reviewer mutants RM02, RM03, RM04 and RM12 survive the pr_landing_check.sh suite (merge-tree error mapped to FAIL, no cleanup trap, annotated-tag base not peeled, hooksPath dropped) | UNSET | UNSET |
| CON-526 | Task | Queued | Low | test_land_vehicle.sh case R5-N3b prints a run-varying count (78 vs 77) inside its PASS text, so a line-hash determinism check differs with identical verdicts (CON-443 review F7) | UNSET | UNSET |
| CON-527 | Task | Queued | Low | CON-513 follow-up (review N1): reviewer mutant MV3 survives, no case puts a placeholder after a valid autolink or HTML tag in one value | UNSET | UNSET |
| CON-528 | Task | Queued | Low | CON-513 follow-up (review N2): reviewer mutant MV11 survives, DRAFT on a non-first line of a multi-line MANUAL block is untested | UNSET | UNSET |
| CON-529 | Task | Queued | Low | CON-514 follow-up (review N3): reviewer mutant MV1 survives, no runner table with one malformed row among good rows | UNSET | UNSET |
| CON-530 | Bug | Queued | Low | rc_gitea_binding treats a host-table row with fewer than four TABs (no note column, or CRLF) as not a row, while forge.sh accepts it (review N4) | UNSET | UNSET |
| CON-531 | Bug | Queued | Low | render_release_entry.py verdict-word match is a prefix match: 'PASS-FULL<TAB>WITH-KNOWN' and other separators render as bare PASS-FULL (review N5, carried F1) | UNSET | UNSET |
| CON-532 | Bug | Queued | Low | render_release_entry.py lets one-word lower-case angle tokens (<sha>, <todo>, <date>) and lookalike placeholders render rc 0, also inside retest_statement (review N6, carried F2) | UNSET | UNSET |
| CON-533 | Bug | Queued | Low | render_release_entry.py: a retest_statement starting with a blank line renders the verdict word on the next line (review N8) | UNSET | UNSET |
| CON-534 | Task | Queued | Low | CON-515 follow-up (carried review F5): rc_gitea_binding accepts loopback look-alike forms for the loopback test token at library level (callers refuse first) | UNSET | UNSET |
| CON-535 | Task | Queued | Low | CON-513 follow-up (carried review F8): UNCONFIRMED-CUT-DATE in a field other than cut_date is not tested (prior mutant RV2 survives) | UNSET | UNSET |
| CON-536 | Task | Queued | Low | test environment note: test_redact_cut.sh K8 N1 reports BLIND under bwrap --unshare-net because ssh -G rejects root-owned config files seen as the overflow uid | UNSET | UNSET |
| CON-537 | Task | Queued | Low | sync-all-upstreams: tell a failed write that changed only the work tree apart from a user edit (content compare with the target tree) | UNSET | UNSET |
| CON-538 | Task | Queued | Medium | sync-all-upstreams: change the defaults to the 2026-11-14 decision (on, online, bounded fetch-only check; ff merges only on explicit consent; hook on every pull) | UNSET | UNSET |
| CON-540 | Task | Queued | Medium | Tracker intake wave 2026-11-12 (umbrella): operator request, review follow-ups and operator decisions registered in one pass | UNSET | UNSET |
| CON-541 | Task | Queued | High | Regular recursive fetch and pull of all upstreams and submodules, wired into the interactive first-time init, setup and bootstrap mechanisms, with 7+ live deterministic test types | UNSET | UNSET |
| CON-542 | Task | Queued | Medium | Retest follow-up F1: leg A of test_consumer_layout_probe_retest_regression.sh accepts rc 0 or 77 for every unit, so a SKIP counted as PASS survives (mutant X1) | UNSET | UNSET |
| CON-543 | Task | Queued | Medium | Retest follow-up F2: the consumer-layout path (probe=1, data absent, expected FAIL) is guarded only for the token_stability copy of the probe; a forced-0 probe in the other five units survives (mutant X3) | UNSET | UNSET |
| CON-544 | Task | Queued | Low | Retest follow-up F3: the two section 11.4.201 guards of the anchor_citations 'another consumer' SKIP (is-shallow-repository false, HEAD exists) are untested (mutant X6) | UNSET | UNSET |
| CON-545 | Task | Queued | Low | Retest follow-up F4: the consumer-layout probe is a 6x copy-paste; move fc_layout_is_consumer into scripts/fastcycle/tests/lib/consumer_required.sh and record which SKIP policy each test class uses | UNSET | UNSET |
| CON-546 | Task | Queued | Low | Retest follow-up F5: anchor_citations dead fallback block after the new early SKIP and a wrong comment ('kept for an explicit override only') | UNSET | UNSET |
| CON-547 | Task | Queued | Low | Retest follow-up F6: in canon alone token_stability skips its GOLDEN and GOLDEN-BAD sections as a whole although fixture thresholds exist | UNSET | UNSET |
| CON-548 | Task | Queued | Low | Retest follow-up F7 and F8: commit message wording (test_triple_harness_red is an exit-code-only PASS on a dirty tree) and an empty-HOME regression leg for the repo_verify identity fix | UNSET | UNSET |
| CON-550 | Task | Queued | Low | test_anchor_citations_red: the post-needle synthetic sections never run on canon alone (lander item C-3) | UNSET | UNSET |
| CON-551 | Task | Queued | Low | test_custody_sweep_red REAL-STATE block reads stash and worktree state of whatever repository sits above the clone (lander item C-4) | UNSET | UNSET |
| CON-552 | Bug | Queued | Low | test_triple_harness_red leaves a tmp.XXXXXXXXXX harness work dir after a full run (temp-dir leak; lander item C-6) | none — UNREPRODUCED | in-progress |
| CON-554 | Task | Queued | Low | Multiforge r4 follow-up: the three forge docs (guide, manual, FAQ) move 'Last modified' backwards (23:30:00Z in revision 3 to 17:49:00Z in revision 4); timestamps must increase with each revision | UNSET | UNSET |
| CON-555 | Task | Queued | Medium | Multiforge r4 lander duties: real Roadmap-Item trailers (no placeholder) and correct Sonnet 5.5 attribution on the landing commits | UNSET | UNSET |
| CON-556 | Task | Queued | Low | GitLab pre-release F1: the read-back glab api call has no --hostname and the tag in the API path is not URL-encoded | UNSET | UNSET |
| CON-557 | Task | Queued | Low | GitLab pre-release F2: abort after a failed mktemp for GL_NOTES prints 'aborted before any write' although pushes already happened | UNSET | UNSET |
| CON-558 | Task | Queued | Low | GitLab pre-release F3: released_at read back from the server is printed raw and never compared with the requested time | UNSET | UNSET |
| CON-559 | Task | Queued | Low | GitLab pre-release F4: a final run over an existing PROVISIONAL-marked GitLab release says 'kept' and OK with no notice; no promotion path and no doc | UNSET | UNSET |
| CON-560 | Task | Queued | Low | GitLab pre-release F5: --gitlab-released-at without a gitlab spec is accepted silently; the future check runs at parse time | UNSET | UNSET |
| CON-561 | Task | Queued | Low | GitLab pre-release F6: --gitlab-released-at needs GNU date -d; BSD and macOS date refuse every value (fails safe) | UNSET | UNSET |
| CON-562 | Task | Queued | Low | GitLab pre-release F7: uncovered paths M03, M06, M11, M13, M15, M18, M20 (reviewer mutants survive), including the fail-open read-back branches | UNSET | UNSET |
| CON-563 | Task | Queued | Low | GitLab pre-release F8 and F9: GL_MARK wording ignores the upcoming badge; GL_NOTES created even without a gitlab spec | UNSET | UNSET |
| CON-564 | Task | Queued | Medium | GitLab pre-release S1: re-application on fix227 would clobber fix227's EXIT trap (trap finish) and lose the EXTERR redact-and-print step | UNSET | UNSET |
| CON-565 | Task | Queued | Medium | GitLab pre-release S2: the new glab api call must go through nt (fix227's network timeout wrapper) | UNSET | UNSET |
| CON-566 | Task | Queued | Medium | GitLab pre-release S3: new invocations need rows in tests/release/channels.tsv (glab api, python3, date, grep -Eq, cut, mktemp, cat) or the channel census and lint L1 fail | UNSET | UNSET |
| CON-567 | Task | Queued | Medium | GitLab pre-release S4: server-derived text (read-back result, released_at) must go through fix227's redaction helpers (own1, withheld, rc_redact_cut) | UNSET | UNSET |
| CON-568 | Task | Queued | Low | GitLab pre-release S5: under rc_env_clean glab sees only allow-listed variables; pass --hostname explicitly (GITLAB_HOST and GLAB_CONFIG_DIR are on the list) | UNSET | UNSET |
| CON-569 | Task | Queued | Medium | GitLab pre-release S6: fix227's test_release_tooling_mutations.sh catalogue has no GitLab pre-release mutants | UNSET | UNSET |
| CON-570 | Task | Queued | Low | fix227 landing note: 9 of 21 vehicle commits (9cd1539a, 66b411ef, 1089054b, 7b42614d, 34bbeb4e, b4526da6, 858a47e2, 23c301e6 and merges, rounds 1 to 5) have no Roadmap-Item trailer | UNSET | UNSET |
| CON-571 | Task | Queued | Low | fix227 CON-310 amendment (vehicle id): add the leading-blanks URL shape to the rc_url_has_userinfo scope and an acceptance criterion | UNSET | UNSET |
| CON-572 | Task | Queued | Medium | Git identity guard: record the operator decision of 2026-11-12 (night) that the strict stated-identity model is accepted | UNSET | UNSET |
| CON-573 | Task | Queued | Medium | Apply the hardened security scripts after independent review GO, with read-back (authorised scope only) | UNSET | UNSET |
| CON-574 | Task | Operator-blocked | High | Secrets found in other own-org repositories: report only (repository names and key kinds, no values); the operator rotates | UNSET | UNSET |
| CON-575 | Task | Queued | Medium | claude_toolkit Jev endpoint failover fix is owed: the operator exports CMA_JEV_PREFER=jev-typesafe until it lands | UNSET | UNSET |
| CON-576 | Task | Queued | Low | Issues_Summary.md and Fixed_Summary.md print the whole description in the Summary column (export.go summaryDescription), so a row reaches 6450 characters | UNSET | UNSET |
| CON-577 | Bug | Queued | Low | workable-items add records the Opened history row as by=User whatever --created-by says (crud.go recordHistory call) | reproduced-host-fixture — REPRODUCED | in-progress |
| CON-578 | Bug | Queued | Medium | workable-items fail-open: update --status outside the closed set exits 0 and changes nothing; add with an unknown type creates a Task | reproduced-host-fixture — REPRODUCED | not-started |
| CON-579 | Task | Queued | Medium | Content lint for intake batches: wire scripts/workable-items/intake_lint.py into the reporting and landing paths and the pre-build sweep | UNSET | UNSET |
| CON-580 | Bug | Queued | Low | workable-items reopen leaves the obsolete_details row and the Obsolete-Details body line on a Reopened item, and validate accepts it (R2-9) | reproduced-host-fixture — REPRODUCED | not-started |
| CON-581 | Bug | Queued | Low | workable-items update re-renders the body header and drops the Reopened-Details and Evidence lines that reopen wrote | reproduced-host-fixture — REPRODUCED | not-started |
| CON-582 | Bug | Queued | Low | workable-items obsolete-details and validate accept a superseding item that does not exist (round-2 review R2-6, D7a) | reproduced-host-fixture — REPRODUCED | not-started |
| CON-583 | Bug | Queued | Low | workable-items update --severity, --type, --created-by and --assigned-to leave the body's matching lines stale (round-5 review R5-6) | reproduced-host-fixture — REPRODUCED | not-started |
| CON-584 | Task | Queued | Low | Remove the 154 pre-existing identity strings (home paths and user names) from the tracker database (round-5 review owed item 5) | UNSET | UNSET |
| CON-585 | Bug | Ready for testing | High | Secret scanners skip a tag that points straight at a blob or tree (PR #19 review F3)  **Verification:** provisional (section 11.4.290) -- job: bash tests/security/test_scanner_cluster.sh; bash tests/security/test_gitleaks_run_scan_replace.sh -- checks: tests/security/test_scanner_cluster.sh pass=162 fail=0 rc=124; tests/security/test_gitleaks_run_scan_replace.sh pass=8 fail=0 rc=0 -- layer: host-only plus gate-logic -- target: host, repo checkout -- artifact: merge 497dc7bd -- due: 2026-12-29 -- note PARTIAL: the 258-case cluster run was killed by a 1500 s timeout after 162 ok and 0 FAIL with no RESULT line, a complete run is owed; the replace test ran with the pinned gitleaks 8.30.1 (env GLRS_GITLEAKS and SCAN_ENGINE_GITLEAKS); the PR 93 own-repository acceptance run exits 1 with 1558 findings (CON-PENDING-SCANNER-TRIAGE); PR 93 review round 2 GO-with-follow-ups on 25a63341; reproduction UNREPRODUCED and investigation UNSET, so reproduction debt. Evidence: docs/qa/trackref_2026_12_22/test_scanner_cluster.log sha256 d38bdfede6fc63d42f2ae3b60b61ca4354cfdf8961bd5512e2d21ddce1484ffc; docs/qa/trackref_2026_12_22/con435.log sha256 de84a79af88fb1db8890b194353de8ed8903d1b9d54821c4e60d0e01898c5657 | none — UNREPRODUCED | UNSET |
| CON-586 | Bug | Ready for testing | High | gitleaks_run_scan.sh: forced log options after the caller's -- and white space in --log-opts give a false PASS (PR #19 review F4)  **Verification:** provisional (section 11.4.290) -- job: bash tests/security/test_scanner_cluster.sh; bash tests/security/test_gitleaks_run_scan_replace.sh -- checks: tests/security/test_scanner_cluster.sh pass=162 fail=0 rc=124; tests/security/test_gitleaks_run_scan_replace.sh pass=8 fail=0 rc=0 -- layer: host-only plus gate-logic -- target: host, repo checkout -- artifact: merge 497dc7bd -- due: 2026-12-29 -- note PARTIAL: the 258-case cluster run was killed by a 1500 s timeout after 162 ok and 0 FAIL with no RESULT line, a complete run is owed; the replace test ran with the pinned gitleaks 8.30.1 (env GLRS_GITLEAKS and SCAN_ENGINE_GITLEAKS); the PR 93 own-repository acceptance run exits 1 with 1558 findings (CON-PENDING-SCANNER-TRIAGE); PR 93 review round 2 GO-with-follow-ups on 25a63341; reproduction UNREPRODUCED and investigation UNSET, so reproduction debt. Evidence: docs/qa/trackref_2026_12_22/test_scanner_cluster.log sha256 d38bdfede6fc63d42f2ae3b60b61ca4354cfdf8961bd5512e2d21ddce1484ffc; docs/qa/trackref_2026_12_22/con435.log sha256 de84a79af88fb1db8890b194353de8ed8903d1b9d54821c4e60d0e01898c5657 | none — UNREPRODUCED | UNSET |
| CON-587 | Bug | Queued | Medium | gitleaks pre-flight refuses a clean repository on git's rename-limit warning (PR #19 review F5) | UNSET | UNSET |
| CON-588 | Task | Queued | Medium | gitleaks scan tests: kill the six surviving round-1 reviewer mutants (PR #19 review F6) | UNSET | UNSET |
| CON-589 | Bug | Ready for testing | Medium | gitleaks self-check ignores GITLEAKS_CONFIG and may fall back silently when the config file is missing (PR #19 review item 7)  **Verification:** provisional (section 11.4.290) -- job: bash tests/security/test_scanner_cluster.sh; bash tests/security/test_gitleaks_run_scan_replace.sh -- checks: tests/security/test_scanner_cluster.sh pass=162 fail=0 rc=124; tests/security/test_gitleaks_run_scan_replace.sh pass=8 fail=0 rc=0 -- layer: host-only plus gate-logic -- target: host, repo checkout -- artifact: merge 497dc7bd -- due: 2026-12-29 -- note PARTIAL: the 258-case cluster run was killed by a 1500 s timeout after 162 ok and 0 FAIL with no RESULT line, a complete run is owed; the replace test ran with the pinned gitleaks 8.30.1 (env GLRS_GITLEAKS and SCAN_ENGINE_GITLEAKS); the PR 93 own-repository acceptance run exits 1 with 1558 findings (CON-PENDING-SCANNER-TRIAGE); PR 93 review round 2 GO-with-follow-ups on 25a63341; reproduction UNREPRODUCED and investigation UNSET, so reproduction debt. Evidence: docs/qa/trackref_2026_12_22/test_scanner_cluster.log sha256 d38bdfede6fc63d42f2ae3b60b61ca4354cfdf8961bd5512e2d21ddce1484ffc; docs/qa/trackref_2026_12_22/con435.log sha256 de84a79af88fb1db8890b194353de8ed8903d1b9d54821c4e60d0e01898c5657 | none — UNREPRODUCED | UNSET |
| CON-592 | Task | Queued | Low | git-env census: add a --no-recurse symbolic-ref read needle and kill the SYMREF_READ survivors (PR #22 review item 3) | UNSET | UNSET |
| CON-593 | Bug | Queued | Medium | Issues.md export: CON-112 and CON-113 text '</dev/null)' breaks the pandoc render (PR #17 r10 README) | UNSET | UNSET |
| CON-594 | Task | Queued | Medium | Operator decision: Ready-for-testing items that state no scheduled verification job (PR #17 r3 follow-up F1) | UNSET | UNSET |
| CON-595 | Bug | Queued | Medium | tag_and_release.sh aborts when two remotes name one repository, and the vasic-digital release leg has no flag (relprep checklist B2/B3/B4) | UNSET | UNSET |
| CON-596 | Task | Queued | Low | Release tests: pin the Unicode version for the pvl floors; fix the redirect order at test_tag_and_release.sh:706 (PR #17 r4 P4/P6) | UNSET | UNSET |
| CON-597 | Task | Queued | Medium | Jev decision-layer vehicle: register the round-14 NO-GO findings (PR #20 merged PROVISIONAL at fe8aad96) | UNSET | UNSET |
| CON-598 | Task | Queued | Low | workable-items r6 export renders **Severity:** from the column, so a body without the line fails diff until repair-bodies | UNSET | UNSET |
| CON-600 | Task | Queued | High | Consumer Constitution change requests: tracked backlog document and one workable item per open request | UNSET | UNSET |
| CON-601 | Task | Queued | Medium | Mirror the consumer-request items to the Issues of every declared upstream (section 11.4.300 is default OFF here) | UNSET | UNSET |
| CON-602 | Feature | Queued | High | Agent concurrency cap engine derived from the Constitution: max/default/min sets, environment override, automatic fallback, inherited by consumers | UNSET | UNSET |
| CON-603 | Feature | Queued | High | Constitution command /deblock (blocker-resolution protocol, aliases /brp and /unblock) | UNSET | UNSET |
| CON-604 | Feature | Queued | High | Constitution command /solo (unattended autonomous mode, aliases /afk and /autonomous) | UNSET | UNSET |
| CON-605 | Feature | Queued | High | Constitution command /continue (session recovery protocol: respawn dead agents, lose no work) | UNSET | UNSET |
| CON-606 | Feature | Queued | High | Constitution command /check_progress (progress tick loop: fan-out, fix pipeline, convergence and budget) | UNSET | UNSET |
| CON-607 | Feature | Queued | Medium | Constitution command factory /create_command (manufacture a tested, documented, landed and loaded command from name, material, sample prompt and additions) | UNSET | UNSET |
| CON-608 | Feature | Queued | Medium | Constitution command /report_issue (alias /issue): intake, Roadmap-group assignment, item creation, investigation and tracker sync | UNSET | UNSET |
| CON-609 | Task | Queued | Medium | Documentation, help and autocompletion for every Constitution command; the command prompts live in this repository | UNSET | UNSET |
| CON-610 | Feature | Queued | High | Heartbeat as a root mechanism: minimal, event- and callback-driven, still detecting stuck work | UNSET | UNSET |
| CON-611 | Feature | Queued | High | Detect endless working loops (runs that never complete or complete after days) in every consuming project, before and during execution | UNSET | UNSET |
| CON-616 | Feature | Queued | Medium | Ship nothing unverified: release quality gate against the union of recent releases, with a coverage matrix | UNSET | UNSET |
| CON-617 | Feature | Queued | Medium | Release progress document mechanism: one generated, always-current progress document per upcoming release | UNSET | UNSET |
| CON-618 | Feature | Queued | High | Agent labels print model names only when a switch is on (AGENT_LABEL_MODEL_NAMES, default off) | UNSET | UNSET |
| CON-619 | Feature | Queued | High | Bounded sessions and lanes: handoff watchdog, lane length cap and automatic context clearing between tasks | UNSET | UNSET |
| CON-620 | Task | Queued | Medium | New version of the Constitution setup prompt (docs/prompts/setup/latest.md) carrying the token-efficiency rules | UNSET | UNSET |
| CON-621 | Task | Queued | Medium | Lane agent definitions exclude tools no lane uses (Artifact and Claude Docs tools) to shrink every lane request | UNSET | UNSET |
| CON-622 | Task | Queued | High | dispatch_stamp.sh refuses a dispatch without class= so the tier policy applies | UNSET | UNSET |
| CON-623 | Task | Queued | Medium | Release and debug build trees split: the Constitution part of operator decision D-OP-4 | UNSET | UNSET |
| CON-625 | Task | Queued | Medium | Section 11.4.140 amendment: prefix chains keep the inner prefix (clauses H to K), ordered by the operator | UNSET | UNSET |
| CON-626 | Task | Queued | Medium | Reconcile root sections 11.4.290, 11.4.292, 11.4.288 and 11.4.156 with a consumer's recorded decisions (amendment or narrower reading, per anchor) | UNSET | UNSET |
| CON-627 | Task | Queued | Low | Measure mechanical enforcement of the curriculum-derived anchors 11.4.239 to 11.4.262 | UNSET | UNSET |
| CON-628 | Task | Queued | Low | Verify the backlog rows marked UNCONFIRMED and set each to landed, open or superseded with evidence | UNSET | UNSET |
| CON-629 | Task | Queued | — | Set the §11.4.238 escape-ratchet initial baseline (operator decision) | UNSET | UNSET |
| CON-632 | Bug | Queued | — | Go engine tests block over 300s when TMPDIR is on the D17 mount, 9.5s on /tmp | UNSET | UNSET |
| CON-634 | Bug | Queued | — | update.sh ap_drop: check-then-drop TOCTOU can drop another process's stash entry | UNSET | UNSET |
| CON-635 | Task | Queued | — | update.sh nits from independent review: TMPDIR glob metachars break temp reaping; merge-tree failure misattributed | UNSET | UNSET |
| CON-639 | Feature | Queued | high | Mandatory PR-driven delivery flow with independent agent review, honouring 'never a stuck PR' | UNSET | UNSET |
| CON-640 | Task | Queued | high | Documentation debt re-scoped from measurement (v77): 753 of 2127 tracked .sh lack a docs/scripts companion guide and 364 of 400 sampled docs/**/*.md lack a **Revision:** header | UNSET | UNSET |
| CON-641 | Task | Queued | High | SLSA Build Level 2 is not met: no hosted build platform, no signed provenance, no SBOM | UNSET | UNSET |
| CON-642 | Bug | Queued | Medium | No 11.4.40 retest evidence exists for the current tree while v73.4-v73.6 shipped PROVISIONAL on a non-green retest | UNSET | UNSET |
| CON-643 | Bug | Queued | Medium | scheduled-work MCP registration points at a binary no launcher builds, so the server cannot start on a fresh clone | UNSET | UNSET |
| CON-645 | Task | Operator-blocked | High | The 11.4.210 operator-request auto-capture hook is not wired: no .claude/settings.json and no UserPromptSubmit writer for docs/requests/history.md | UNSET | UNSET |
| CON-646 | Task | Queued | Medium | 11.4.260(B)(2) observability mechanisms are absent: no correlation id across async boundaries and no crash-free release gate | UNSET | UNSET |
| CON-649 | Task | Queued | Medium | Build toolchain versions are unpinned, so rendered artifacts are not reproducible across hosts | UNSET | UNSET |
| CON-650 | Bug | Queued | Medium | install.sh downloads setup.sh from a raw URL and executes it with no digest pin | UNSET | UNSET |
| CON-651 | Bug | Reopened | Medium | The tracker exporter drops the 11.4.44 revision header from the generated summaries | reproduced-host-fixture — REPRODUCED | root-cause-unconfirmed |
| CON-653 | Bug | Ready for testing | High | git-env census does not PASS on main: 171 tracked code files are UNSCRUBBED (160 added, 11 edited after the CON-402 landing) because no seam runs the census  **Verification:** provisional (section 11.4.290) -- job: bash tests/test_git_env_class.sh -- checks: tests/test_git_env_class.sh pass=218 fail=0 skip=1 rc=0 -- layer: host-only plus gate-logic -- target: host, repo checkout -- artifact: merge 23fa04b6 -- due: 2026-12-29 -- note run at 23fa04b6; the census python3 -I scripts/validation/git_env_class_census.py printed PASS members=1342 hermetic=1095 exempt=247 unscrubbed=0 (RED was unscrubbed=18 at 0b7abe25); PR 95 review GO-with-follow-ups on f7745ba7 whose tree equals landed 5996ae61. Evidence: docs/qa/trackref_2026_12_22/test_git_env_class.log sha256 47f7d24f9c5479bd389e6a32d90fbdf03f06802d832ec10ec643d5a7577d091c | reproduced-live — REPRODUCED | root-cause-unconfirmed |
| CON-654 | Bug | Queued | medium | cm_oracle_strategy_named_and_independent.sh is permanently RED: 221 files are above the committed ratchet baseline at HEAD | reproduced-live — REPRODUCED | root-cause-found-with-evidence |
| CON-655 | Task | Queued | Medium | fastcycle r6 mutation runner cannot run: 13 of 420 anchors drifted, census fails fast before any mutant | UNSET | UNSET |
| CON-656 | Bug | Queued | — | cm_submodule_pin_not_downgraded_mutation_test.sh survived "timeout 90" for 4h at 98% CPU | UNSET | UNSET |
| CON-657 | Task | Queued | medium | verdict_cache.py:87 — VC-003 >=2-consecutive-verdict admission rule is unbuilt; the documented contract stub is owned by T068, which exists in no spec or tracker item | UNSET | UNSET |
| CON-658 | Task | Queued | medium | plan_struct_check.py: six disclosed analysis gaps unbuilt (FR-003 topic coverage, citation-target existence, M1/M2 orphan matching, CT-5 self-validation triple, heading-reformat/line-MOVE, EvidencePath per cause) | UNSET | UNSET |
| CON-659 | Feature | Queued | high | jev-place.sh:523 — no §11.4.291(A.1) waiver/attestation override path is built, so an 'undetermined' placement verdict is never liftable; blocked on an operator decision | UNSET | UNSET |
| CON-660 | Task | Queued | medium | flake_ledger.py:158 — cross-tool verdict integration is unbuilt: no consumer maps the FLAKY exit code onto the fast lane (non-blocking) and the release seam (blocking) | UNSET | UNSET |
| CON-661 | Task | Queued | medium | cycle_report.py:147 — the CT-003 BULK_WRITE invariant is unbuilt; a bulk-import row is reported through excluded/exclusion_reason instead of a flag | UNSET | UNSET |
| CON-662 | Task | Queued | medium | anchor_citations.py:137 — R3-05 joint-owner attribution is unresolved: a co-owned commit credits neither item (ATM-514: 0 citations, 73 anchors dropped); blocked on an operator decision | UNSET | UNSET |
| CON-663 | Feature | Queued | medium | forge.sh:92 — release-asset support is unbuilt: --asset refuses with rc 2 'not implemented yet (release assets are a later phase)' | UNSET | UNSET |
| CON-664 | Feature | Queued | medium | constitution_cmd.sh:275 — 'extensions update' is unbuilt: the subcommand refuses with rc 2 and the documented workaround is remove-then-add | UNSET | UNSET |
| CON-665 | Task | Queued | high | No instrument classifies a gate's paired mutation test as condition-class or artefact-class: 9 ledger mutations pass while the gate cannot tell a clean tree from a stale ledger | UNSET | UNSET |
| CON-666 | Task | Queued | medium | No ratchet bounds artefact-class mutation tests: artefact-class may only decrease, and every new or modified paired mutation test must be condition-class (baseline: 9 of 9 in cm_zero_findings_monotone_ratchet_mutation_test.sh) | UNSET | UNSET |
| CON-667 | Task | Queued | high | No seam requires a printed count to carry its provenance: 9 of 11 README 'Facts at a glance' rows were false and a 594-row registry line count was reported as 594 code findings | UNSET | UNSET |
| CON-668 | Task | Queued | high | Two of the 15 §11.4.27 test types stay PARTIAL: full-automation's baseline is RED on 5 assertions traced to ONE test-instrument env leak (CON-678), and HelixQA's topology is absent (6 of 8 replace targets missing) | UNSET | UNSET |
| CON-670 | Task | Queued | medium | GitVerse answers HTTP 415 to any request without its mandatory Accept media type: reproduced live (415 without the header, 401 with it), understood and tested in code, but no tracker item records it and the root-cause doc still lists it as owed | UNSET | UNSET |
| CON-671 | Task | Queued | medium | The recorded GitHub fine-grained-PAT hazard does not reproduce: the active token is a CLASSIC ghp_ PAT and an org-level read returns 200, while docs/scripts/preflight.md:87 records a fine-grained PAT the org answers 403 to | UNSET | UNSET |
| CON-672 | Task | Queued | medium | Five Python instruments carry recurring lens findings that ruff disproves under the same rule selection (5,174 citations, 0 ruff findings), and no in-repo baseline records it so every session re-litigates them | UNSET | UNSET |
| CON-676 | Task | Queued | Medium | CON-653 remainder — resolve the 324 remaining unscrubbed git-env members in the categorised batches (5 resolved in the T009 scoping wave) | UNSET | UNSET |
| CON-677 | Bug | Queued | medium | tests/bench/test_retrieval_benchmark.sh control depends on LIVE CodeGraph/Lumen index freshness, so the default-tier benchmarking mutation row can go red when the tree moves | UNSET | UNSET |
| CON-678 | Bug | Queued | high | test_run_full_suite.sh SNAPSHOT concurrent-writer cases inherit FULL_SUITE_SNAPSHOT_MIN_FREE_MB=999999999 from the section 12.9 floor case, so 5 assertions fail on an env leak, not on a product defect | UNSET | UNSET |
| CON-679 | Task | Queued | Low | §11.4.305(D)(1): ask the operator (§11.4.66) whether a dependency consumed by release may return to an upstream main commit when its pin mechanism cannot reference a commit | UNSET | UNSET |
| CON-680 | Bug | Queued | Medium | workable-items export never bumps the §11.4.44 header of docs/Issues.md and docs/Fixed.md: the reconciler matches only the bold header form, the trackers use the table form | reproduced-host-fixture — REPRODUCED | root-cause-unconfirmed |
| CON-681 | Feature | Queued | Medium | §11.4.305 upstream fork-fix-contribute-return: land vehicle anchor-upstream-fork-structural after an independent review GO | UNSET | UNSET |
| CON-682 | Task | Queued | Low | §11.4.305 compact carrier block size budget (round-2 review finding R2-6) | UNSET | UNSET |
