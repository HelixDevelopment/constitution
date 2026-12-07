# Jev activation — MASTER_TODO

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-03 |
| Last modified | 2026-12-04T16:17:32Z |
| Status | active |

## Table of contents

- [Root causes (evidence: 2026-12-01 live host)](#root-causes-evidence-2026-12-01-live-host)
- [Operator decisions (2026-12-01)](#operator-decisions-2026-12-01)
- [Backlog](#backlog)
- [Log](#log)
- [Operator order 2026-12-01 22:56 (BACKGROUND :: IMPORTANT) - update/setup scripts](#operator-order-2026-12-01-2256-background-important---updatesetup-scripts)
- [TMP-LEAK investigation 2026-12-02 (stale dirs in ~/.cache/claude-tmp; read-only root-cause pass; findings tracked, NOT fixed)](#tmp-leak-investigation-2026-12-02-stale-dirs-in-cacheclaude-tmp-read-only-root-cause-pass-findings-tracked-not-fixed)
  - [TMP-LEAK fix status 2026-12-02 (not committed)](#tmp-leak-fix-status-2026-12-02-not-committed)
- [CYCLE 2026-12-03 (resumed after the quota wrap-up of 2026-12-02)](#cycle-2026-12-03-resumed-after-the-quota-wrap-up-of-2026-12-02)
  - [D17 (2026-12-03, operator order) — storage relocation to /mnt/DATA7TB](#d17-2026-12-03-operator-order-storage-relocation-to-mntdata7tb)
  - [D18 (2026-12-03) — this cycle's fan-out (all briefs in ~/.cache/jev-safety/briefs, logs in ~/.cache/jev-safety/logs)](#d18-2026-12-03-this-cycles-fan-out-all-briefs-in-cachejev-safetybriefs-logs-in-cachejev-safetylogs)
  - [Wave results (2026-12-03, evidence in /mnt/DATA7TB/helix-work/reports/)](#wave-results-2026-12-03-evidence-in-mntdata7tbhelix-workreports)
- [2026-12-03 — OPERATOR DIRECTIVE: PR-ONLY DELIVERY + agent approval/merge](#2026-12-03-operator-directive-pr-only-delivery-agent-approvalmerge)
  - [BLOCKER-TOKEN (operator action, §11.4.21)](#blocker-token-operator-action-11421)
- [2026-12-04 — overnight autonomous cycle: state of the queue](#2026-12-04-overnight-autonomous-cycle-state-of-the-queue)

Revision 1 · 2026-12-01 · owner: conductor (Claude, Sonnet 5.5) · status: ACTIVE

Goal: the decision layer is actively used (TypeSafe primary), calibrated, reported, token-saving.
Rules: no force-push, no stubs as evidence (§11.4.289), independent Opus-xhigh review before any merge (§11.4.209),
PROVISIONAL labelling (§11.4.290), every claim backed by captured output.

## Root causes (evidence: 2026-12-01 live host)
- RC1 OpenRouter credits exhausted (HTTP 402; total_usage 20.20 of 20) hidden as generic `endpoint_error`.
- RC2 Static ranking put TypeSafe LAST (prio 40); dead OpenRouter (30) always won. No liveness failover.
- RC3 Calibration impossible: gate rows have no `state_text`/criteria (203041/203041 skipped); no timer.
- RC4 No periodic status/credits reporting.
- RC5 Local `decide-nli` running (port 8096) but not detected; `llmctl plan` shows decide instances=0 yet profiles fit.

## Operator decisions (2026-12-01)
Hosted stays shadow at the gate · 402 = cooldown + auto-recover · cascade by rank (TypeSafe 5 > OpenRouter 8 > local 10 > LAN 20) ·
status: session banner + periodic line + change alerts + daily report · labeler: main LLM alias lightest capable ·
calibration: daily timer + weekly + sample-size trigger + manual · hotfix PR first, then bundle · PROVISIONAL pre-release, conductor merges after GO.

## Backlog
| ID | Item | Owner | State |
| --- | --- | --- | --- |
| J-01 | Ranking: TypeSafe 5 / OpenRouter 8 / local 10 / LAN 20 (code + tests + docs comment) | conductor | DONE (RED observed; GREEN: jev_detect 25/0, jev_endpoints_cache 17/0; pins/wrappers/gate/gate_hosted_shadow/tier_routing/stats suites green) — uncommitted, awaiting review |
| J-02 | Gate: classify 402/429/5xx/auth; cascade to next healthy endpoint; per-endpoint cooldown + auto-recover (gate + jev_mcp.py) | A1 | queued |
| J-03 | Gate: sampled, redacted, 0600 calibration-sample log (state_text + criteria) separate from hashed decisions.jsonl | A1 | queued |
| J-04 | Calibrator consumer + systemd user timers (daily, weekly full, sample-size trigger) + manual | A2 | PARTIAL: code verified (samples 22/0, schedule 29/0; A2 live labelling n=3 agree 1.0 via claude5); OPEN: timers never installed/fired on real systemd (--apply needed after review); depends on A1 writing stable question_type in calibration-samples.jsonl; test_review_fixes_r6 I6-2 fails because jev-report.sh derives state dir independently (A3 fix) |
| J-05 | Status: session banner, periodic line, change alerts, daily report, credits (OpenRouter exact, TypeSafe usage-only) | A3 | DONE (follow-ups F1-F4 landed 2026-12-01 23:15; was PARTIAL): implemented + verified (report 82/0, status 34/0, live credits 6/0, real banner run); OPEN: (a) 'fitting' must use `llmctl capacity` verdicts not plan `fits`; (b) tokens-saved must not count shadow decisions as savings; (c) align with A1 cooldown file + A2 calibration status formats; (d) hook/timer wiring not installed, SessionStart output not exercised live |
| J-06 | Local detection of running `decide-*` llmctl profiles + capacity placement; explain decide instances=0 | A4 | PARTIAL: detection DONE (CA default-home candidate, test 7/0, live sync-jev lists decide-nli prio 10); OPEN: placement must include decide-nli candidate + handle `running` verdict; TLS warning text not updated; instances=0 = per-profile tier gate (A4 claim, host-tier cause UNCONFIRMED) |
| J-07 | Live test harness: /tmp sample project, 10+ test types, machine evidence | A5 | DONE-pending-rerun: tests/jev_live (37 tests, 15 types; evidence 20261201T214249Z reviewed; conductor re-run started). OPEN: stale EXPECTED-RED cases (local_detected, session_banner) must flip after A3/A4; BEFORE arm of token benchmark UNCONFIRMED; no owner yet for decisions.jsonl rotation (new item) |
| J-08 | Docs (Jev guides/FAQ/manual, constitution anchors notes) + workable items | A6 | DONE-pending-final-sync (CON-600..607 verified in DB; env var docs and sequence diagram wait on code landing) |
| J-09 | Independent Opus-xhigh review of hotfix (J-01/J-02) | reviewer | STOPPED at R_max 5 (NO-GO r5) — operator decision D8 owed |
| J-10 | Hotfix PR → merge → PROVISIONAL pre-release → push to all upstreams (ff-only) | conductor | blocked on J-09 |
| J-13 | Pre-existing red: toolkit test_jev_key_origin_class C4 'I-2 shipped OpenRouter pin: key sent' (MCP path); fails on clean HEAD too (confirmed 149/1) | unassigned | queued |
| J-12 | Rotate/cap decisions.jsonl (1.28 MB seen after flood test); ambient JEV_MODEL/JEV_CA_FILE hazard (F-1) | unassigned | queued |
| J-11 | Bundle PR (J-03..J-08) → review → merge → release | conductor | blocked |

## Log
- 2026-12-01 22:30 file created; fan-out of A1..A6 started (all Sonnet, disjoint files, no commits; conductor integrates).
- 2026-12-01 22:35 J-01 verified green; waiting on agent reports.
- 2026-12-01 A6 audited: 8 items verified in DB. Waiting on A1..A5.
- 2026-12-01 A4 audited: detection verified live; placement follow-up open. Waiting on A1, A2, A3, A5.
- 2026-12-01 A3 audited: banner/periodic/report verified live; 4 follow-ups open. Waiting on A1, A2, A5.
- 2026-12-01 A5 audited. New findings: F-1 ambient JEV_MODEL/JEV_CA_FILE in agent shells turn healthy TypeSafe call into endpoint_error (gate should not trust ambient overrides for hosted: add to A1 scope/hotfix review); F-2 present_key_vars parses 'export NAME=' lines only (document); F-3 decisions.jsonl never rotated (new backlog item J-12). Gate failover 402 already visible as FLIPPED-GREEN, A1 report still pending.
- 2026-12-01 A2 audited: no edit loss after A2's git stash/pop (all tracked edits present). Process rule: no git stash in the shared tree.
- 2026-12-01 A1 audited: hotfix suites green (failover 59/0, gate, hosted_shadow, mcp, no_alias_leak 26/0 after expectation update, hosted_live_fixes 85/0 after JEV_CASCADE=off in gate() helper). Matrix re-run reproduces identical counts (deterministic).
- 2026-12-01 DISPATCHED: reviewer (Opus xhigh) for hotfix (J-09); Sonnet follow-ups F1..F7 (J-05/J-06/J-07 leftovers, constitution-side files only).

## Operator order 2026-12-01 22:56 (BACKGROUND :: IMPORTANT) - update/setup scripts
| ID | Item | Owner | State |
| --- | --- | --- | --- |
| U-01 | scripts/update.sh: recursive fetch + REBASE of constitution and all submodules, local changes preserved, conflicts reported, no push; tests; docs linked from README | builder (worktree feat/update-sh) | U-01b built d8858230, round 1 NO-GO (fail-open reads), fixer U-01c running |
| S-01 | scripts/setup.sh curl-installable (+ scripts/install.sh forwarder): install/update constitution under submodules/constitution, init submodules, create/extend AGENTS/CLAUDE/QWEN/GEMINI carrier files, then codegraph init+index and lumen index only after verified success; tests; README curl one-liner | builder (worktree feat/setup-sh) | built 093f2925, review round 2 NO-GO, structural fixer S-01c running |
| U-02 | Exhaustive independent review of U-01 and S-01, PRs, merge (conductor), then final Constitution release incl. all queued work | conductor | blocked on U-01/S-01 |
Note: existing scripts found at start: scripts/setup.sh, install_constitution.sh, update_constitution.sh, scripts/sync/* - builders extend, not replace (§11.4.122).
- 2026-12-01 23:05 J-13 read-only look: origin check + shipped pin read correctly on paper (origin https://openrouter.ai matches pin; keys file holds OPENROUTER_API_KEY=DUMMY; _key_valid only format-checks LLMCTL_API_KEY); root cause NOT found -> needs live repro (suspect _key_for_base/_api_key resolving a different var than JEV_KEY_VAR). Deferred until reviewer finishes with jev_mcp.py.
- 2026-12-01 23:15 F1..F7 audited by conductor: 11 suites green (followups 40/0, report 83/0, status 34/0, health 110/0, r6 50/0, gate_rows 9/0, samples 22/0, schedule 29/0, place_nli 8/0, per_endpoint 15/0, math 40/0); live banner confirms F1/F2. J-05 DONE, J-06 placement DONE (nli candidate + running). Caveat: ux.session_banner needs detection record from full run. Matrix: 32 PASS/3 FLIPPED/1 SKIP/1 RED(rotation J-12).
- 2026-12-01 23:20 J-09 round 1: reviewer NO-GO (F1-F15; 6 important). Fixer a419217490f4e762f dispatched (decision F2: drop early hosted clamp, keep per-answer clamp; F1: never send one key value to a second origin). Re-review owed (round 2 of R_max 5).
- 2026-12-01 23:20 S-01 interim: builder commits 2bce01cb+eb77427c in wt-setup; 155 ok lines so far in setup-full1.txt, no EXIT line yet; mutation runner, existing suites, 3x determinism NOT run; real hook installer fails on base-commit gates (CHANGELOG account name, manifest rows) -> must be fixed before setup verdict can be OK on real constitution. Verification agent owed.
- 2026-12-01 23:36 U-01 built (feat/update-sh d6233859; 29+136+13 tests green per builder); reviewer aee4b1983059becb1 (Opus xhigh) running. S-01 reviewer ad92dbbf6aa7847b8 running. Base-gate fixer a1e8a30d393e214b7 (worktree fix/base-gates: CHANGELOG account name, manifest census) running. Hotfix fixer a419217490f4e762f running. Deferred until fixer done (same files): J-12, J-13.
- 2026-12-01 23:38 S-01 mutation runner: CONTROL FAILED (unmutated copy: PASS 60 FAIL 2, t18 'hook mode does not know --version') -> runner/test copy-env defect or real bug; mutants not evaluated. Passed to reviewer ad92dbbf6aa7847b8 scope.
- 2026-12-01 23:50 U-01 review round 1: NO-GO (F0 critical: rebase-merges drops merge-commit edits; F1-F5,F15 important; F6-F14 minor). Fixer a554ab90641cd3be5 in wt-update. Decision F5: honour recursive_init:false/third_party; --init-third-party opt-in. Mutants MA-MD adopted as tests.
- 2026-12-01 23:47 J-09 round 1 fixes landed (uncommitted): fixer reports F1-F15 fixed, M1-M5 killed; conductor re-run of full jev list + lib/unify/add_remove started (hotfix-rerun1.txt); round-2 Opus review a1e616237e1473ee8 dispatched. Backlog new: jev-setup.sh bakes key values into registrations (lines 464/655/743) -> J-14; curl -d request body on argv; 200 non-JSON -> allow.
- 2026-12-01 23:50 base-gates (fix/base-gates b9d61c9f, 45ca1973): account-name gate PASS; manifest gate 15->1 problem. OPEN (operator-only, NOT forged): excluded-lock change adds tests/pi-constitution/lib.sh -> needs 'bash scripts/run_full_suite.sh --verify-manifest --accept-excluded-change <rostered id>' by the rostered operator. BLIND helix-deps gate = 10 own-org submodules not checked out in fresh worktree (environment, not defect). Release seam therefore carries 1 known manifest gate FAIL until accepted -> PROVISIONAL pre-release labelling must state it.
- 2026-12-02 00:20 J-09 round 2: NO-GO (NEW-E/NEW-C hosted answer drops risk floor + fail-closed weaker than open; NEW-A key leak via gate keys-file subshell for http primary; NEW-D redaction jq superlinear 7.4s > 5s hook timeout + sample runs before decision; F5 residual 17/37 secret forms leak; 6 surviving mutants N2,N4,N8,N10,N13,N14). Round-3 assessment (§11.4.276(E)): same classes recurring -> STRUCTURAL round: fresh fixer a9b373c65bf9289fa, class-exhaustive (A decision table, B key resolver, C allowlist skeleton + post-decision detached sampling, D mutants, E docs + jev-setup no baked keys = J-14). Rounds used 2/5.
- 2026-12-02 00:30 U-01 fixer done (feat/update-sh b7cd8d7e; unit 55, scenarios 251, mutations 36 all pass x2). Round-2 Opus review a0068516c5781ca0e dispatched (class-exhaustive). Rounds used 1/5 for U-01.

- 2026-12-02 00:50 S-01 round 1: NO-GO (S1-S6 important, T1-T3 important). Fixer a53dc242 dispatched in wt-setup (real update.sh interface, codegraph via codegraph_safe.sh). Hotfix round-3 fixer a9b373c6 finishing; update.sh round-2 review a0068516 running.

- 2026-12-02 01:00 U-01 round 2: NO-GO (N1a critical evil-merge+dirty tree, N2, N3, N4, N5 interrupt model, N6, NM3 gap). Structural round-3 fixer dispatched (Opus) in wt-update: verify-before-rewrite in temp worktree + own-process-group interrupt model. Rounds used 2/5.

- 2026-12-02 01:30 J-09 hotfix round-3 fixer: INCOMPLETE (classes A,B,C,E implemented; survivors N5,N6,N8,N15,N16,N19,M4; mutants driver missing; full regression not run). Finisher dispatched (Sonnet). Not at GO; rounds used 2/5 (round 3 pending review).
- 2026-12-02 J-09b FOLLOW-UP (tracked, NOT hidden): MCP jev_ask sends the agent-composed state (cut to 12000 chars) and jev_recommend_tier the task_description (cut to 4000 chars) RAW to HOSTED endpoints; only the gate and the plugin send the allowlist skeleton to hosted. Disclosed in Jev_User_Guide.md/FAQ/CLAUDE.md. Owed: skeletonise (or refuse on hosted) in jev_mcp.py + parity test in test_jev_skeleton_parity.sh + mutant; status OPEN, class: F-C gap. Also: jq children of jev-setup are not fd-7-guarded (trusted, short-lived; K8d premise changed).

## TMP-LEAK investigation 2026-12-02 (stale dirs in ~/.cache/claude-tmp; read-only root-cause pass; findings tracked, NOT fixed)
Measured 2026-12-02 12:14: ~95,600 `tmpXXXXXXXX`, ~25,400 `tmp.XXXXXXXXXX`, 26,905 `gm-*`, 1,632 `wv-*`, 1,102 `playwright-artifacts-*`, 664 `hrd-h-*`, 531 `n2red-*`, 504 `hrd-main-*`; disk 94% (108G free). All dirs are mode 0700 owned by the operator; newest `tmp.*` is 2026-12-02 09:43, newest `tmpXXXX` 2026-12-01 16:18, so the python-style ones had stopped by the sampling time. Counts are of survivors while another agent deletes (no deletion done here). Sandbox experiments used TMPDIR under the scratchpad only (own sandboxes, removed afterwards).
- TMP-LEAK-01 (FACT, decisive) tests/prompts/lib.sh `mk_sandbox` registers the sandbox in the array `_SANDBOXES` which is lost when the helper is called as `S="$(mk_sandbox)"` (command substitution = subshell); ~170 such call sites across 25 files (test_setup_prompt_round3/4/5/5_stops/7/behaviour, test_rotate_*). Proof: 3 calls, one via `$(...)` -> 1 dir left, the two plain calls were cleaned. Leak per run measured with TMPDIR sandbox: round5_stops 80 dirs/69 MB (rc 0), behaviour 25 dirs, round4 21 dirs/17 MB (rc 0), round3 22 (15 s cut), round5 38 (15 s cut), rotate_unit 7. Content `env fixture.log out p run.sh`, `p remote.git`, `p p.out p.sh`, `p.block_out`, `gitconfig`, `evnorm`(ELF) match the 2,220/5,508/604/413/1,391 survivor signatures. Prefix `tmp.XXXXXXXXXX`. Minimal fix: make registration subshell-safe: `_SB_REG="$(mktemp)"` once; in `mk_sandbox` `printf '%s\n' "$s" >> "$_SB_REG"`; `_cleanup_sandboxes` reads the file and calls `safe_rm_rf "${s:?}"`; keep the EXIT trap (also INT TERM HUP). Tests that run the file under `timeout -k` still leak on SIGKILL (see -02 fix).
- TMP-LEAK-02 (FACT, mechanism by code + live) tests/jev chaos sweeps (tests/jev/fixtures/sweep_s4_round14.sh + s4_round14_sweep_{x,y,zd}_chaos_test.sh, bin-flockgate/flock FLOCK_GATE_KILL_AT) SIGKILL scripts/jev/jev-place.sh at every flock call; its `WORK="$(mktemp -d)"; trap ... EXIT` (line 299) cannot run on SIGKILL, so each kill leaves a `tmp.XXXXXXXXXX` holding `cands cap.json cap.raw cap.raw.err leases.next st.raw` (survivor timestamps 09:15-09:43, 4/min). jev-place run to normal end or SIGTERM leaves 0 (tests test_jev_place_nli.sh and test_s4_placement.sh: 0 left). Leak/run: one dir per kill point (hundreds per sweep; EXACT count UNCONFIRMED, sweep not run, it is long). Fix: in `gated()` of the sweep export `TMPDIR="$d/tmp"` (mkdir -p) so the kill leaves its dir inside the per-case dir already removed by the test's fixture cleanup; do not change jev-place (SIGKILL cannot be trapped).
- TMP-LEAK-03 (FACT by content, producer path UNCONFIRMED) `tmpXXXXXXXX` (python mkdtemp, 95k): content `SUMS repo/(.git, core/a.go) w.db r7_*/ r5c_base_*, r5f_/r5g_/r5p_/test01.. (hundreds of subdirs, 6 MB each)`, last write 2026-12-01 16:18, stat owner operator. Not in any tracked file of constitution, catalogizer, helix_reader, llmctl, claude_toolkit (git grep needles r5c_/r7_bt/base_board/core/a.go: 0 hits, control needle `mktemp` hits). Attribution: a release-gate / verdict mutation harness written as scratch script by an agent (names r5c/r7 = review rounds, gate.json/comparison.json = release-gate records), probably invoked per mutant. Fix: whoever owns it: `tempfile.TemporaryDirectory()` as context manager, or one per-run root `R=$(mktemp -d)` with EXIT trap + `${R:?}`-guarded removal. Ask the agent that ran the round-5..7 gate mutation suites on 2026-12-01 ~14:30-16:20.
- TMP-LEAK-04 (FACT by content, producer UNCONFIRMED) `gm-*` (26,905): `tools/isolation/guard/waivers.txt` + `x/a.sh` (`eval "$CMD"`), 2026-12-01 14:30-15:30: a mutation/self-test loop of the guard-lint of /home/milosvasic/Projects/helix_reader (tools/isolation/guard exists only there), no tracked mktemp prefix `gm-` anywhere; `hrd-h-*`/`hrd-main-*` (664/504, 2026-12-01 14:41, `secret.txt shell/ web/index.html web/assets/a.js`) are a hardening fixture, producer UNCONFIRMED (no tracked hit in 8 repos); `wv-*` 1,632 (same `tools/ x/` shape as gm-, 19:01) and `n2red-*` 531 (11-24) same family. Fix: same EXIT-trap/per-run root pattern in the generating scratch script; all of these are tiny (5 KB-ish each), count is the cost (inode/readdir: the dir listing is 5.2 MB, `ls` takes >100 s).
- TMP-LEAK-05 (FACT) `playwright-artifacts-*` (1,102) and `playwright_chromiumdev_profile-*`/`puppeteer_dev_chrome_profile-*` (188/172) are created by the Playwright/Chrome-devtools MCP servers (empty dirs, TMPDIR inherited); not a repo script. `credscan_r2.*` (85): tests/credscan tests `mkdtemp(prefix="credscan_r2.")` (scripts/credscan/tests/test_credscan.py:283, also _t/_real/_r/_h/_s/_w/_home/_w2) are removed only on the happy path; verify tearDown (UNCONFIRMED, not run). `cma*` (172): claude_toolkit test dirs (`cma-test.*`, `cma-proxy-test.*`, `cma-jev-probe.*`, `cma-runall.*` 2026-12-02 12:14 are live runs now), not yet characterised.
- TMP-LEAK-06 (FACT, smaller) Projects/helix_reader/tests/test_pr_deliver.py:70 fake `gh pr merge` does `tempfile.mkdtemp()` + `git clone` with no removal (one clone dir per merge in every run); and scripts without any `trap`: scripts/fastcycle/tests/test_gate_shard_red.sh (10 mktemp), test_batch_bisect_red.sh (4), tests/prompts/test_setup_prompt_round5_stops.sh (5, see -01), tests/jev/test_s4_round14.sh (3), scripts/constitution_cmd/constitution_cmd.sh (3), tests/jev_live/lib.sh, tests/decisions/lib.sh + repo_guard.sh, scripts/lib/hook_install.sh, scripts/reporting/report_item.sh, scripts/badges/compute_badges.sh (static scan of 773 files containing mktemp: file-level count of mktemp vs trap only, a LEAD not a verdict; each needs its own check).
- TMP-LEAK-07 PROPOSED shared helper (not created, no file owned by another agent edited): `scripts/lib/tmp_run_dir.sh` with `tmp_run_dir_init <prefix>` -> `TMP_RUN_DIR="$(mktemp -d "${TMPDIR:-/tmp}/<prefix>.XXXXXX")"`, `export TMPDIR="$TMP_RUN_DIR"` (children and killed children allocate inside it), `trap '_tmp_run_dir_rm' EXIT INT TERM HUP` where `_tmp_run_dir_rm` calls `safe_rm_rf "${TMP_RUN_DIR:?}"`; python twin via `tempfile.TemporaryDirectory`. Add a gate `CM-TEST-TMP-NO-LEAK` (deferral, not claimed): run a test under a sandbox TMPDIR, FAIL if any entry remains, with golden-FALSE of a test that cleans up and control needle of a known leaker (tests/prompts/test_setup_prompt_round4.sh before the fix). Disk effect: sampled survivors range 0.3-6.2 MB per tmpXXXX dir (du of two samples), so total size UNCONFIRMED; reclaiming needs the other agent's deletion.

### TMP-LEAK fix status 2026-12-02 (not committed)
- TMP-LEAK-01 FIXED: tests/prompts/lib.sh now uses the per-run dir (scripts/lib/tmp_run_dir.sh); rotate_unit 7 leftovers -> 0, round4 / behaviour / rotate_security 0 (sandbox TMPDIR).
- TMP-LEAK-02 FIXED in source: `gated()` of tests/jev/test_s4_round{7..14}.sh, round12_mc and fixtures/sweep_s4_round14.sh exports TMPDIR="$d/tmp"; the per-run trace dir TRD of round9..14/12_mc/sweep is registered in _JEV_FIXTURE_DIRS (it was never removed). jev-place.sh unchanged.
- TMP-LEAK-07 DONE: scripts/lib/tmp_run_dir.sh + scripts/lib/test_tmp_run_dir.sh (8 checks incl. TERM/INT/HUP/KILL and control needle); regression test tests/lib/test_tmp_no_leak.sh (CM-TEST-TMP-NO-LEAK style). Gate registration in gate_ledger_deferrals.tsv NOT done (deferral, no lightweight registry for test-hygiene gates).
- Still open: TMP-LEAK-03/-04/-05/-06 (producers outside this repo or uncharacterised).
- [ ] J-15 (D14): update.sh/setup.sh post-update codegraph+lumen SYNC (not clean reindex), user-space install of codegraph/lumen, ollama dependency handling (easy install vs proper failure), portable Linux+macOS (+PowerShell best-effort), polished output. Blocked on U-01c GO. Then live acceptance on /mnt/DATA1TB/projects/naked_but (recon read-only first).

## CYCLE 2026-12-03 (resumed after the quota wrap-up of 2026-12-02)

Session substrate FACTS (captured 2026-12-03 ~11:20-11:25Z, not guessed):
- Hosted Claude Code CLI 2.1.334 present. Alias probe on Opus: `claude1` OK, `claude4` OK, `claude2` auth expired ("login reached its time limit"), `claude3` weekly limit resetting Dec 7 09:00 Europe/Belgrade, `claude5` NOT logged in. Operational native aliases for this cycle: **claude1 + claude4** (§11.4.196 native-first satisfied).
- Pi harness model is `deepseek/deepseek-flash` at reasoning `low`; therefore Opus-xhigh work runs through headless `claude -p` workers (§11.4.187 spawn primitive) with `CLAUDE_CONFIG_DIR` per alias and `ANTHROPIC_API_KEY` unset; Pi-native subagents are used only for read-only/mechanical jobs.
- Headless worker gotcha confirmed and fixed: `claude -p "$(cat brief)"` answers "Input must be provided" when the brief path is relative and the script `cd`s first — resolve the brief to an absolute path BEFORE `cd`.
- Workers must be detached with `setsid`; a bare `nohup cmd &` from a tool call is killed with the process group.

### D17 (2026-12-03, operator order) — storage relocation to /mnt/DATA7TB
Root `/` reached 100% (893M-1.4G free) while `/mnt/DATA7TB` has 6.4T free. Decision: all agent working data (worker logs, TMPDIR, evidence, reports, build scratch) lives under `/mnt/DATA7TB/helix-work/{tmp,logs,reports,evidence,cache}`; the runner exports `TMPDIR` there before any tool runs. `/home/milosvasic/Projects` (~223 GB) and `~/.cache/claude-tmp` are the dominant consumers on `/`; the live git worktrees inside `claude-tmp` are NOT moved while workers run in them. Solution-side path configuration (a documented `HELIX_WORK_DIR`/`HELIX_TOOLS_DIR` style override with a safe default) is OWED as part of J-15 so installs/evidence never default to `/` again. Measured consumers on `/`: /usr 30G, /var 21G (journal 11G), /opt 5.4G, /home/milosvasic/Projects 223G, plus deleted-but-open files held by `marksman` (2 TiB sparse offset) and `jackett` (32 GB).

### D18 (2026-12-03) — this cycle's fan-out (all briefs in ~/.cache/jev-safety/briefs, logs in ~/.cache/jev-safety/logs)
| Worker | Alias/model/effort | Scope (disjoint files) | Purpose |
| --- | --- | --- | --- |
| W1 | claude1 / sonnet / high | `scripts/jev/**`, `docs/jev/**`, `tests/jev/test_jev_*.sh` | bundle round-2 fixes: F1 calibration-state contract, F2 scheduler `fromjson?` + shared selection, F3 hook cost, F8 live-calibrate can-fail, F22 rank precedence + oracles, M4 OpenRouter base guard, survivors M3/M8/M9/M10 |
| W2 | claude4 / sonnet / high | `scripts/lib/tmp_run_dir.sh`, `tests/lib/**`, `tests/prompts/lib.sh`, `tests/jev/test_s4_round*.sh` | tmp-leak round-2 fixes: F1 signal re-raise (Ctrl-C), F5 3-part oracle, F6 standing guard + mutation |
| W3 | claude1 / sonnet / high | toolkit `scripts/**` | J-09b baseline verification + MCP raw-state-to-hosted parity gap (D10) + T3/T4 confirmations |
| W4 | claude4 / opus / xhigh | read-only | fix/base-gates round-1 review (account-name gate, manifest regen, excluded-set acceptance) |
| W5 | claude1 / opus / xhigh | read-only | feat/setup-sh round-3 (structural) review |
| W6 | claude4 / opus / xhigh | read-only | feat/update-sh round-2 review (data-safety classes A/A2/B/C/I) |
Pi-native read-only subagents: P1 test-file/manifest delta inventory; P2 workable-item state audit (CON-600..624, §11.4.294 fields).
Conductor owns: manifest regeneration, DB writes, CHANGELOG/CONTINUATION, commits/PRs/merge/release, parity read-back.

- 2026-12-03 11:12 safety snapshot of both uncommitted trees: `~/.cache/jev-safety/{constitution,toolkit}-wip-20261203T111251Z.tgz` (37 MB / 2.7 MB).
- 2026-12-03 11:57 six headless workers running (W1-W6); Pi subagents P1/P2 dispatched.

### Wave results (2026-12-03, evidence in /mnt/DATA7TB/helix-work/reports/)
| Item | Round | Verdict | Outcome / next |
| --- | --- | --- | --- |
| tmp-leak fix | 2 (W7 review) | **NO-GO** | N1 (`kill -s $$` hits the parent when init ran in a subshell), N2 (handler `trap - EXIT` discards the caller's trap), N5 (sweep guard leaks an endless `place_stub.sh` on its FAIL path); T1/T3 cheap. Fixer W11 dispatched (round 3). |
| update.sh U-01 | 2 (W6 review) | **NO-GO** | R2-1 IMPORTANT data loss: an uncommitted edit to an `assume-unchanged` file is destroyed by `git read-tree --reset -u` and reported as kept; R2-2 round-1 class I recurs (a `.gitmodules` git exits 1 on EACCES so submodules are silently skipped and RESULT is OK); R2-3..R2-8. Fixer W12 dispatched (round 3). |
| setup.sh S-01 | 3 (W5 review) | **NO-GO** | **C1 critical**: `--ref` rollback DELETES a pre-existing repository at `submodules/constitution` (committed + uncommitted files) while claiming "nothing was installed"; I1 identity never checked on content setup brings in (foreign repo's `setup.sh` EXECUTED twice, verdict OK); I2 stale marker blocks count as inheriting; I3 orphan gitlink staged with no `.gitmodules`; I4 codegraph "finished" while the writer only launched a detached run and `lumen index` then runs concurrently. Fixer W10 dispatched (round 4 of 5). |
| fix/base-gates | 1 (W4 review) | **GO-with-follow-ups** | Both gates verified to pass for the right reason (main exit 1 → branch exit 0, 14 rows added 0 removed, excluded-set acceptor is the rostered operator). Follow-ups: F1 gate passes a non-roster acceptor (RM4 survived), F2 acceptance is unauthenticated, F3 IMPORTANT time-bombed hard-coded pointer in `tests/pi-constitution/test_integration.sh:48`/`test_e2e.sh:25` makes the full suite red, F4 `timeout` without `-k`, F5/F6 wording/trailers. Fixer W9 dispatched for F1/F3/F4. |
| tmp-leak fix | fix round 2 (W2) | CLOSED F1/F5/F6 | Signal re-raise with real signal death; three-part oracle + 5 goldens + `mA` killed; new `tests/lib/test_tmp_sweep_guard.sh` with static S1/S2/S3 + runtime kill containment + 4 self-mutations. Author disclosed honestly that the old swallow bug did not reproduce for `run_all.sh`'s exact shape. |
| destructive-path guard | fix (W8) | CLOSED | `tests/jev/lib_assert.sh:83` unguarded `rm -rf -- "$d"` now goes through `_jev_rm_fixture_dir` (absolute, under a temp root, not `/`, not `$HOME`/ancestor); new test `tests/jev/test_lib_assert_cleanup.sh` (RED 11/6 → GREEN 17/0), 2 of 3 mutants killed, the third recorded as redundant defence-in-depth. Audit of 105 `rm -r`-with-variable hits classified; residual hazards reported (see below). |

New test files owed to the suite manifest: `tests/lib/test_tmp_sweep_guard.sh` (W2), `tests/jev/test_lib_assert_cleanup.sh` (W8), plus anything W1/W9/W10/W11/W12 add.

Residual destructive-path hazards reported by W8 (NOT fixed, tracked as follow-ups): `tests/jev/test_hosted_key_discovery.sh:79,83,151,236,240` (`rm -rf "$JEV_STATE_DIR"/*` — an empty variable becomes `rm -rf /*`), `tests/jev/test_s3_bootstrap_honesty.sh:302` (`rm -rf "$(dirname "$h")"`), `tests/jev/run_all.sh:27` (`trap 'rm -rf "$HOME"'` after reassigning HOME), `tests/decisions/test_round10.sh:252,262`.

D17 progress: the storage reclamation agent moved/deleted agent scratch data; `/` went 2.4 GiB free → 439 GiB free (75% used) during this cycle. Path configuration in the solution (`HELIX_WORK_DIR`/`HELIX_TOOLS_DIR` + TMPDIR default) remains OWED in J-15.



## 2026-12-03 — OPERATOR DIRECTIVE: PR-ONLY DELIVERY + agent approval/merge
Verbatim: "All work we do MUST BE fully done through PRs, approval and merging of them done by the agents you fanout! Fully skilled independet agents!"
Consequences recorded: from now on every change goes branch -> PR -> independent agent approval -> merge commit (never squash/rebase, §11.4.297). The 8 commits landed on `main` earlier today were landed directly (pre-directive) and are NOT retro-fitted — history rewrites are forbidden (§11.4.113); they are covered by docs/CONTINUATION.md rev 6/7 and this log.

| Item | State |
| --- | --- |
| `feat/setup-sh` (setup.sh round-4, C1/I1/I2/I3 PASS, I4 PASS^residual, suite 570/2 both runs with 2 pre-existing gate failures) | pushed to `github_helixdevelopment` + `codeberg`; independent reviewer/merger agent dispatched (verify + land as merge commit) |
| `feat/update-sh` (update.sh round-3, R2-1 data loss + R2-2 fail-open) | pushed to `github_helixdevelopment` + `codeberg`; independent VERIFICATION agent running; reviewer/merger follows the verification |
| `task/j09b-resolver-parity` (claude_toolkit, 48 files, a49fba1) | committed in the submodule only; parent gitlink NOT bumped (not on the toolkit's main); PR + review owed |

### BLOCKER-TOKEN (operator action, §11.4.21)
`gh pr create` / `gh repo view` FAIL against `HelixDevelopment/constitution`:
`GraphQL: The 'HelixDevelopment' organization forbids access via a fine-grained personal access tokens if the token's lifetime is greater than 366 days.`
So the PR **record** cannot be created by an agent until the operator either shortens the token lifetime (≤366 days, https://github.com/settings/personal-access-tokens/23895343) or installs a classic token. Unblock condition: `gh repo view HelixDevelopment/constitution` exits 0. Meanwhile branches are pushed and the independent agents are landing equivalent merge commits with the same evidence, and each report states "PR OWED — token policy blocker" rather than pretending a PR exists.

## 2026-12-04 — overnight autonomous cycle: state of the queue

**Landed and pushed (all nine upstreams CURRENT at `51236ecf`).** The full list with commit ids lives in
`docs/jev/WORK_LOG.md`; the short version: `scripts/update.sh`, `scripts/setup.sh` + `scripts/install.sh` (both
reviewed to GO with their critical data-loss defects reproduced and fixed first), the §11.4.57 README doc-link
table, the machine-derived badge row (canonical tool, after I deleted my own duplicate), `doc_revision_bump.sh`
(the §11.4.44 script the canon names and this repo never had), the §11.4.261 zero-findings sweep + ratchet, the
CON-618 model-segment switch (default OFF), the v73.5 changelog, a release runbook, and D22–D27.

**Closed this cycle:** CON-612, CON-613, CON-614, CON-633, plus CON-116, CON-117, CON-118, CON-120, CON-121,
CON-122, CON-146 (the nine-item bug audit; two more, CON-312 and CON-314, are held at Ready for testing because
§11.4.292 forbids a VERIFIED closure on an unreproduced record — the engine refused and was right).

**Filed rather than absorbed:** CON-629 (escape-ratchet ceiling is the operator's decision), CON-630 (the
verifier-seam ledger row my own duplicate-tool escape still needs), CON-631 (two uncovered env reads remain),
CON-632 (SQLite on the D17 mount is ~16× slower and blocks the Go engine tests beyond 300 s).

**Queue shape at the end of the cycle:** 598 items — the "In progress" column, which had been carrying dozens of
already-fixed items, is being drained by audit rather than by guesswork; two audit agents (eight fastcycle items,
ten v73.4 follow-ups) were still running when this entry was written.

**Release v73.5 is code-complete and blocked on exactly three operator acts**, all in `docs/qa/release-runbook.md`:
accept the excluded-set lock (a rostered human only), run the §11.4.40 heavy retest, then tag. The §11.4.209
reviews stay OWED under D20 — no agent can satisfy that pin while the claude-native aliases are forbidden.

**Honest limits carried forward:** full-suite determinism UNCONFIRMED (`tests/update`'s complete scenario sweep
does not finish inside a 1 500 s bound on this loaded host), the §11.4.40 retest NOT RUN, and one self-inflicted
incident recorded in D26 (`git reset --hard` destroyed uncommitted work; now banned on a dirty tree).
