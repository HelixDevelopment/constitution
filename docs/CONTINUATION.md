# CONTINUATION — resume point for a fresh session (type just: `continue`)

| Field | Value |
| --- | --- |
| Revision | 29 |
| Created | 2026-11-05 |
| Last modified | 2026-12-24T11:05:00Z |
| Status | active |
| Mandates | §12.10 continuation, §11.4.131 session-resumption |
| Supersedes | Revision 7 header (2026-12-03 22:29 UTC), whose `main` claim (`101ea690`) was 166 commits behind HEAD when this revision was written |

## Table of contents

- [REV 23 — 2026-12-22 state at 14:20 CET (READ FIRST; supersedes REV 22 where they differ)](#rev-23-base-refreshed-through-revision-29-2026-12-24--read-first-supersedes-rev-22-where-they-differ)
- [REV 22 — 2026-12-09 night wrap-up (superseded by REV 23; kept as history)](#rev-22--2026-12-09-night-wrap-up-superseded-by-rev-23-kept-as-history)
- [READ THIS FIRST](#read-this-first)
- [CURRENT STATE](#current-state)
  - [Read these five sections first](#read-these-five-sections-first)
  - [The wave queue owns the loop — `wave_supervisor.py`](#the-wave-queue-owns-the-loop--wave_supervisorpy)
  - [The multi-subscription workstream and its blocker (corrected)](#the-multi-subscription-workstream-and-its-blocker-corrected)
  - [The v74 tag bar: 34 items in, 502 deferred by class](#the-v74-tag-bar-34-items-in-502-deferred-by-class)
  - [SpecKit spec 002 (v77) — unblocked, and its task list is NOT the queue](#speckit-spec-002-v77--unblocked-and-its-task-list-is-not-the-queue)
  - [Session corrections a successor MUST carry](#session-corrections-a-successor-must-carry)
  - [The two findings that change the picture](#the-two-findings-that-change-the-picture)
  - [Why NO release tag yet](#why-no-release-tag-yet)
  - [Standing constraint on every parallel wave](#standing-constraint-on-every-parallel-wave)
  - [Release state of `helixconstitution-v73.6`](#release-state-of-helixconstitution-v736)
  - [What the last cycles actually did (`git log --oneline -25`)](#what-the-last-cycles-actually-did-git-log---oneline--25)
  - [Outstanding work — counted, not remembered](#outstanding-work-counted-not-remembered)
  - [Known blockers (stated honestly)](#known-blockers-stated-honestly)
- [RESUMPTION CHECKLIST — run these before acting on anything above](#resumption-checklist-run-these-before-acting-on-anything-above)
- [HISTORY — dated records, kept for the decision trail, NOT current state](#history-dated-records-kept-for-the-decision-trail-not-current-state)
- [HISTORY — REV 12, 2026-12-04 21:45 UTC (§11.4.294 reproduction-state remediation)](#history-rev-12-2026-12-04-2145-utc-114294-reproduction-state-remediation)
- [HISTORY — Revision 7 body (2026-12-03 22:29 UTC; superseded)](#history-revision-7-body-2026-12-03-2229-utc-superseded)
  - [RESTART NOTE (read first)](#restart-note-read-first)
  - [OPERATOR CONSTRAINT IN FORCE](#operator-constraint-in-force)
  - [State at write time (rev 7)](#state-at-write-time-rev-7)
  - [In flight at write time (rev 7)](#in-flight-at-write-time-rev-7)
  - [Owed at write time (rev 7), in priority order](#owed-at-write-time-rev-7-in-priority-order)
  - [Host facts (rev 7)](#host-facts-rev-7)
- [HISTORY — REV 7 ADDENDUM, 2026-12-03 18:10 UTC (state after the verification wave)](#history-rev-7-addendum-2026-12-03-1810-utc-state-after-the-verification-wave)
- [HISTORY — REV 8, 2026-12-03 19:20 UTC (autonomous overnight mode, operator AFK)](#history-rev-8-2026-12-03-1920-utc-autonomous-overnight-mode-operator-afk)
  - [Landed since rev 7](#landed-since-rev-7)
  - [Owed at rev 8, in priority order](#owed-at-rev-8-in-priority-order)
  - [Needed the OPERATOR at rev 8 (as recorded then)](#needed-the-operator-at-rev-8-as-recorded-then)
- [HISTORY — REV 9, 2026-12-04 00:40 UTC (overnight cycle, second stretch)](#history-rev-9-2026-12-04-0040-utc-overnight-cycle-second-stretch)
  - [Landed since rev 8 — the release was then code-complete](#landed-since-rev-8-the-release-was-then-code-complete)
  - [Gate state at rev 9](#gate-state-at-rev-9)
  - [Release v73.5 as it then stood: three operator acts (`docs/qa/release-runbook.md`)](#release-v735-as-it-then-stood-three-operator-acts-docsqarelease-runbookmd)
  - [Still owed to the operator at rev 9](#still-owed-to-the-operator-at-rev-9)
- [HISTORY — 2026-12-04 ~22:00 UTC, CON-583: `fc_timer` selftest — two root causes, both fixed](#history-2026-12-04-2200-utc-con-583-fc_timer-selftest-two-root-causes-both-fixed)


## REV 23 base, refreshed through revision 29 (2026-12-24) — READ FIRST; supersedes REV 22 where they differ

Written 2026-12-22 on vehicle `task/v74-docsync-2026-12-22` cut from `github/main` = `2c9c09f5`, on the operator's order of
2026-12-22 14:15 CET to keep every doc, workable item, issue, continuation doc and memory current. Facts below were read with
`git` / `gh` that day; anything not read is marked. REV 22 below is still the record of the 2026-12-09 recovery state; its
"no release tag yet" and wip-vehicle tables are history unless git says otherwise.

### Refresh of revision 29 (2026-12-24) — corrections to revision 28, read this first

- **Retest evidence, stated precisely.** Revision 28 said "the retest has NOT been run"; that was false and is withdrawn. Two retest launches exist under `/mnt/DATA7TB/helix-work/release/` (read, not re-run): `retest1` (2026-12-23 00:56, commit `2fca6975`, rc 9, REFUSED-TOPOLOGY: five nested submodules uninitialised, nothing ran; launch trap: initialise the nested submodules first) and `retest2` (same commit, 2026-12-23 01:01 to 14:44, about 13 h 42 min, rc 1, `RESULT: FAIL`, the tree changed during the run). Raw line-prefix counts in the retest2 log: 188 PASS, 79 FAIL, 44 ERROR, 27 TIMEOUT, 48 SKIP, 279 NOT-RUN (raw prefixes, not the runner's own totals). Many of the triage PRs #107 to #131 exist because of its findings. True now: **no retest has been run at `65585fce` (or any later commit) and there is no passing retest evidence** (only `retest-latest.json.TEMPLATE`). The retest estimate of 8 to 10 hours is superseded by that 13 h 42 min measurement (which did not complete).
- **Validation at `2fca6975` ended** 2026-12-22T23:53:17Z with verdict PARTIAL-COVERED, items=57 tests_run=41 pass=22 fail=0 (covered=2 unmapped=49 red_missing=31); it is no longer PENDING. The run at `9cd9dc10` ended FAIL (revision 26). Wording below that calls either run pending is history.
- **PARTIAL-SKIPS is DECIDED** (operator answer to an interactive question, 2026-12-24 about 11:45 CET, relayed by the conductor, option D): add a reviewed `PASS-FULL-WITH-TOPOLOGY-GAPS` verdict with a checked-in per-member skip map. Implementation is in progress on branch `task/v74-topology-gaps`; nothing of it is landed, so the retest still cannot reach PASS-FULL. Context: 42 fastcycle members skip for lack of consumer data (31 honest, 5 partial, 4 other, per the conductor's question text).
- **`huge_blockers.tsv`** is on `main` since #116 (header only, no rows; the operator stated no huge blocker is open). It is not an open operator item. **CON-668 is decided** (not an L7 invariant; PROVISIONAL class); any older text below saying "OPERATOR DECISION OPEN" or blocking the tag on it is superseded.
- **Open drafts at this refresh** (state read with `gh pr view`): #127 (slow mutation tests, head `f0625d25`), #130 (triage of the 36 unguarded done-claims, proposal), #131 (triage B10, retest residuals), #132 (CON-423/CON-436 history scan tests). Not landed; nothing of them is claimed. `main` is still `65585fce` (merge of #128). `CM-HOST-LIMITS-DERIVED`: the PASS reported for #129 was on its own branch with `--base-ref ffe50a8e`, not measured on `main` after #128 (the "back to green" wording of revision 28 came from the PR title).
- Revision 28's own operator-only bullet is amended by the two points above (PARTIAL-SKIPS decided; `huge_blockers.tsv` removed from the list).

### Refresh at `65585fce` (revision 28, 2026-12-24) — V74 is NOT released; STOP after V74

- **V74 is NOT released.** No production tag was read as existing in this refresh (the last read of `git ls-remote --tags github` was on 2026-12-23: only `helixconstitution-v74-pre-1` and `-pre-2`; not re-read now). After V74 is released the work STOPS and waits for operator V75 materials (memory `project_stop_after_v74.md`, relayed).
- `main` = `65585fce` (merge of PR #128; read with `git log github/main` on 2026-12-24). Landed since `f12d3056` (merged state read with `gh pr view N`, merge ids as GitHub reports them): #121 `15961a4c` triage B1 (runner unit umask/signals, export-freshness M0 on a scratch copy; no longer a draft), #124 `8168308d` evidence census allowlist, #123 `23278a4f` honest SKIPs for T119/T116, #122 `53cdc62f` B5 slow-unit timeout rows, #125 `9ad9b3ab` CM-AGENT-TYPE-LABEL R5/R9 re-anchored and R33 emulated, #126 `ffe50a8e` B6 env-only units, #129 `f683efab` run_all.sh member timeouts, `--shard K/N` sharding, `CM-HOST-LIMITS-DERIVED` back to green, #128 `65585fce` B8 (ledger-kill rerun, states runner SKIP 77, label-sync test races, B2 mutant). Parity of the upstreams was NOT re-read for this file.
- **In fix round, not landed:** #127 (slow mutation tests: item_history fsync, pin mutation jobs sharded `MUT_SHARD=k/6`, rulediff root); open, draft, review round 1 answered, head not re-read for this file. Its own body says the at-most-3600-s-per-shard target is MISSED (shard 1 of 6 measured 7009 s; shards 2-6 NOT measured, their rows are estimates). No result of #127 may be claimed. This docs PR is #100.
- **No retest at `65585fce`.** `recent_work_validate.sh --write` was not run at `65585fce` and no validation of it is claimed; no `run_full_suite_guarded.sh --include-heavy` run exists at `65585fce`. (Correction in revision 29: retest1 and retest2 DID run at `2fca6975`; see the revision 29 refresh above.)
- **PARTIAL-SKIPS (from PR #129 body, R2-4; DECIDED, see the revision 29 refresh above, option D).** A shard containing members that exit 77 (honest SKIP) is itself a SKIP unit, so a heavy run from a standalone clone ends PARTIAL-SKIPS and cannot reach PASS-FULL. Nothing is masked. The options were a topology map, supplying the consumer files, or accepting PARTIAL-SKIPS. The PR names 42 members that returned rc=77 in the review sweeps (list in the PR #129 body; sweep conditions may differ from a shard run, per-shard split `UNCONFIRMED:`); also unexplained: `test_review_record_skip_status_red` K3 rc 1 (want 77), cause not established. 
- **Operator decisions already relayed (2026-12-23, unchanged):** register test B2 updated; env passthrough, not SKIPs; CON-668 is NOT an L7 invariant (stays PROVISIONAL); no huge blocker open. No new operator decision was recorded since, none is invented here.
- **Operator-only list (unchanged, each is the operator's):** `CON-498` confirm or change the author-only reviewer answer; `CON-574` rotate reported credentials in 27 own-org repositories; `CON-645` consent to arm the §11.4.210 capture hook; release tokens in the real HOME; the QA approval file `engine-written-qa-approval.txt` (see serial tail row 7); and open questions 1-6 of the refresh at `f12d3056` below (question 4, the red-by-design T119/T116 tests, is partly answered in code by #123 as honest per-section SKIPs, the convention question itself stays open).
- **Follow-ups:** every `CON-PENDING-*` placeholder named in PRs #121 to #129 is in the register [`unfiled_followups_prs_94_102_2026-12-22.md`](findings/unfiled_followups_prs_94_102_2026-12-22.md) revision 6. No real id was minted by hand and none is claimed; Roadmap-Item trailers naming `CON-PENDING-*` are placeholders, not tracker ids.
- Validation state of this docs PR (own run, throwaway clone): see the PR body; the `.html` / `.pdf` twins of this file were not regenerated and lag this revision.

### Refresh at `f12d3056` (revision 27, 2026-12-23) — V74 is NOT released; STOP after V74

- **V74 is NOT released.** No production tag exists (read 2026-12-23: `git ls-remote --tags github` shows only `helixconstitution-v74-pre-1` and `-pre-2`). After V74 is released the work STOPS and waits for operator V75 materials (memory `project_stop_after_v74.md`, relayed).
- `main` = `f12d3056` (merge of PR #119). Landed since `2fca6975`, with merge ids as GitHub reports them: #107 retest fixes 1, #108 retest fixes 2, #109 fk probe / anchor_lib / detect_mutation sharding, #110 retest fixes 4, #111 sweep-3 fixes, #112 declared per-unit timeout table, #113 intake-lint anchors, #114 retest fixes 8, #116 register test B2 plus header-only `huge_blockers.tsv`, #117 triage B3, #120 triage B4 (sigwin calibration, signal-launch hygiene), #118 runner env passthrough (replaces #115 part B), #119 triage B2 (stale anchors, review_record ledger regenerated: 345 mutants, all killed or listed equivalent). #115 was CLOSED unmerged (3-round cap, NO-GO; structural replacement #116 plus #118). Upstream parity of these landings was **not read** for this file.
- **In progress, not landed:** #121 (triage B1: runner unit umask/signal defaults, export-freshness M0 on a scratch copy; draft, PROVISIONAL, review owed) and the B5 timeouts work (no PR number read). No result of either may be claimed. This docs PR is #100.
- **Operator decisions of 2026-12-23 (relayed answers, about 16:20; zone not stated):** (1) register test B2 is updated to expect relinking (CON-655 link authority stays); implemented by #116. (2) The retest gets env passthrough, not SKIPs; implemented by #118 (`config/full_suite_env_passthrough.tsv`, `HELIX_RETEST_ENV_PASSTHROUGH`). (3) CON-668 is NOT an L7 invariant: it stays in the PROVISIONAL class and is listed in the changelog; this closes the decision recorded as open in the 2026-12-22 refresh below. (4) The operator states no huge blocker is open; `docs/qa/release-evidence/huge_blockers.tsv` is header only (#116). Recorded in the memory file `project_operator_decisions_2026_12_23.md`; no row was added to `docs/requests/history.md` (the ledger has no entries for 2026-12-23 and the verbatim prompts were not read).
- **Follow-ups:** every `CON-PENDING-*` placeholder named in PRs #107 to #121 is in the register [`unfiled_followups_prs_94_102_2026-12-22.md`](findings/unfiled_followups_prs_94_102_2026-12-22.md) revision 5. No real id was minted by hand.
- **Open operator questions (not decided; each is the operator's):**
  1. Evidence census and structure reds (CON-446 owner): allow rows, or route the reads through the helper.
  2. `XDG_RUNTIME_DIR` in the retest unit env: recommendation is to keep it out (#121 does not ship it).
  3. The 36 unguarded done-claims (custody sweep, #117 unit (a)): demote/reopen, or register real guards.
  4. Red-by-design tests `test_token_stability_red` (T119) and `test_tool_deferral_red` (T116): no repo convention for expected-red yet.
  5. `test_check_deps` rm-guard PATH caveat: launch the retest from the operator's shell, not from an agent environment.
  6. Open since earlier: tokens (release tokens in the real HOME), CON-574 rotation, CON-498 reviewer answer, CON-645 capture hook, and from #114 the `test_remint_ids` engine-vs-test question, the `landing_drift` allowlist and helper-module unit classification.
- No validation at `f12d3056` is claimed. (Revision 29: the retest runs retest1/retest2 at `2fca6975` exist; see above.) The run state of 2026-12-22 below is history.

### Refresh at `2fca6975` (revision 26) — V74 is NOT yet released

- **V74 is NOT released.** No production tag exists. Do not report it as released.
- `main` = `2fca6975` (merge of PR #106). Landed after #102: #103 `4278b62f` (stale anchors 2), #104 `3e66e599` (created_at runner stale equivalence), #105 `8ace00d8` (r6 host skip), #106 `2fca6975` (r22 lumen M10). Per the landing reports #103/#104 and #106 reached 8/8 upstreams CURRENT; the #105 landing report was not read for parity.
- Unfiled follow-ups (placeholders only, no ids minted): #103 D1-D4, #104 E1, #105 N1-N7 (N1-N4, N5d, N6d, N7), #106 N1-N3 (`CON-PENDING-R22-LUMEN-N1..N3`); see the register [`unfiled_followups_prs_94_102_2026-12-22.md`](findings/unfiled_followups_prs_94_102_2026-12-22.md) revision 4.
- Validation: run 4 at `9cd9dc10` ended **FAIL**, its only failure being the created_at runner stale-equivalence, fixed by #104. The validation at `2fca6975` later ended PARTIAL-COVERED, 0 failures (revision 29). The retest was run twice at that commit (retest1 REFUSED-TOPOLOGY, retest2 FAIL; revision 29).
- CON-668 stays an open OPERATOR decision (inside the 98-item bar). The operator-only items list is unchanged.
- The sections below that name `9cd9dc10` as `main` describe the earlier state and are history.

### Where `main` is

- `main` = `9cd9dc10` (merge of PR #102), after #101 (`958757a0`) and #102 (`9cd9dc10`) landed. Parity: all 8 declared upstreams CURRENT at `9cd9dc10` (parity 8/8), per `/mnt/DATA7TB/claude-tmp/reviews/pr102/landed.md` (push_all_upstreams --apply then verify_upstream_parity, exit 0); that landing report was read, the upstreams were not re-read for this file. Earlier on 2026-12-22 `main` was `2c9c09f5` (merge of PR #99). Codeberg was removed from the declared upstream set.
- PRs landed on 2026-12-22 (merge tips; #101 `958757a0` stale-anchor fixtures, #102 `9cd9dc10` created_at runner shards, also landed): #94 CON-537 slice 1, full-suite excluded set accepted (`0b7abe25`); #95 git-env census
  CON-653, unscrubbed 18 to 0 (`23fa04b6`); #96 tracker refresh for PRs #76-#95, PROVISIONAL (`f593d307`); #97 section 11.4.305
  fix plus in-repo independent digests (`6f0bf4bd`); #98 applier evidence-root regression, CON-313 (`7e171e85`); #99
  recent-work aggregator coverage, CON-262 (`2c9c09f5`); #101 and #102 as above.
- Placeholders PRs #94 to #102 left unfiled: [`docs/findings/unfiled_followups_prs_94_102_2026-12-22.md`](findings/unfiled_followups_prs_94_102_2026-12-22.md).
  No id was minted by hand.

### Recent-work validation history (section 11.4.46)

- At `f593d307` the rehearsal (throwaway clone, fake HOME) gave `recent_work_validate.sh --write` verdict **FAIL**: items=57,
  tests_run=40, pass=14, fail=4, skip=3, unmapped=49, red_missing=31; run A hit its own 1500 s cap (rc=124), run B rc=1 after
  2592 s. Two failing tests were named (the created_at mutation runners, labelled CON-651 by the validator's mapping; PR #98 states that label is wrong: CON-651 is the exporter header item and the parent is CON-313; Go "module lookup disabled by GOPROXY=off" is
  likely caused by the empty HOME, **UNCONFIRMED**); the other two were not identified. Source: `/mnt/DATA7TB/claude-tmp/reviews/rehearsal/report.md`.
- At `6f0bf4bd` a FAIL had three causes the conductor recorded: `nohup` leaves SIGHUP ignored, the applier evidence-root
  regression (fixed by #98) and the `run_all.sh` budget (addressed by #99 as COVERED-BY-MEMBERS). The three causes are **relayed** (not re-read); only the digest result of `release_freeze/report.md` (step 3 below) was read.
- Run at `2c9c09f5` (result known, `recent_work3.log` and its artefact): verdict **FAIL**, rc 1; items=57 tests_run=38 pass=18 fail=1 skip=0
  covered=2 blind=0 unmapped=49 red_missing=31. The only failure is `created_at_r2_mutation_runner.py`, a runner TIMEOUT at 3600 s;
  PR #102 has since split that runner into four shard rows. `release_freeze/report3.md` never existed; this entry cites the log and artefact instead.
- Run at `9cd9dc10` (clone `const-9cd9dc10`, started 17:48 CET): **ended FAIL (see revision 26); the "pending" wording is history**; log `recent_work4.log`; the process id is known only
  to the operator. No result may be claimed from it. PLACEHOLDER: `RECENT-WORK-RERUN-9cd9dc10: pending`.
- Retest risks found by a read-only probe at `9cd9dc10` (`/mnt/DATA7TB/claude-tmp/reviews/risk_probe/report.md`, not applied to this repository): three fastcycle
  tests FAIL on `main` for stale anchors: `test_custody_sweep_r9_regression.sh` (R9-I1/R9-M2 anchor of `fc_entry.py` `diag()` after the ruff `noqa` change),
  `test_fc_entry_r10_regression.sh` (M1 and M2 anchors, f-string rewrites) and `test_canon_root_rename_con097_red.sh` (census: `test_gate_token_boundary.sh:121` fixture text has no ALLOW row);
  `test_canon_root_rename_con097_mutations.sh` fails because its RED test is the previous one. R9-M2 also needs a strict-stdout UTF-8 locale (under bare `env -i` python's stdout is surrogateescape, so the mutant is BLIND; the probe passed with `LANG=en_US.UTF-8`). A 51-line test-only fix exists in the probe's `test_only_fix.diff`; PR #103 is expected to carry such anchors and may land later, **UNCONFIRMED**. Placeholders: `CON-PENDING-R9R10-STALE-ANCHORS` (see the register).
  Separately, 17 items show `all-mapped-tests-refused` because `recent_work_validate.py` REFUSES declared commands with `<placeholder>` arguments (REFUSED is neutral in `overall_verdict`, so these cannot fail the verdict; they only inflate tests_run). The literal count "19" is UNCONFIRMED.

### Rules for the next runs (carry these)

- **Same HOME:** the recent-work artefact and the retest must run under the same HOME, because the artefact lives under
  `$HOME/.cache/helix/recent_work/` and `--preflight` reads it from there; a different HOME reads "MISSING".
- **TMPDIR:** the runbook launches the full suite with `TMPDIR=/tmp`; do not inherit another TMPDIR.
- **Launch rule:** never `nohup` (it leaves SIGHUP ignored, which the validator's children inherit). Use `setsid` with
  `trap - HUP` in the wrapper so SIGHUP is default again.
- **Retest estimate:** about 861 entry units (1620 manifest rows) was measured before #102; the manifest census is now 1626 rows (one 3600 s row became four shards), so the 861-unit figure is **pre-#102** and not recomputed here. 32 to 42 s per unit observed, so roughly 8 to 10 hours. **UNCONFIRMED.** Entry point: `scripts/full_suite/run_full_suite_guarded.sh --include-heavy`.

### Serial tail (A = agent can do it, O = operator only)

The rehearsal report lists five measured steps (rows 6 to 10 below are implied by it and are not marked per row), not eleven; the eleven-step checklist the conductor holds is **not in the
repository** and is not reproduced here. What the rehearsal measured, in order, with who acts:

| # | Step | Who | State at the rehearsal (`f593d307`) |
| --- | --- | --- | --- |
| 1 | `recent_work_validate.sh --write` must reach PASS or PARTIAL-* (not FAIL) | A | FAIL at `f593d307` and at `2c9c09f5`; the run at `9cd9dc10` ended FAIL, the one at `2fca6975` PARTIAL-COVERED; the retest commit is whichever commit this validation passes on |
| 2 | `run_full_suite.sh --preflight` accepts the artefact | A | rc=12 (artefact missing, then FAIL recorded) |
| 3 | `require_independent_digests.sh` | A | rc=1 on section 11.4.305 only at `f593d307`; #97 landed the in-repo digests and `release_freeze/report.md` records rc=0 at `6f0bf4bd`; a re-run at `9cd9dc10` is still owed |
| 4 | `release_all.sh --dry-run --production --qa-after-tag` | A | rc=0 plan only; tag `helixconstitution-v74`, 7 targets, no Codeberg |
| 5 | Full retest (`--include-heavy`) writes `retest-latest.json` | A, long | absent; about 8 to 10 h, unconfirmed |
| 6 | `huge_blockers.tsv` | A | on `main` since #116 (header only; operator: no huge blocker open) |
| 7 | QA approval file `engine-written-qa-approval.txt` | **O** | not written; with `--qa-after-tag` (D4) the §11.4.185 record is deferred until after the tag (the rehearsal report says so), so this file is needed before the tag only for an engine-written record, not for the flagged cut |
| 8 | Upstream parity read-back (network) | A | not run |
| 9 | Release tokens present in the real HOME | **O** | absent under `env -i` in the rehearsal |
| 10 | Tag and publish (`release_all.sh --production --qa-after-tag`) | A, after steps 1 to 9 | not run, and blocked until the CON-668 decision above is made; the tag named by the dry run is `helixconstitution-v74`; the latest v74 tag on GitHub is `helixconstitution-v74-pre-2` (read 2026-12-22) |

### Operator-only items still open

Source: [`docs/mission/v74/OPERATOR_ACTIONS.md`](mission/v74/OPERATOR_ACTIONS.md) and the tracker (read in this tree). The three operator acts are
different things and are not all "credential rotations":

- `CON-498` (section 1 there): **confirm or change the recorded author-only reviewer answer** (one line).
- `CON-574` (section 2): **rotate the reported credentials** in 27 own-org repositories (the only rotation; independent of the tag).
- `CON-645` (section 4): **consent to arm the §11.4.210 operator-request capture ledger** (the capture hook).

Also open: the QA approval file `engine-written-qa-approval.txt` (see step 7 above); confirmation that the id
allocator stays out of v74 (relayed). `CON-668`: tracker status **Queued** (two of the 15 test types stay PARTIAL), **inside the 98-item bar, class PROVISIONAL** (`BAR_RECONCILE_PROPOSAL.md` section 5.5, `bar_reconcile_proposal.tsv:97`, `v74_scope.tsv:532`). **DECIDED 2026-12-23 (superseded text): not an L7 invariant.** The question was: is it an unmet §11.4.260 invariant (L7)? If yes, an open (L7) entry blocks every release class, including the tag (section 4 of that proposal, the §11.4.230(F.3)(2) row). Only CON-459 is outside the bar. This no longer blocks the tag step (serial tail row 10).

Decisions, text in [`docs/mission/v74/BAR_RECONCILE_PROPOSAL.md`](mission/v74/BAR_RECONCILE_PROPOSAL.md) section 6 (lines 174-176; that file says D5, D6 and D7 are open;
whether any was decided later is UNCONFIRMED):

- **D5:** GitVerse release leg is SKIP-with-reason at the cut (tag still pushed to the GitVerse git remote and parity-read-back); proposed: approve.
- **D6:** the operator acts above (confirm CON-498, rotate CON-574, arm the capture hook CON-645).
- **D7:** the §11.4.298 state for this repository (no flashed hardware): N/A by recorded decision, or a named state.

### This PR

HELD until after the retest evidence is recorded. Only changes matching the release engine's generated-path rule may follow the retest commit (`release_all.sh` `GENERATED_PATH_RE`: `docs/`, `CHANGELOG.md`, `README.md/.html/.pdf`, `VERSION`, `Stats.*`, `LICENSE`); this PR's hand-written docs fit it. The `.html` /
`.pdf` twins of this file were not regenerated (exports are off unless `DOCS_EXPORT=1`); they lag this revision. The same lag applies to `README.html` / `README.pdf` (they still show the CONTINUATION row at revision 22, 2026-12-09). `scripts/testing/sync_readme_export.sh` with `DOCS_EXPORT=1` (it calls `export_docs_formats.sh`) regenerates them; it was **not run** here (not run outside a throwaway clone); the lag is stated, not hidden; `CM-README-EXPORT-SYNC` may FAIL until the twins are regenerated (UNCONFIRMED, not run).

## REV 22 — 2026-12-09 night wrap-up (superseded by REV 23; kept as history)

Written 2026-12-09T20:50Z (21:50 CET) on the vehicle `task/v74-wrapup-state`, cut from `github/main` =
`5cb2370a`. Every commit hash, branch and count below was measured with `git` at that time (commands in
the last subsection); a review verdict that git cannot show is marked **relayed** (stated by the
conductor at 21:37 CET, not re-verified). Where this section and older text below disagree, this
section wins until it is itself superseded; where this section and `git` disagree, `git` wins (§11.4.6).

### What happened

- The weekly limit on alias `claude3` killed about 20 background agents (fixers and reviewers) in the
  evening of 2026-12-09 (count **relayed**). The operator's 21:37 CET order: wrap up so a fresh session
  resumes with just `continue`, with docs, items, this file, memory, `.remember` and the request ledger
  current (ledger row `R-2026-12-09T20-37-00Z` in `docs/requests/history.md`).
- Every killed agent's dirty worktree was committed as a `wip(recovery): preserve in-flight work lost to
  weekly-limit kill (not reviewed)` commit on its own vehicle branch (timestamp 21:44 CET). These commits
  are **local only, not reviewed, not pushed**. Measured: 13 worktrees carry exactly one such commit (12 on branches, 1 detached)
  (table below); every `wt-*` worktree had 0 uncommitted paths at 20:47Z.
- Local tag `recovery/autocommit-a927038f` (commit `a927038f`, an `Auto-commit 1796848334158` of
  21:32 CET) preserves an older local copy of `scripts/testing/live_model_matrix.py` (152 changed lines vs its
  parent) and a `docs/codegraph/Status.md` hunk. The upstream reviewed version (last changed on `main` by
  `8f533277`, live-harness round 4) is what `main` keeps; the tag differs from `github/main` in that file
  by 306 insertions / 189 deletions. Do not land the tag's copy without a review.
- Local `main` in the primary checkout is 1 commit ahead of `github/main`: `8605976d Auto-commit
  1796848334158` (+9 lines in `docs/codegraph/Status.md` only). Not pushed; it is an auto-commit, not a
  reviewed change — leave it for the next landing to decide (merge or drop through a PR, never force).
- A parallel agent was cutting pre-release `helixconstitution-v74-pre-2` while this was written; this
  vehicle touched no release file or tag. At 20:47Z only `helixconstitution-v74-pre-1` existed locally.

### No item of this batch holds a review GO

Nothing below may be landed as if reviewed. Review states are **relayed**; tips and counts are measured.
"uniq" = commits on the branch not on `github/main` (`git rev-list --count github/main..HEAD`).

| Worktree (`/mnt/DATA7TB/claude-tmp/…`) | Branch | Tip | uniq | wip(recovery) | Review state (relayed) / next step |
| --- | --- | --- | --- | --- | --- |
| `wt-pre-grammar` | `task/release-accept-pre-n` | `54def823` | 5 | yes | r3 structural owed. **BLOCKS the production tag** (`-pre-N` grammar). Do this first. |
| `wt-retest-head` | `task/retest-evidence-head-length` | `a294d950` | 2 | yes | S1: `release_all.sh --record-retest-evidence` compares a 12-char head with a 40-char one and refuses the real log; RED committed `c6761965` (CON-2022). Blocks the §11.4.40 retest record. |
| `wt-dynamic-limits` | `vehicle/dynamic-limits` | `0260ec8f` | 3 | no | r1 F1–F16 answered at `0260ec8f`; its review was killed. Re-review owed. |
| `wt-cg-limits` | `vehicle/cg-writer-limits` | `85207539` | 4 | no | **Correction to the relayed fact:** `e8c9e87b` added `config/index/writer_limits.yaml` with `min_mem_avail_gib: 20`, but the tip `85207539` deletes that file and computes the limits (PSI gate). The remaining conflict is that it merged an OLD dynamic-limits (`485e7af2`), not `0260ec8f`: re-merge, then review. Roadmap-Item UNFILED. |
| `wt-id-allocator2` | `vehicle/id-allocator-structural` | `f188517d` | 9 | no | revision 6 (structural), review owed. Lands before any new item is filed. (`wt-id-allocator` `25a3ad53` is its ancestor.) |
| `wt-jev-calib` | `vehicle/jev-calib-adaptive` | `4a158d78` | 3 | yes | r1 NO-GO; r2 fixer killed. |
| `wt-nocb-followup` | `task/nocodeberg-followups` | `073bb94a` | 3 | no | r3 NO-GO; structural r4 owed (its fixer hit the limit). |
| `wt-mask-paths` | `vehicle/mask-local-paths` | `d750c836` | 5 | yes | r4 NO-GO; r5 owed (CON-584). |
| `wt-qa-catalogue` | `task/v74-manual-qa-catalogue` | `8eef5f04` | 3 | no | r2 committed; review owed. `docs/qa/v74_manual_qa_catalogue.md` exists ONLY on this branch, not on `main`. |
| `wt-doc-links` | `doc-links` | `09443f07` | 4 | no | r4 committed; review owed (§11.4.212). |
| `wt-walkup3` | `vehicle/pi-walkup-structural-v3` | `40e3262a` | 3 | no | Pi walk-up; r2 review owed. (`wt-walkup2` `318ee99a` is its ancestor.) |
| `wt-pi-matrix3` | `vehicle/pi-live-matrix3` | `e6bb53ce` | 5 | no | Pi matrix r4 WIP: mutation driver never run; sandbox cases blocked by a foreign `fuse.portal` mount under `/run/user/<uid>/doc` (relayed). |
| `wt-gitenv` | `task/con653-git-env-scrub` | `2d691b82` | 4 | no | CON-653 r3 committed; review owed. |
| `wt-skillfm2` | `vehicle/skill-frontmatter-v3` | `a8f41f0b` | 3 | yes | SKILL frontmatter v3 (structural); review owed. |
| `wt-tp-register3` | `vehicle/third-party-register-structural2` | `812c0d11` | 3 | yes | round 7 structural; review owed. |
| `wt-anchor3` | `vehicle/anchor-structural-v2` | `3befd06d` | 6 | yes | §11.4.305 structural round 1 + wip; review owed. (`wt-anchor2` `7714275e` is an ancestor.) |
| `wt-claude-matrix3` | `vehicle/claude-live-matrix-structural` | `0de73682` | 5 | yes | D20 structural round 2 + wip; review owed. |
| `wt-live-harness2` | `vehicle/live-harness-structural` | `6d874eff` | 2 | yes | structural; review owed. |
| `wt-lumen3` | `vehicle/lumen-mcp-writer-wait-structural` | `b5ace869` | 2 | yes | structural; review owed. |
| `wt-gates-main` | `vehicle/gates-main` | `17e15407` | 2 | yes | 8 gates on main root-caused (`a2dcc7f5`); review owed. |
| `wt-gates-base` | detached HEAD | `11034c69` | 1 | yes | only a wip commit on a detached HEAD — give it a branch before anything prunes it. |
| `wt-opencode-matrix2` | `vehicle/opencode-live-matrix2` | `3a8c6861` | 3 | yes | round 4 structural + wip; review owed. |
| `wt-kimi-matrix2` | `vehicle/kimi-live-matrix2` | `67f1e934` | 1 | no | r5 GO-with-follow-ups (09:42 CET, `.remember`); survivors to adopt after the id allocator. Not landed. |

Other worktrees, for completeness: `wt-anchor2` `7714275e` (4), `wt-claude-matrix2` `85124b1b` (1),
`wt-id-allocator` `25a3ad53` (5), `wt-live-harness` `f22ce7d3` (1), `wt-lumen2` `f580cd97` (1) and
`wt-walkup2` `318ee99a` (1) are ANCESTORS of the rows above (measured with `git merge-base
--is-ancestor`). `wt-pi-matrix` `78c15b1f` (5), `wt-pi-matrix2` `f18c15fe` (7) and `wt-lumen` `ac25d38d`
(4) are NOT ancestors of `wt-pi-matrix3` / `wt-lumen3`: they hold commits nothing else holds, so never
retire them before their content is landed or explicitly superseded (§9.2); `wt-anchor`, `wt-claude-matrix`,
`wt-detect`, `wt-kimi-matrix`, `wt-no-codeberg`, `wt-opencode-matrix`, `wt-release-v74`, `wt-skillfm`,
`wt-tp-register`, `wt-tp-register2` have 0 unique commits (landed or empty) and may be retired after a
check. `wt-green.txt` / `wt-red.txt` are plain files (2026-12-07), not worktrees. None of these branches
exists on `github` except `task/remove-codeberg-mirror` and `task/v74-pre-1-release-notes` (both 0 uniq).
`wt-wrapup` is this vehicle.

### Resume plan (in this order; then STOP)

1. Land reviewed items only, each through its own PR with a merge commit (never squash/rebase,
   §11.4.297). Every item needs a fresh §11.4.209 review to GO first; budget per §11.4.276 with the
   automatic structural replacement at round 5 (operator decision 2026-12-09).
2. The `-pre-N` grammar (`task/release-accept-pre-n`) first — it blocks the production tag.
3. Then S1 (`task/retest-evidence-head-length`, CON-2022) — it blocks the §11.4.40 retest record.
4. CodeGraph full rebuild only through `codegraph_safe.sh`, only after dynamic-limits has landed, with a
   fresh §9.2 backup, at low host load; then ask the operator to `/mcp` reconnect.
5. The operator runs §11.4.185 manual QA with `docs/qa/v74_manual_qa_catalogue.md` (after the QA
   catalogue PR lands).
6. Tag `helixconstitution-v74` (production class; next cycle v75).
7. Phase 7: the LLM Catalog loop (update.sh from the released v74, live rounds until no issue, both
   repositories via PRs).
8. STOP.

The weekly limit resets 2026-12-14/15 (relayed from `.remember`); until then dispatch on aliases that
are operational (§11.4.196). The owed-but-unfiled items are listed in
`docs/findings/v74_wrapup_unfiled_items_2026-12-09.md` — file them through the id allocator once it lands.

### Commands that produced the measurements

```bash
git fetch github && git rev-parse --short github/main             # 5cb2370a
for wt in /mnt/DATA7TB/claude-tmp/wt-*; do
  git -C "$wt" rev-parse --abbrev-ref HEAD; git -C "$wt" rev-parse --short HEAD
  git -C "$wt" rev-list --count github/main..HEAD
  git -C "$wt" log --oneline github/main..HEAD | grep -c 'wip(recovery)'
  git -C "$wt" status --porcelain | wc -l
done
git log --oneline github/main..main                                # 8605976d
git diff --stat a927038f github/main -- scripts/testing/live_model_matrix.py
git -C /mnt/DATA7TB/claude-tmp/wt-cg-limits show --stat 85207539   # writer_limits.yaml deleted
```

## CORRECTIONS — 2026-12-07 (read before trusting any older count below)

Five blockers carried in earlier revisions were **stale or self-inflicted**. Each was
re-measured; the older text is kept, but these supersede it.

### 1. "31 recent-work failures" was an artifact of a blind instrument — not the tree
The artefact carrying those FAILs had `fingerprint: {"head": "nogit"}` and a `root` that
was a temp snapshot **already deleted**. Every artefact with a real 40-char SHA is
`verdict=PASS`. The validator had run against a root that is not a git work tree, where
dozens of ENOENTs belong to no tree — and published them as tree failures.
**Fixed at root**: `do_write()` now refuses with `RECENT-WORK: BLIND`, exit 2, *before*
running tests. A validator that cannot establish WHICH TREE it measured has produced no
measurement; reporting its noise as failures is the inverse of §11.4.201(4).

### 2. GitVerse 415 was fixed long before this session
`Accept: application/vnd.gitverse.object+json;version=1`, a python `json.dumps` payload
(no trailing newline) and a duplicate-tag probe are all in `release_all.sh` since
`71b7c185`. This was carried as an open blocker for several revisions after it closed.

### 3. The GitHub release is UNBLOCKED
The recorded unblock condition — `gh repo view HelixDevelopment/constitution` exits 0 —
is met: `env -u GITHUB_TOKEN -u GITHUB_TOKEN_PR_WRITE gh api /user` → `milos85vasic`,
exit 0. **7 of 10 provider tokens are SET** (Gitea, Bitbucket absent → honest SKIP).
The fine-grained-PAT requirement was scoped to *creating* a fine-grained PAT; the host's
classic PATs satisfy the same release call.

### 4. `artefact=0` was never measured — it is now 2, honestly
The mutation ratchet read `artefact=0` while **94 of 347 gates were `unknown`**. "No gate
is artefact-class" was a consequence of not looking. Reading 30 real mutation-test bodies
surfaced 2 GENUINE artefact-class pairs, verified by hand:
  - `cm_unchallenged_capability_blocks_release` — fixture does only `mkdir -p "$D/docs"`,
    ZERO constructs create `tests/` or any runnable challenge, yet T1 PASSES. The gate
    resolves a VERDICT ROW, never a challenge.
  - `cm_bridge_layer_presence` — mutates a JSON declaration; never touches a Bridge layer.
Ceiling corrected 0→2 with evidence (one-time); `unknown` **234→64** and locked, because a
ceiling above the measured value lets the count grow straight back.

### 5. Pi TUI is not an animation problem
Pi ships **no** `setInterval` or render loop. The cost is repainting a **40.5 MB /
10,013-line transcript** on every streamed chunk, because `compaction.enabled` and
`hideThinkingBlock` were both false. `hideThinkingBlock: true` measured **95% → 38% CPU**.
Durable via `scripts/agent_extensions/tune_pi_render_budget.sh`. **A fresh session or
`/compact` is required** — compaction cannot shrink an existing transcript.
Five hypotheses died first: no-spinner (already installed), pi-static-working-indicator
(50→48%), pi-lens (needs restart), pi-subagents 50 ms interval (= `#replyTimer`), and
"Pi has a render timer" (no such code).
**Instrument lesson**: `ps -eo pcpu` is a LIFETIME AVERAGE; current CPU must be sampled
from `/proc/<pid>/stat` fields 14+15 over a window.

### 6. Removed a 0-byte tracked DB that shadowed the real one
`docs/workable-items.db` (0 bytes, 0 tables) sat beside `docs/workable_items.db`
(3 MB, 637 items, 400 references) — one character apart. Nothing live opened it, which is
exactly why it survived; the day something did, it would have reported an empty tracker.

### 7. Docs index had no generator
`docs/scripts/README.md` was hand-maintained with **no generator anywhere**, so every
generated guide got a file and no index row. Generator written test-first
(`scripts/testing/gen_scripts_docs_index.py`); orphans under `docs/scripts/` **197 → 0**,
repo-wide **210 → 18**.

**The pattern across all seven**: the instrument's *aim*, not its soundness, kept failing.
Every correction came from running the command and reading its actual output — never from
re-examining reasoning.


## READ THIS FIRST

**Every fact in CURRENT STATE was measured with the command printed beside it, at
2026-12-04T14:02:38Z.** Everything under HISTORY is a dated record kept for the decision trail; a commit
hash quoted there is that cycle's hash and **must not** be treated as the current tree. If this file and
`git rev-parse HEAD` disagree, the command wins (§11.4.6) — and this file is then stale and must be
regenerated, not trusted.

The five sections added at Revision 19 carry their own measurement timestamps (2026-12-07T18:2x-18:32Z,
HEAD `59dff9c5` when
written); the 2026-12-04 stamp above applies to the REV 13/14 metric rows below them.

This header was written by hand during a full rewrite of this document. `scripts/doc_revision_bump.sh`
exists (a §11.4.44 forwarder to `scripts/testing/doc_revision_bump.sh`) and recognises this table form; it
was deliberately **not** run afterwards, because it would fight the timestamp written above.

## CURRENT STATE

### Read these five sections first

> **Added 2026-12-07T18:32Z — read the five sections below before anything else.** They record the two
> biggest things built in the 2026-12-07 session — the durable wave **QUEUE** and the multi-subscription
> **WORKSTREAM**, neither of which appeared anywhere in REV 17 — plus the v74 tag bar, the SpecKit feature,
> and the corrections a successor cannot afford to re-learn. Where these and the REV 13/14 rows further
> down disagree, **these win**; the REV 13/14 rows stay as the measured baseline for the metrics they name.

### The wave queue owns the loop — `wave_supervisor.py`

**Why it exists.** A stability census over **296 subagent runs** found **77 TIMEOUTs**, and the shape
mattered more than the count: a hand-written wave launches, some agents die at the 1800 s wall, **nothing
re-launches them**, the conductor notices later, the operator prods, and a new wave then re-derives its task
list from scratch so two waves drift. The queue removes the conductor's attention from the critical path:
*a timeout is an ATTEMPT, not a loss; a finished wave is a QUEUE POSITION, not a stop* (§11.4.232 long-op
delayed-state, §11.4.233 control plane). The narrative and the census are in the module docstring.

| Fact | Value | Command |
| --- | --- | --- |
| Module | `scripts/agent_extensions/wave_supervisor.py` | — |
| State file | `docs/mission/v77/wave_queue.tsv` — durable, **tracked** (§11.4.95 authoritative source). Columns: `id phase brief state attempts max_attempts started_at note` | `head -1 docs/mission/v77/wave_queue.tsv` |
| **`state` is field 4** | `$3` is the **brief**; a census that reads `$3` prints task titles and calls them states (measured — see [Session corrections](#session-corrections-a-successor-must-carry)) | `awk -F'\t' 'NR>1{print $4}' docs/mission/v77/wave_queue.tsv \| sort \| uniq -c` |
| Commands | `seed` · `next -n N` · `start ID` · `done ID` · `fail ID` · `status` · `reap --stale-min N` | `python3 scripts/agent_extensions/wave_supervisor.py --help` |
| Exit codes | `0` ok · `1` queue drained **or a refused start** · `2` BLIND (queue unreadable/absent, §11.4.201(4)) | — |
| **Measured census** | **15 done · 2 running · 13 pending · 0 failed, of 30** | `python3 scripts/agent_extensions/wave_supervisor.py status` |
| Running rows | `T036` (HelixQA bank run) and `T047` (§11.4.60 eight-class export sync, note `wave-6`); `T036`'s note is empty — **read the `note`, it is not always there** | queue `note` column |

**It enforces single-owner (§11.4.232(B)) and refuses to double-run.** Measured by probe, not read from
the source — and with a control, because a refusal that also mutated state would be a second defect:

```bash
B=$(sha256sum docs/mission/v77/wave_queue.tsv | cut -c1-16)
python3 scripts/agent_extensions/wave_supervisor.py start T001   # done    -> "already DONE — refusing to re-run", rc=1
python3 scripts/agent_extensions/wave_supervisor.py start T036   # running -> "ALREADY running (attempts 1/3) — refusing to start a second owner", rc=1
A=$(sha256sum docs/mission/v77/wave_queue.tsv | cut -c1-16); echo "before=$B after=$A"   # identical: a refusal changes nothing
```

**Two ways to destroy the queue, both one command away — do not run `seed` on a live queue.**
`seed()` re-derives the whole queue from `specs/002-*/tasks.md` and writes **every** row back as
`state=pending`, `attempts=0`, `note=""`. Because `tasks.md` carries **33 task lines and 0 `- [x]` lines**, a
re-seed would reset 15 done + 2 running rows and **wipe the `note` column, which is the only place a
task's real outcome is recorded**. The consequences are measured, not argued:

| Defect | Measured | Consequence of a re-seed |
| --- | --- | --- |
| `seed` only reads `- [ ]` lines | `grep -c '\- \[x\]' specs/002-v77-efficiency-closure/tasks.md` → **0** | finished work is indistinguishable from unstarted work |
| `seed` keys on a single `T<digits>` token | of the 33 task lines only **29** are single ids; the other **4 are ID-RANGE rows** — `T011–T019`, `T020–T034`, `T039–T043`, `T044–T046`, covering **32 task slots** — which `seed`'s `p[1:].isdigit()` filter rejects | a re-seed writes **29** rows and **silently drops 32 task slots** |
| `T003b` is queued but absent from `tasks.md` | `grep -c T003b …/tasks.md` → **0**; queue row exists and is `done` | the destructive-guard verification result is **deleted** |
| The arithmetic confirms both | queue rows = **29** (from `tasks.md`) + **1** (`T003b`) = **30** | — |

Write state only through `start` / `done` / `fail` with `--note "<the measured outcome>"`; `reap` returns
`running` rows older than `--stale-min` (default 35) to `pending` and **preserves the attempt**, which is
the §11.4.147 crash-respawn path rather than a hand-written retry.

### The multi-subscription workstream and its blocker (corrected)

**Two components, one workstream.** `pi-multi-account` **^1.29.0** (declared in `~/.pi/agent/npm/package.json`,
live on this host) exposes numbered account slots through Pi's interactive `/login` picker. On Pi **1.8.0**
that picker never rendered a numbered slot across three attempts, so every `/login` **overwrote** the single
`anthropic` entry instead of creating `anthropic-account-2…5` — proven by the identity hash moving
(`68ae111d` → `8ac648ff`) while the slot count stayed at 1. The custom extension
**`scripts/agent_extensions/pi-msub/`** (`index.ts` 46 K, `cli.ts`, `msub_mutation_test.sh` 35 K,
`MSUB_VERSION 0.2.0`, `SLOT_SCHEMA pi-msub/slot/2`) removes the picker from the decision path: it **captures
the credential that is already live into a named slot file, AFTER the fact** — *capture-after cannot
overwrite a subscription; select-before can.* `/msub verify` is the gate that makes pool integrity a machine
verdict (N slots, N **distinct** identities, every slot `oauth`; exits `0` PASS / `1` FAIL / `2` BLIND /
`3` SKIP / `64` usage). Guides: `docs/scripts/msub.md`, ownership `docs/multi_subscription/EXTENSION_OWNERSHIP.md`.

**CLAUDE WORKS — the earlier "zero slots published" diagnosis is WITHDRAWN. Kimi is AUTHENTICATED but
UNPROVISIONED.** Both halves re-measured first-hand at 2026-12-07T18:32Z, not copied from a commit message.

*The corrected chain, and why the first reading was wrong.* `docs/findings/claude-api-failure-root-cause.md`
(commit `e61cf1d9`) concluded that **zero slots were published** and the proxy had nothing to serve. **That
conclusion was wrong**: the probe sent **no auth header at all**, so the proxy's `presentedCredential()`
returned `undefined` and admission correctly refused with **401**. The 401 was a refusal of *the probe*, not
evidence of an empty pool. Corrected by `docs/findings/live-model-verification.md` (commit `f2255467`) and
re-verified independently here — the same error, twice, in one session, is the reason this section states
the **discriminating test** instead of a conclusion:

```bash
# The proxy accepts three fixed PUBLISHED placeholder constants (slot-proxy.ts:72-75).
# ~/.pi/agent/models.json already holds ANTHROPIC_PROXY_PLACEHOLDER_KEY EXACTLY (len 35,
# string-equal) -- it is a published placeholder, NOT a leaked token.
K=$(python3 -c 'import json,os;print(json.load(open(os.path.expanduser("~/.pi/agent/models.json")))["providers"]["anthropic"]["apiKey"])')
# control: assert the value IS the published placeholder before sending it (§11.4.273)
[ "$K" = "sk-ant-oat01-pi-multi-account-proxy" ] && [ ${#K} -eq 35 ] || { echo 'NOT the placeholder — stop'; }
curl -s -o /dev/null -w '%{http_code}\n' --max-time 40 -X POST http://127.0.0.1:41977/anthropic/v1/messages \
  -H "x-api-key: $K" -H 'anthropic-version: 2023-06-01' -H 'content-type: application/json' -d '{}'
#   -> 400 {"error":{"message":"model: Field required"},"request_id":"req_011…"}  = the request REACHED Anthropic
```

| Probe (2026-12-07T18:32Z) | Result | Reading |
| --- | --- | --- |
| no auth header, `POST /anthropic/v1/messages` | **401** `this route serves published slots only` | the probe was unauthorised — **NOT** an empty pool |
| `GET /` on the same listener | **404** `not a slot route` | control: the route set is live and answers by name |
| `GET /health` | **404** `unknown slot` | control: a *missing slot* is 404, a refusal is 401 — **different code, different cause** |
| placeholder key + `{}` body | **400** `model: Field required` + real `request_id` | the proxy forwards to Anthropic |
| placeholder key + `claude-haiku-4-5` | **200**, `"model":"claude-haiku-4-5-20251001"`, content `"OK"` | **CLAUDE IS USABLE NOW** (the finding's own run was 3/3 identical, §11.4.50) |

**What to select, and what it costs.** `models.json` `providers.anthropic` exposes **6** models:
`claude-opus-5`, `claude-opus-4-8`, `claude-opus-4-5`, `claude-sonnet-4-6`, `claude-sonnet-4-5`,
`claude-haiku-4-5`. `claude-sonnet-4-6` answered **429 `rate_limit_error`** (a real limit, not
misconfiguration) in the finding's run. The verified-green, cheap-tier choice is **`claude-haiku-4-5`**
(§11.4.301 default-deny: the cheap tier is the default and an expensive tier needs `HELIX_ALLOW_EXPENSIVE_MODELS=1`).

**Kimi is a DIFFERENT defect — provisioning, not a login.** Measured: the credential is present and `oauth`,
but **`models.json` declares no `kimi` provider at all** (12 providers, none matching `kimi`), and the kimi
routes answer **404 on both** loopback proxies — `:41977` (the `pi` slot proxy, pid 2070867) and `:38917`
(the cursor proxy, which answers `/v1/models` **200**, so the 404 is about the kimi path, not a dead listener).
A credential with no provider entry and no route is **unprovisioned**; re-logging in would not change it.

| Pool fact | Measured 2026-12-07T18:25Z | Command |
| --- | --- | --- |
| Target pool | **5 distinct Claude + 2 distinct Kimi**, all `oauth` | `docs/multi_subscription/POOL_READINESS.md` |
| Live **Claude** | **1 of 5** — `anthropic`, oauth, expires `2026-12-07T22:41:54Z` (**+4.3 h** at measurement) | epoch-ms `expires` in `~/.pi/agent/auth.json` |
| Live **Kimi** | **1 slot name, 0 usable of 2** — `kimi-coding` access expired `2026-10-18T17:56:51Z` (**−1200 h ≈ 50 d**); refresh also dead, so it needs a re-login, not a refresh | same |
| `~/.pi/agent/auth.json` | 8 entries: 2 `oauth` above + `deepseek` and 5 `fcm-*` `api_key` | same |
| `/msub` slot store | `~/.pi/agent/msub-slots/` holds `anthropic.json` + `kimi-coding.json` whose key sets are exactly `{type, access, refresh, expires}` — a verbatim copy of the `auth.json` entries, **missing 8 of the 10 fields** a `pi-msub/slot/2` record needs. Directory mode `0775`, not the `0700` `capture` enforces → **`capture` never ran; these look like slots and certify nothing** | keys printed, never values (§11.4.10) |
| `msub` sees them | `BLIND unreadable slot anthropic.json: it carries no access/key, so its identity cannot be computed`, **rc=2** | `out=$(node scripts/agent_extensions/pi-msub/cli.ts slots 2>&1); rc=$?` |

**What actually unblocks the POOL (as distinct from Claude being usable).** The blocker that remains is
**breadth**, not reachability: 5 Claude + 2 Kimi distinct identities. (1) Logins that actually *create* slots
— **publication is the login's job**; `/msub capture` preserves a credential and **does not publish it**.
(2) Confirm publication, not credential presence, with the keyed probe above. (3) Kimi needs a **provider
entry + a route** (provisioning), after a re-login of the dead credential. Queue rows: `T049` (Claude logins
2–5) and `T050` (Kimi login 2) are **operator-only**; `T051` verifies the pool; `T052` proves failover under a
real limit, which cannot be claimed without a real limit hit.

**Do not chase the 401.** A successor who reads the withdrawn diagnosis will spend a session trying to
"publish slots" for a pool that already serves requests. The state to start from is: **Claude usable on
`claude-haiku-4-5`; Kimi unprovisioned; the pool gate still `BLIND` because no valid slot has been
captured.**

### The v74 tag bar: 34 items in, 502 deferred by class

`docs/mission/v74/SCOPE_DECISION.md` replaces a 536-item release gate with a bar: **34 tag-falsifying items
in, 502 deferred**, and every deferred row carries a recorded class and reason rather than an omission. The
classification is machine-readable and re-derivable:

```bash
echo "total: $(( $(wc -l < docs/mission/v74/v74_scope.tsv) - 1 ))"                       # 536
awk -F'\t' 'NR>1 && $9==1' docs/mission/v74/v74_scope.tsv | wc -l                        # 34  (bar/tag_bar)
awk -F'\t' 'NR>1 && $9==0{print $10}' docs/mission/v74/v74_scope.tsv | sort | uniq -c | sort -rn
```

| Defer class (field 10) | Rows |
| --- | --- |
| `DEFER-V75-TASK` | 198 |
| `DEFER-V75-INSTRUMENTATION` | 114 |
| `DEFER-V75-BACKLOG` | 63 |
| `DEFER-V75-SURFACE-NIT` | 60 |
| `DEFER-V75-LOW-DEFECT` | 47 |
| `DEFER-V75-NEW-CAPABILITY` | 19 |
| `DEFER-RECORDED-RESCOPE` | 1 |
| **total deferred** | **502** |

**Approval state — stated as measured, because the tree and the session disagree.** The document's own
recorded status at HEAD is `Status | PROPOSED — awaiting operator approval` (Revision 2,
`Last modified 2026-12-07T15:06:10Z`), and its §9 says in as many words *"This decision closes nothing and is
not the approval."* The operator **did** approve the 34-item bar during the 2026-12-07 session, but **that
approval was not written back into the Status line**, so a successor cannot read it out of the tree:
`UNCONFIRMED:` from the repository until §8 of that file is updated. Treat the 34-item bar as the approved
direction and **update the Status line with the decision record in the same change** that first relies on it.

**Four of the 34 were recorded as needing an operator act** (`docs/mission/v74/OPERATOR_ACTIONS.md`:
`CON-498`, `CON-574`, `CON-624`, `CON-645`). That count has since **moved down twice, both by measurement**:
`CON-624`'s "operator act" was **provably FALSE** — the token is the author of both PRs and §11.4.297 gates
*merging*, not *closing* — so §11.4.21(a) had never been exhausted; it was fixed and closed (`07f9d9f7`).
`CON-645`'s framing is likewise refined: the hook **exists** and `CM-REQUEST-CAPTURE-HOOK-WIRED` PASSes,
but `.claude/settings.json` is untracked and ignored by `.gitignore:63`, so the defect is **NOT-DELIVERED**,
not missing. **Re-derive the operator-act set; do not quote four.**

### SpecKit spec 002 (v77) — unblocked, and its task list is NOT the queue

| Fact | Value | Command |
| --- | --- | --- |
| Feature | `specs/002-v77-efficiency-closure/` — `spec.md` (294 lines, Rev 1), `plan.md` (90), `tasks.md` (82) | `wc -l specs/002-v77-efficiency-closure/*.md` |
| Pin | `.specify/feature.json` = `{"feature_directory":"specs/002-v77-efficiency-closure"}` — **tracked**, not ignored | `git ls-files .specify/feature.json`; `git check-ignore -v .specify/feature.json` → rc **1** |
| The old blocker | GAP **C1** CLOSED: `check-prerequisites.sh` hard-errored with no pointer; the fix **un-ignored** `feature.json` in `.specify/.gitignore` so it survives a fresh clone instead of recurring | `docs/mission/v77/SPEC002_READY.md` |
| Stale caveat in that doc | it says *"No `plan.md` and no `tasks.md` exist yet, deliberately"* — **both exist now** (measured above); read that sentence as history | — |
| Branch | `002-v77-efficiency-closure` is a **SpecKit label only**; no git branch was created and none will be — work lands on `main` per §11.4.288 | `spec.md` header |
| Task list state | **33 task lines, 0 checked** — 29 single ids (all queued) + 4 **id-range** rows the queue cannot represent | `grep -c '^\- \[ \] T' …/tasks.md` |

The consequence that matters: **`tasks.md` is the queue's INPUT, never its state.** `seed` copies the text
verbatim and resets state, so the checked/unchecked boxes and the queue's `note` column are two different
recordings of the same work and they have already drifted apart. Update the queue; a `tasks.md` checkbox
edit does nothing, and a re-seed **undoes** everything the queue knows.

### Session corrections a successor MUST carry

**1. Roughly two-thirds of every item premise checked was wrong — measured, and now derivable from the tree.**
`docs/mission/v77/WORK_INVENTORY.md` re-established the premise of **57** priority items (every `Type=Bug`
plus every title naming a gate/test/build/release) by running the command each item cites, reading the
artefact it names, or probing the shipped tool with a positive **and** negative control needle. The verdict
distribution is in that file's §1; the actionable reading is:

| Bucket | Verdicts | Rows |
| --- | --- | --- |
| Premise unusable as written | `CLOSEABLE-CONFIRMED` 7 · `VERIFIED-REFINED` 4 · `STALE-CONFIRMED` 3 · `DUPLICATE-CONFIRMED` 2 · `RE-ANCHOR-OWED` 2 · `PATH-DRIFT` 2 · `VERIFIED-MAGNITUDE-STALE` 1 · `NOT-REPRODUCED` 1 · `SUBJECT-ABSENT` 1 · `SYMBOL-LOCATION` 1 | **24 / 57 = 42 %** |
| Add claims that were *present* but never **executed** (a grep is not a measurement) | `VERIFIED-STRUCTURAL` 5 · `PRESENT-UNMEASURED` 4 · `VERIFIED-PRESENT` 3 · `PARTIAL` 1 · `PARTIAL-EVIDENCE` 1 · `PRESENT-PARTIAL` 1 · `UNMEASURED` 1 | **+16 → 40 / 57 = 70 % ≈ two-thirds** |
| Genuinely confirmed | `VERIFIED-LIVE` 10 · `VERIFIED-EXACT` 6 · `VERIFIED-WORSE` 1 | 17 / 57 = 30 % |

**Consequences, each measured in that file**: the backlog carries **zero** closure criteria (0 of 546 rows);
magnitudes rot fastest (`CON-654` 221 → 10, `CON-653` 171 → 321, `CON-669` 29 dirty paths → 1); line-number
citations rot into unrelated code (`CON-328`'s `jev-gate.sh:353/454/466` now hold a tokenizer and
`_build_req`), so **cite a symbol or a grep, never a bare line number**; and the prior triage was wrong in
**both** directions (`CON-644` stale, `CON-645` *understated*). **Verify the premise before you act on the
title — every time.**

**2. The queue's task TEXT ages; read the `note`, not the `brief`.** Three measured instances, all in
`docs/mission/v77/wave_queue.tsv`:

| Row | Its `brief` says | What actually happened |
| --- | --- | --- |
| `T003` | "Fix the `rb_curl` missing `-L`: a 301 read-back reports UNCONFIRMED while the run exits 0" | **already fixed before the row existed** — `release_all.sh:687-691` runs `curl -sS -L --max-redirs`, with an in-source comment recording the 2026-12-07 measurement. Its `note` records unrelated work: *"destructive-guard bypass CLOSED: bypass rc=2, control rc=2"* |
| `T007` | "CON-645 — needs operator act. Record and block." | the commit that closed it (`07f9d9f7`) records the **DDL reconciliation** — `schema.sql` seeds version **8** not 4, **does** declare `test_diary`, and is byte-identical to `schema_embed.sql` — which is `T038`'s brief. The id was repurposed; the premise was stale on all three counts |
| `T048` | "`pi-msub` identity defect — stable claim instead of secret …" | **already fixed in an earlier wave**: `attempts=0`, note *"already fixed … mutant C2b kills pre-fix 23/46, fix 69/69"* |

So an id is a **slot**, not a description. Before starting a row, read its `note` **and** `git log --grep <id> /
-S<the symbol it names>`; before reporting it done, write the measured outcome into `--note` so the next
session inherits evidence instead of a claim. The same trap applies to `T006` (`CON-624`), whose *"operator
act"* was provably false.

**3. My own measurement bugs — the count was 9, and this revision contributed the tenth.** The conductor's
session tally was **nine** ad-hoc instrument defects. Seven are named below: **#1, #2 and #7 are mine from
this session** (#7 made while writing this document, and the most instructive of the set), **#4–#6 are
precedents this document already carried**, and **#3 is recorded in the source it broke**. The honest
statement is that **the remaining three live only in the session transcript — which is precisely why the
count must not be trusted and the rules must be**:

| # | Defect | Evidence | Rule |
| --- | --- | --- | --- |
| 1 | Read column `$3` of the queue as `state`; `$3` is the **brief**, so a census printed task titles as states | reproduced 2026-12-07 in this session; correct field is `$4` | name the column, or use the tool's own `status` subcommand |
| 2 | Read `rc=$?` **after a pipe**, so `head`/`cut` reported its own status — the `msub` probe printed `rc=0` for a command that exits **2** | reproduced 2026-12-07T18:25Z: `rc=2` only after `out=$(…); rc=$?` | §11.4.273(g): capture the status before any other expansion can overwrite it |
| 3 | `seed` split the task line on whitespace and took index `[2]`, which is `']'`, so **the entire queue was keyed on one bogus id** | recorded in-source in `seed()`'s own comment (the id is at index 3) | a parser that yields one repeated key everywhere has parsed nothing |
| 4 | A validator reported **31 recent-work FAILs** from `fingerprint: {"head": "nogit"}` and a temp `root` that had already been deleted — every artefact with a real 40-char SHA was PASS | `## CORRECTIONS` §1 above; fixed at root with `RECENT-WORK: BLIND`, exit 2 | an instrument that cannot establish WHICH TREE it measured has produced no measurement |
| 5 | The mutation ratchet read `artefact=0` while **94 of 347 gates were `unknown`** — "no gate is artefact-class" was a consequence of not looking; reading 30 real bodies found **2** | `## CORRECTIONS` §4 above | `unknown`/`BLIND` is never zero |
| 6 | `ps -eo pcpu` read as current CPU, but it is a **lifetime average** | `## CORRECTIONS` §5 above | sample `/proc/<pid>/stat` fields 14+15 over a window |
| 7 | **The tenth, added by the author of this section while writing it.** Two hypotheses — *no credential* and *no published slot* — produce the **identical 401 body**. I ran a route-vs-route control (404 `not a slot route` for `/`, 401 for the messages route) and concluded "the route is registered, so it refuses on publication". That control proves **route existence**, not **which condition fired**: a request with no auth header is refused by admission **before** the slot question is asked, so the 401 body says nothing about publication. The discriminator is the **credential**, not the route — one request carrying the published placeholder key settles it in 15 ms (400 `model: Field required` + a real `request_id`) and Claude answers **200**. A control must exercise the **condition**, not a neighbouring one | this document's [blocker section](#the-multi-subscription-workstream-and-its-blocker-corrected); `docs/findings/live-model-verification.md` records the same error made twice in one session | §11.4.273: name the condition your needle proves, and do not let a passed probe certify a question it never asked |

The standing rule they produce: **a count is a lead; the lines are the finding** (§11.4.201(6), §11.4.273).
Every number in this document is unverified until you re-run the command beside it.

> **REV 13 (2026-12-06) — mission v75; live rows RE-MEASURED at REV 14.** The sections below REV 13 are
> the 2026-12-04 state and are kept for the decision trail. Read this block first: it supersedes their
> counts. The zero-findings, ratchet, test-type and custody rows were re-measured at REV 14 because the
> 2026-12-06 waves replaced the single `TOTAL` with two metrics, proved the remaining seven test types,
> and moved custody `complete` from 4 to 22 — a resuming session that read the REV 13 numbers would have
> started from four false premises.

| Fact | Value | Command |
| --- | --- | --- |
| HEAD at this revision | `5a134534` | `git rev-parse --short HEAD` |
| Mission plan | `docs/mission/v75/MISSION.md` | — |
| Phase 2 findings | `docs/mission/v75/PHASE2_FINDINGS.md` | — |
| Spec 001 Phase 1 evidence | `docs/mission/v75/spec001/` (T001–T004) | — |
| Zero-findings debt | **two metrics, no single `TOTAL`**: `CODE_TOTAL` (findings an auditor found in the tree) + `UNIMPLEMENTED_GATE_DEBT` (gate names registered as owed). Last measured 2026-12-06T19:30Z: `CODE_TOTAL` 695 / `UNIMPLEMENTED_GATE_DEBT` 569. Re-measure — the tree moves every wave | `bash scripts/audit/zero_findings_sweep.sh --summary-only` (emits per-class rows, then `CODE_TOTAL` and `UNIMPLEMENTED_GATE_DEBT`; a bare `TOTAL` is retired, and `docs/findings/zero_findings_class_kinds.tsv` decides which class is which) |
| Ratchet | live-by-DEFAULT, re-baselined per metric (`CODE_TOTAL` and `UNIMPLEMENTED_GATE_DEBT` each with its own ceiling; neither borrows the other's headroom), wired into `verify-all-constitution-rules.sh`. It is **RED at this revision**: `class='shortcoming' live=6 > ceiling=5` — the gate working, not a licence | `bash scripts/gates/cm_zero_findings_monotone_ratchet.sh` |
| Test types COVERED-with-proof | **13 of 15** carry a proof (a paired mutation test or an observed-RED record); **2 PARTIAL** (`full-automation`, `HelixQA`), **0 SKIPPED**, **0 unproven**. The 2026-12-06 proof-of-failure pass took unproven 11 -> 0 | `bash tests/test_type_coverage.sh` |
| Custody | done=104, **complete=22**, `evidence_only=0`, incomplete=82, ratchet=52, new=30 — the gate is **RED** on this tree | `bash scripts/gates/cm_status_custody_sweep.sh` |
| Instrument false positives | recorded so they stop being re-litigated | `docs/research/lens_known_false_positives.md` |

### The two findings that change the picture

**1. Four "green" gates were measuring artefacts, not the tree.** `cm_zero_findings_monotone_ratchet`
read the checked-in ledger and printed it as `total_live=`; the ledger said 1311 == the ceiling, so it
PASSed by construction while the tree carried **1899**. It was also **never run by anything** — there is
no `scripts/pre_build_verification.sh` (a discovery lane cited one that does not exist); the real seam is
`scripts/verify-all-constitution-rules.sh`, and the gate was absent from its registry. `tests/test_type_coverage.sh`
validated the manifest's TEXT and reported `ddos 1 COVERED ok` for a file that has never existed.
`CM-DOC-REVISION-HEADER-PRESENT` was mandated by §11.4.44 and had **no implementation at all**.
All four are now fixed; the ratchet is live-by-default, registered, and reads the tree truthfully —
since the 2026-12-06 split it reports **two** metrics (`CODE_TOTAL` + `UNIMPLEMENTED_GATE_DEBT`) and no
single `TOTAL`, and at this revision it is RED on `class='shortcoming' live=6 > ceiling=5` (see the
CURRENT STATE table above for the live numbers and the command that re-derives them).

**2. Custody is blocked by an instrument defect, not by discipline.** `config/custody.conf` sets
`evidence_floor.Bug = runtime` and `evidence_floor.Feature = runtime`, but `record_custody_pairs.sh` — the
only harness that writes RED/GREEN pairs — hardcodes `evidence_class: source` and accepts no
`--evidence-class` flag. So **47 of the 86 guard-required items are unclosable by construction**: a
perfect guard and a perfect pair still trip `L5-EVIDENCE-CLASS-BELOW-FLOOR`. That is why `complete` froze
at 4 across every remediation wave — those 4 are exactly the `Task` items whose floor is `source`.

> **SUPERSEDED later on 2026-12-06 (kept for the decision trail).** The instrument defect in finding 2
> was fixed: the harness now **derives** the evidence class from the machine fields it actually
> observes instead of hardcoding `source`, and the custody blocker was cleared on a real item. Measured
> since: `complete` 4 → 5 → 10 → 22 (`CUSTODY: done=104 complete=22 evidence_only=0 incomplete=82` in
> the table above). So "complete froze at 4" describes the earlier state of this revision, not the
> current one; the sweep is still RED, but now because the live tracker genuinely carries unguarded
> `done` items, not because the harness cannot record them.

### Why NO release tag yet

`helixconstitution-v74.0` is **not** cut. A tag in this state would ship precisely the class of bluff the
operator originally reported. The preconditions are: custody unblocked and its chain real, every one of
the 15 test types resolved honestly (registered mutation / observed-RED / PARTIAL-with-reason), and the
§11.4.40 full-suite retest green on the release candidate. Two of the three have moved since this note
was written: the test-type matrix is **13 COVERED-with-proof / 2 honest PARTIAL / 0 unproven** (the
2026-12-06 proof-of-failure pass cleared the 11 unproven), and the custody harness records evidence
classes again (`complete` 22). Custody itself is still RED on the live tracker, and the release-blocking
condition that remains is the §11.4.40 retest on a release candidate.

### Standing constraint on every parallel wave

Closing an item without producing its guard row in the SAME unit of work makes the release gate redder.
Measured: `done` went 88 -> 102 while `complete` stayed at 4. Waves must close+guard atomically.

---

| Fact | Value | Command that produced it |
| --- | --- | --- |
| Branch | `main` | `git branch --show-current` |
| HEAD | `1f59f176412aa81a1e15916e0dcb38406bb60cd7` | `git rev-parse HEAD` |
| HEAD (short) | `1f59f176` | `git rev-parse --short HEAD` |
| Newest tags | `v1.0.0`, `helixconstitution-v73.7`, `helixconstitution-v73.6`, `helixconstitution-v73.5`, `helixconstitution-v73.4` | `git tag --sort=-v:refname \| head -5` |
| Latest release | `helixconstitution-v73.6` — annotated tag object `94be1545`, tagging commit `553e82cc` | `git cat-file -t helixconstitution-v73.6`, `git rev-parse 'helixconstitution-v73.6^{commit}'`, `git show-ref --tags` |
| Open release candidate | `helixconstitution-v73.7` (cycle opened by `df372fc9`) | `git log --oneline -25` |

### Release state of `helixconstitution-v73.6`

Two independent readings are given because they answer different questions: what the release engine
recorded when it published, and what the platform answers **now** to a read-only request from this host.
The second is stronger; it is also subject to authentication, which is stated where it applies.

| Target | Recorded at release | Re-checked 2026-12-04T12:33Z (read-only) |
| --- | --- | --- |
| `github:HelixDevelopment/constitution` | PASS (`gh`), `22c7aed0` | **200** — `curl -sL https://api.github.com/repos/HelixDevelopment/constitution/releases/tags/helixconstitution-v73.6` |
| `github:HelixDevelopment/HelixConstitution` (old name) | PASS (`gh`), `22c7aed0` | **200** via the API's own redirect to repository id `1238419173` |
| `github:vasic-digital/HelixConstitution` | PASS (`gh`), `22c7aed0` | **404** unauthenticated **and** 404 with the org token → `UNCONFIRMED:` whether the release exists there or the repository moved/was renamed |
| `gitlab:helixdevelopment1/helixconstitution` | PASS (HTTP 201), `df372fc9` | **200** |
| `gitlab:vasic-digital/HelixConstitution` | PASS (HTTP 201), `df372fc9` | **200** |
| `codeberg` (`HelixDevelopment/constitution`) | PASS (HTTP 201), `df372fc9` | **200** |
| `m3w` (`git.m3w.org/Helix/constitution`) | PASS (HTTP 201), `df372fc9` | **403** unauthenticated — the forge requires auth for its API, so the current state is `UNCONFIRMED:` from here |
| `gitflic:helixdevelopment/helixconstitution` | FAIL 422 at `12:20:27Z`, then **PASS (HTTP 200)** at `12:22:40Z` after the payload fix (`a5979c27`) | **403** unauthenticated — `UNCONFIRMED:` from here, but the engine's own 200 is recorded |
| `gitverse:helixdevelopment/HelixConstitution` | FAIL — gateway refusal | **415** re-measured today, unauthenticated: `curl https://api.gitverse.ru/repos/helixdevelopment/HelixConstitution/releases/tags/helixconstitution-v73.6`. The `d00e1eab` commit message records 415 to every request shape, with and without credentials — **not a token problem** |

Recorded evidence lives in `docs/qa/releases/helixconstitution-v73.6.md` and in the publish-evidence
commits `df372fc9`, `22c7aed0`, `6a52e411`, `a5979c27` (the report was rewritten once per attempt, so its
HEAD version shows only the last `--publish-only` run against GitFlic — the per-attempt states above are
read from each commit's own copy of that file).

### What the last cycles actually did (`git log --oneline -25`)

1. **The release engine was built, reviewed and then proven by releasing.** `b1d54317` landed one command
   for every project — a project-agnostic engine (`scripts/release/release_all.sh`) behind a per-project
   shim (`scripts/release.sh`, a symlink), plus the `/release` command, the interactive consent gate that
   lists every platform before it publishes, and fallbacks for absent `gh`/`glab`. `cfefe817` closed a full
   independent review: one blocking, six important, eight minor findings. `43be4afb`, `4fc7b895`
   (`--platforms` filter and `--publish-only`, so one platform can be re-published without cutting a new
   tag), `fc5d5bb7` (real GitFlic publishing against `api.gitflic.ru`), `bce69b4c` (GitVerse implemented to
   its real contract), `5456f1c5` (the tagger requires the tag heading first — CHANGELOG surgery as a
   tested tool) and `afdc785b` (the PREPARE phase called tools with flags they do not take — found by
   running it) followed.
2. **`helixconstitution-v73.6` was then released for real and the real run found four publisher defects no
   dry run had shown** — `d00e1eab`: GitHub's 125 000-character release-body limit (bodies now capped at
   100 000 with a pointer to the CHANGELOG), GitHub's 307 redirect on the renamed repository (curl now
   follows redirects), a GitFlic payload file that was silently EMPTY because a hardcoded `/tmp` path
   survived an earlier edit (written via stdout now), GitFlic's own `description` cap (8000 characters,
   measured), and a GitVerse 422 that was being mis-reported as "already exists" (now only 409, or a 422
   whose body says already/exists, is a skip). Also `PUSH_REMOTES`: URL comparison cannot detect a GitHub
   rename. The engine reports `RELEASE PARTIAL` while any platform fails — never `COMPLETE`.
3. **Earlier in the same stretch**: `73db7ecc` paired `CM-ESCAPE-RATCHET` with a real mutation test and
   stopped the suite from failing on harness noise; `57265650` filed CON-637; `3f5eede4` released
   `helixconstitution-v73.5` as a PROVISIONAL pre-release with that status stated in its changelog;
   `73f42154` recorded the measured v73.5 publication.

### Outstanding work — counted, not remembered

| Source | Count | Command |
| --- | --- | --- |
| `docs/Issues.md` items | **553** | `grep -c '^## ' docs/Issues.md` |
| — `Queued` | **492** | `grep '^\*\*Status:\*\*' docs/Issues.md \| sed 's/.*Status:\*\* *//' \| sort \| uniq -c` |
| — `In progress` | **41** | same |
| — `Ready for testing` | **16** | same |
| — `Reopened` | **2** | same (CON-255, CON-257 — demoted 2026-12-04, see HISTORY) |
| — `Operator-blocked` | **2** | same |
| `docs/Fixed.md` closed items | **52** | `grep -c '^## ' docs/Fixed.md` |

Measured 2026-12-04T21:45Z, after the §11.4.294 remediation recorded in the newest HISTORY entry (it moved
two Bug items out of `Fixed.md` back to `Reopened`). The previous revision's numbers for `Issues.md` (556) and
`Fixed.md` (46) did not match the tree at HEAD either — that drift predates this cycle and is not claimed fixed
here beyond restating the measured counts.

`docs/jev/MASTER_TODO.md` is **Revision 1, 2026-12-01** — the older Jev activation plan ("the decision layer
is actively used (TypeSafe primary), calibrated, reported, token-saving"). Its two `Backlog` tables are
**empty at HEAD** and its `Log` holds one 2026-12-01 line plus the 2026-12-04 cycle narrative, whose
worktree rows (`feat/setup-sh`, `feat/update-sh`, `task/j09b-resolver-parity`) are recorded as landed
elsewhere in the log. So MASTER_TODO contributes no countable backlog; the live backlog is `docs/Issues.md`.
`UNCONFIRMED:` whether the M-series goal in that file is still the active one.

### Known blockers (stated honestly)

- **GitVerse** refuses every publish request at its gateway with HTTP 415, re-measured today. Not a token
  problem (the release commit records the same 415 with and without credentials). The platform is reported
  as a FAIL in every release report until its gateway accepts the request shape.
- **Two `Operator-blocked` items**, both waiting on a rostered human, not on an agent:
  `CON-091` (two orphan reference copies under `scripts/fastcycle/lib/` diverge from the copies the test
  uses — awaiting operator decision O2) and `CON-263` (accept two excluded-lock rows).
- **`REVIEW-OWED` reviews are still owed.** `git log -80 --format='%B' | grep -c REVIEW-OWED` = **12**.
  The HISTORY sections record why (decision D20 banned the claude-native aliases that §11.4.209 requires
  for Opus-xhigh review); **`UNCONFIRMED:` whether D20 is still in force** — confirm with the operator
  before concluding reviews can or cannot run.
- **GitHub organisation token policy.** A read-only `gh api` call against the `HelixDevelopment`
  organisation returns HTTP **403**: "forbids access via a fine-grained personal access tokens if the
  token's lifetime is greater than 366 days". Unauthenticated reads of public endpoints work (200 above);
  `gh`-mediated work does not until the token lifetime is shortened or a classic token is installed.
- **Host at write time** (`df -h /`, `free -g`, `nproc`): `/` 1.8 T with **440 G free (75% used)**,
  **16** cores, **12 G** memory available of 30 G. Disk-heavy suites run one at a time.

## RESUMPTION CHECKLIST — run these before acting on anything above

```bash
cd /home/milosvasic/Projects/constitution
git fetch --all --prune                                   # §11.4.37: fetch before any edit
git log --oneline HEAD..@{u}                              # empty = no upstream work to integrate
git rev-parse HEAD && git branch --show-current
git tag --sort=-v:refname | head -3
bash scripts/run_full_suite.sh --verify-manifest          # must print RESULT: MANIFEST-OK
bash scripts/release.sh --help                            # the supported release path and every flag
grep '^\*\*Status:\*\*' docs/Issues.md | sed 's/.*Status:\*\* *//' | sort | uniq -c

# --- the workstream state REV 17 did not carry ---
python3 scripts/agent_extensions/wave_supervisor.py status            # 15 done / 2 running / 13 pending when measured
python3 scripts/agent_extensions/wave_supervisor.py next -n 5         # what a wave should launch NEXT; never hand-write a wave
git log --oneline -1 -- docs/mission/v77/wave_queue.tsv               # the queue is tracked: its history IS the audit trail

# --- is Claude actually usable? one KEYED probe, with the untrusted-hypothesis control ---
# An UNAUTHENTICATED request returns 401 "this route serves published slots only" — that refusal is about the
# missing credential and says NOTHING about the pool. Never diagnose from it — the finding document did, and
# the first draft of this very section did, an hour after reading that correction.
K=$(python3 -c 'import json,os;print(json.load(open(os.path.expanduser("~/.pi/agent/models.json")))["providers"]["anthropic"]["apiKey"])')
[ "$K" = "sk-ant-oat01-pi-multi-account-proxy" ] && [ ${#K} -eq 35 ] || echo 'NOT the published placeholder — stop'   # control
curl -s --max-time 40 -X POST http://127.0.0.1:41977/anthropic/v1/messages -H "x-api-key: $K" \
     -H 'anthropic-version: 2023-06-01' -H 'content-type: application/json' \
     -d '{"model":"claude-haiku-4-5","max_tokens":8,"messages":[{"role":"user","content":"reply with OK"}]}'
#   -> HTTP 200, "model":"claude-haiku-4-5-20251001", content "OK"   (measured 2026-12-07T18:32Z)
printf 'kimi route :41977 -> %s (404 = no route; Kimi is AUTHENTICATED BUT UNPROVISIONED)\n' \
       "$(curl -s -o /dev/null -w '%{http_code}' --max-time 4 http://127.0.0.1:41977/kimi/v1/messages)"

# --- pool state (metadata only; never print a secret, §11.4.10) ---
out=$(node scripts/agent_extensions/pi-msub/cli.ts slots 2>&1); rc=$?; printf 'rc=%s\n%s\n' "$rc" "$out"   # rc=2 BLIND when measured
ls -la ~/.pi/agent/msub-slots/                            # 0775 + {type,access,refresh,expires} = capture never ran
```

**Do not run `seed`.** It rebuilds `wave_queue.tsv` from `tasks.md` with every row `pending` and every `note`
blank — it would erase 15 done rows, 2 running rows and the only record of their outcomes
(see [the wave queue](#the-wave-queue-owns-the-loop--wave_supervisorpy)).

Last measured state of that suite check (2026-12-04T12:31Z):
`census: go/entry=5 js/entry=1 js/excluded=5 py/entry=32 py/excluded=49 py/fixture=22 py/member=37
runall/entry=12 sh/entry=435 sh/excluded=34 sh/fixture=118 sh/member=383 total=1133` then
**`RESULT: MANIFEST-OK`**. It does **not** refuse on an excluded-set diff any more; the roster-accept step
the older revisions describe is no longer the blocker (see `docs/qa/release-runbook.md`).

---

## HISTORY — dated records, kept for the decision trail, NOT current state

> Everything below this line was written during earlier cycles. The hashes, counts and blocker lists in it
> are that cycle's, not today's. Read it for *why* decisions were taken (D17–D27, the alias ban, the
> toolkit snapshot), never for *what is true now*.

## HISTORY — REV 12, 2026-12-04 21:45 UTC (§11.4.294 reproduction-state remediation)

An independent audit reported that six Bug items sat closed as fixed with `reproduction_state = UNSET`. The list
was re-derived rather than trusted, and the scope was checked against the rule before anything was changed:
§11.4.294(E) scopes the two state fields to a defect, and the engine agrees (`states.go` `closureReproProblems`
scopes C2 to `Type == "Bug"`). So the nineteen Feature/Task rows also carrying `UNSET` are compliant and were
left alone — demoting them would have been an over-correction.

`validate` passed ON THE GAP, and that is the finding worth keeping: the closure gate is armed
(`meta.repro_gate_armed_at = 2026-12-04T16:16:36Z`) but exactly these six rows sit in `repro_gate_exemptions`
frozen at the same instant. The grandfathering that protects work closed before the gate existed is the same
mechanism that made this defect invisible.

Two dispositions, decided from evidence that exists, never by inventing it:

| Item | Disposition | Why |
| --- | --- | --- |
| CON-023 | kept closed, state recorded | RED `116 passed / 1 failed` in the item; GREEN `117 passed, 0 failed` re-run on this tree |
| CON-631 | kept closed, state recorded | RED `uncovered=2` FAIL and GREEN `uncovered=0` PASS both captured; re-run now, `needle=ok` |
| CON-636 | kept closed, state recorded | T17 GREEN re-run and the suite's `result_sha256` is byte-identical to the recorded value; M15 still kills the blind probe |
| CON-637 | kept closed, state recorded | RED refusal JSON captured; S1/S4/S6 PASS re-run now, S6 proving S2 can still fail |
| CON-255 | **demoted to `Reopened`** | the fix appears present (`fc_timer.sh` lines 789-799 accept both spellings) but NO captured RED exists |
| CON-257 | **demoted to `Reopened`** | no artefact, no commit, no in-source record of the fix — nothing supports the closure |

All four recorded items are `reproduced-host-fixture` on a `host-only` surface. None is a live-device
observation, so none was recorded as `reproduced-live`. Evidence: `docs/qa/repro-gate-unset-2026-12-04/VERIFICATION.md`
plus each item's own artefact.

After the change: `validate` OK (605 items), and `SELECT count(*) ... type='Bug' AND status LIKE '%Fixed.md%' AND
reproduction_state='UNSET'` returns **0**. `scripts/testing/sync_issues_docs.sh` regenerated the trackers and
exported all four §11.4.60 classes.

The two demotions are NOT claims that the defects are broken again. They say the closure was unsupported, which
is all the evidence supports.

## HISTORY — Revision 7 body (2026-12-03 22:29 UTC; superseded)

### RESTART NOTE (read first)
The Pi extension `~/.pi/agent/extensions/pi-constitution.ts` was FIXED on 2026-12-03 ~16:40 and is byte-identical to `plugins/pi-constitution/pi-constitution.ts` (md5 `77d0da36…`). A Pi session started BEFORE that time runs the OLD in-memory module and still shows the false "Constitution submodule missing … Proceed anyway (risking governance drift)?" prompt. **Restart Pi; the correct line afterwards is `Constitution: self (canonical root at /home/milosvasic/Projects/constitution)` with no prompt.** Evidence (as of 2026-12-03; the suite has 33 cases after the 2026-12-07 walk-up fix): `plugins/pi-constitution/detect.test.mjs` = 11/11 PASS, including case `i` that reproduces the exact production failure (git probe returns null → state must stay `self`, `gitRootSource=.git-entry`).

### OPERATOR CONSTRAINT IN FORCE
**D20 (verbatim):** "Do not trigger or use any of Claude Toolkit claude native aliases (claude1, claude2, claude3, claude4, claude5) since we are using them now heavily on different project(s) !!!" — all such workers were terminated 16:04; `~/.cache/jev-safety/{run_worker,launch}.sh` are renamed `*.DISABLED-claude-aliases-forbidden`. Consequence: the mandatory independent Opus/Sonnet reviews (§11.4.209) CANNOT run until the operator lifts the ban or quota frees (claude1 was at 0.96 seven-day utilization, reset ≈ 2026-12-08 05:00 UTC). Items needing a review park as REVIEW-OWED — never reported done.

### State at write time (rev 7)
- `main` = **101ea690**, ff-landed, and **all 9 upstreams read CURRENT** (`scripts/sync/push_all_upstreams.sh --apply` → `RESULT: every upstream carries the sha -- exit 0`). Upstream PR #51 (`docs/requests/constitution_requests.md`, items CON-600..628) is merged in; `docs/workable_items.db` resolved to the upstream copy (593 items, integrity ok, max CON-628).
- Landed that cycle (4 commits + merge, all PROVISIONAL-labelled):
  1. `3f70f795` temp-hygiene (CON-616/617/622) — subshell-safe registration, `$BASHPID` re-raise, caller-trap chaining, three-part leak oracle, sweep guard.
  2. `1d8d6088` Jev bundle round-2 fixes (CON-600/602/604/607) — one calibration-state schema + contract test, shared row selection, bounded hook path, honest live test, rank precedence, OpenRouter key/base guard, unguarded `rm -rf` loop in `tests/jev/lib_assert.sh`.
  3. `c862ed32` governance self-detection (CON-624) — extension + shared resolver + runtime-derived pointer + `pi_ran` crash-vs-timeout + manifest gate refuses a non-roster acceptor.
  4. `75677692` cycle docs (DECISIONS D17..D21, MASTER_TODO wave results).
- Worktrees (NOT landed at that time; their own branches): `~/.cache/claude-tmp/wt-setup` (`feat/setup-sh`, round-4 commits) and `wt-update` (`feat/update-sh`, round-3 commits). `wt-basegates` (`fix/base-gates`) was GO-with-follow-ups from round 1.
- `submodules/claude_toolkit`: 48 uncommitted paths (J-09b resolver + the MCP raw-state-to-hosted parity fix T2, RED→GREEN 52/0 verified by the killed worker before it stopped). **Not committed, not reviewed, pointer unchanged.** Snapshot exists at `/mnt/DATA7TB/helix-work/evidence/toolkit-wip2-*.tgz`.

### In flight at write time (rev 7)
1. Suite-manifest regeneration + `--verify-manifest` + `CM-FULL-SUITE-MANIFEST-COMPLETE` (writes only `config/full_suite_manifest.tsv`).
2. tmp-leak ROUND 4 structural fix (S-1…S-6, renamed-interpreter blindness, guard-SIGKILL, T1 precision, RM-D) in `scripts/lib/tmp_run_dir.sh` + `tests/lib/*`.
3. `update.sh` round-3 verification (R2-1 assume-unchanged data loss; R2-2 fail-open walk) in `wt-update`.
4. `setup.sh` round-4 verification (C1 critical rollback data loss; I1 identity on incoming content; I2 dangling marker; I3 orphan gitlink; I4 codegraph false "finished") in `wt-setup`.

### Owed at write time (rev 7), in priority order
1. Collect the four agents' evidence; commit the manifest change; commit the tmp-leak round 4; land the two worktrees only after their verification passes.
2. **Commit the claude_toolkit J-09b work** (48 paths) once a review is possible — or commit it as a PROVISIONAL branch commit purely to stop loss, without landing it on its `main`.
3. Reviews owed (§11.4.209 blocked by D20): bundle round 2, tmp-leak round 4/5, base-gates round 3, update round 4, setup round 5, toolkit J-09b round 1.
4. Then: J-15 (`update.sh`/`setup.sh` post-update codegraph+lumen SYNC, user-space pinned installs, `HELIX_WORK_DIR`/`HELIX_TOOLS_DIR` path configuration per D17), live acceptance on a COPY of `/mnt/DATA1TB/projects/naked_but`, §11.4.40 full-suite retest, then the release tag `helixconstitution-v73.5` (decimal carry from v73.4) with the provisional labelling of §11.4.290(G).
5. Backlog then: 593 workable items — 492 Queued, 57 In progress, 30 Ready for testing.

### Host facts (rev 7)
`/` was at 100% (893M free) at 11:12 and at ~70% (≈470G free) at 17:00 that day after the reclamation pass; all agent working data lived under `/mnt/DATA7TB/helix-work/`. Host load ~66 during the cycle (Lumen bulk index kept running by D13). Disk-heavy suites must run one at a time.

## HISTORY — REV 7 ADDENDUM, 2026-12-03 18:10 UTC (state after the verification wave)

- `main` = **669614e9**, all 9 upstreams CURRENT (`RESULT: every upstream carries the sha -- exit 0`).
- Also landed since rev 6: `6dc28dc7` manifest census 1079→1114 rows (+35, −0, 0 dup, guide resynced);
  `6d62aa1b` pi-constitution detection now uses `node:fs` instead of `pi.exec("test"/"grep"/"readlink")`
  (a gated/failed probe used to produce the false "submodule missing" prompt);
  `669614e9` temp-hygiene round-4 test precision (no_leak 8/0, sweep guard 66/0).
- `--verify-manifest` then exited 3 on ONE problem only: the excluded-set lock diff
  (`tests/jev_live/lib.sh`, `tests/jev_live/run_matrix.sh`, `tests/pi-constitution/lib.sh`).
  Accepting an excluded-set change is a **rostered human** act (§11.4.240 / D5) and was deliberately NOT forged.
  *(No longer the state of the tool — see CURRENT STATE.)*
- **`setup.sh` round-4 VERIFIED (independent agent, machine evidence)**: C1 PASS (a bad `--ref`
  now refuses BEFORE `git submodule add`, so the pre-existing repo's committed + uncommitted files
  survive; exit 3, `.gitmodules` absent), I1 PASS (foreign content never has its script executed;
  exit 3 and undone), I2 PASS (a block whose `@` pointer dangles is replaced), I3 PASS (standalone
  clone updated but its gitlink NOT staged), I4 PASS-with-residual (`--wait`, honest "not verified",
  no concurrent lumen index; residual: no capability probe of the writer's `--wait`, and the failure
  message omits exits 2/4). Suite `tests/install/test_setup_script.sh` = 570 PASS / 2 FAIL on BOTH
  runs; both failures are t22 running the REAL hook installer, whose `post_update_hook.sh` fails three
  gates that already fail in that worktree (`CM-HELIX-DEPS-MANIFEST-PRESENT` BLIND,
  `CM-PR-DELIVERY-ACCOUNT-NAME-FREE` at `CHANGELOG.md:17`, `CM-FULL-SUITE-MANIFEST-COMPLETE`);
  round 4 touched none of them (`git diff --name-only 17f2f9a0..HEAD -- scripts/gates config/full_suite_manifest.tsv CHANGELOG.md` → 0 lines). Setup correctly reports FAILED/exit 5.
- **claude_toolkit**: J-09b committed on branch `task/j09b-resolver-parity` (**a49fba1**, 48 files) to stop
  loss; the parent gitlink is deliberately NOT bumped (the commit is not on the toolkit's `main` and must not
  be pointed at until it lands there).
- **Known workaround, remove after restart**: `submodules/constitution/` exists as an EMPTY
  placeholder (only `README.md`, locally ignored via `.git/info/exclude`) so the OLD in-memory extension
  in an already-running Pi session stops prompting. It holds no checkout and no governance files. Delete it
  once every session runs the fixed extension: `rm -rf "${PWD:?}/submodules/constitution"`.

## HISTORY — REV 8, 2026-12-03 19:20 UTC (autonomous overnight mode, operator AFK)

`main` = **d610a578**, all 9 upstreams CURRENT. Nothing uncommitted except two test files owned by a
running agent (`scripts/fastcycle/tests/test_consumer_required_*.sh` — the harness-precondition fixer).

### Landed since rev 7
- `54132152` **toolkit J-09b pinned** — submodule `main` = `0f2101c`, verified identical on all FOUR of its
  upstreams; the change is the one shared endpoint/key resolution contract + MCP skeleton parity.
- `dc04a773` **base gates landed** (account-name-free, manifest census 1114) including `69c16f5f` census rows
  for that day's new tests + guide resync; pushed after the agent's merge (it had not published).
- `a06ba5f9` **summary generators** (§11.4.12/.53/.60) + `sync_issues_docs.sh` + 13/13 tests.
- `e85aaee1` + `d3158063` **12 workable items closed** with evidence (9 Tasks, 3 Bugs with full §11.4.294
  records; the engine refused the Bug closures twice until `env`+`signature` were real). Ready-for-testing 30→18.
- `d610a578` **D17 wired into a real consumer** — `generate_summaries.sh` now resolves the work root via
  `helix_work_dir.sh` when `TMPDIR` is unset (proved with `env -u TMPDIR … --check` rc 0).

### Owed at rev 8, in priority order
1. `a85bc807` setup.sh review+merge was STILL RUNNING (91+ min; the 570-test suite on a loaded host). Its
   verification already stood: C1 data-loss guard PASS, I1/I2/I3 PASS, I4 PASS with 2 residuals.
2. `4f585ccc` update.sh review+merge (R2-1/R2-2 verified PASS; RM1/RM5/RM6 killed) — awaiting its verdict.
3. `7ce76d25` harness precondition → unblocks CON-183, CON-184, CON-224.
4. `42f712a1` CON-627 (2 gates with no seam) + CON-628 (4 UNCONFIRMED rows) — docs only.
5. `05a90371` toolkit skeleton-parity FAIL-CLOSED (a mutant leaked raw state to a hosted origin while green).
6. `68496b83` CON-618 label switch, **default OFF** so the canon shape is untouched; flipping needs an
   operator amendment to §11.4.182 ext (8) — a proposal doc is part of that deliverable.
7. Then: §11.4.40 full-suite retest → `helixconstitution-v73.5`.

### Needed the OPERATOR at rev 8 (as recorded then)
- `gh` PR creation blocked org-wide by the fine-grained-token lifetime policy (>366 d) → every landing records
  `PR OWED`. Unblock: shorten that token, or install a classic token.
- Rostered `--accept-excluded-change <id>` for the 3 helper files (excluded-set lock).
- CON-615: §12.9 is cited 4× in `Constitution.md` with NO heading — authoring the missing rule is an
  operator act; only a proposal may be produced autonomously.
- CON-602/606/613/614/625/626 per the intake report's "Needs the OPERATOR" list.

## HISTORY — REV 9, 2026-12-04 00:40 UTC (overnight cycle, second stretch)

`main` = **4c46a50e**, **all 9 upstreams CURRENT**. Backlog: **598 items**, `validate: OK`. Nothing
uncommitted except work owned by three running agents (two bug-audit batches and the env-read/ledger job).

### Landed since rev 8 — the release was then code-complete
- **The bootstrap trio is done and on `main`**: `scripts/update.sh` (`f0fcc609`), `scripts/setup.sh` +
  `scripts/install.sh` (`7503b594`). Both reviews reproduced a data-loss defect first: update.sh destroyed an
  uncommitted edit to an `assume-unchanged` file while printing "local changes kept"; setup.sh deleted a
  pre-existing repository (committed AND untracked files) on a bad `--ref`. Proofs: `docs/qa/update-rev3/`,
  `docs/qa/setup-rev4/`.
- `90747ade` **sync_issues_docs stage 1 was dead** — it called `workable-items sync db-to-md --out-dir`, a flag
  that subcommand does not have, so the whole §11.4.12/.53/.60 chain never reached the summaries. Fixed, plus a
  contract guard that asks the REAL binary (a stubbed engine cannot catch a flag-contract defect), mutation killed.
- `f281d0f3` README **doc-link table** generated from each document's own revision header (§11.4.57/.212).
- `4c46a50e` **§11.4.44 headers on Issues.md and Fixed.md** — parser-safe and generator-preserved (both proved on
  copies first). `update_readme_doc_links.sh --check` became rc 0 for the first time.
- `0bde982a` **CON-618 model-segment switch, DEFAULT OFF** (canon shape untouched; flipping is an operator amendment).
- `fa638396` **my duplicate badge tool deleted** and its premise retracted (D25) — `scripts/badges/compute_badges.sh`
  already existed and is what `CM-BADGE-SELF-VALIDATED` validates.
- `5f5f4c54`…`276b7137` **`doc_revision_bump.sh`** (the §11.4.44 script the canon names and this repo never had),
  the **§11.4.261 zero-findings sweep + ratchet** (was "artifact missing", now PASS), the **engine CON-313**
  evidence-chain fix, and the canonical **badge-computer metric test** (52/0, lethal mutant).
- `3f23df86` setup.sh residuals; `3b277436` fastcycle mutation precondition (full sweep **46/46 killed, RC=0**).
- `5d31d82d` **v73.5 changelog** (142 commits, grouped, with a corrections/limits section); `6ba254e6` nine-item
  bug audit (**7 closed**, 2 held at Ready-for-testing because §11.4.292 forbids VERIFIED closure on an
  unreproduced record); `2a79f0be` CON-633 guides; `51236ecf` **release runbook**; `3c259eeb` **D27**; `a6d18248`
  MASTER_TODO state.
- Decisions **D22–D27** recorded, including D26: a `git reset --hard` destroyed uncommitted work and made a
  commit message describe work its tree no longer contained — now banned on a dirty tree, and commit messages
  go through `-F <file>` because backticks in a double-quoted `-m` have bitten this repo twice.

### Gate state at rev 9
badge self-validated PASS · zero-findings sweep PASS · zero-findings ratchet PASS (1311 = ceiling, zero headroom
— so that night's work had to not add findings) · gate-ledger ratchet PASS (391 unimplemented < 394) · escape
ratchet honest `BASELINE SKIP operator_decision_pending` · manifest down to the **excluded-set lock only** ·
`tests/update` full scenario sweep **UNCONFIRMED** (did not finish inside a 1 500 s bound on this host) ·
§11.4.40 heavy retest **NOT RUN**.

### Release v73.5 as it then stood: three operator acts (`docs/qa/release-runbook.md`)
1. `bash scripts/run_full_suite.sh --verify-manifest --accept-excluded-change <rostered-id>` — the suite then
   REFUSED to start until a rostered human accepted the excluded set.
   *(Superseded: `--verify-manifest` answers `RESULT: MANIFEST-OK` today; see CURRENT STATE.)*
2. `TMPDIR=/tmp bash scripts/run_full_suite.sh --include-heavy` — the §11.4.40 retest (TMPDIR choice justified
   by D27: 17 ms vs 277 ms for a trivial SQLite WAL write, and >300 s blocks in the engine tests on that mount).
3. `bash scripts/tag_and_release.sh helixconstitution-v73.5` then push with `--tags`. No manual badge edit is
   needed: the badge computer reads the version from the tag. *(Superseded as the supported path by
   `scripts/release.sh`; see `docs/qa/release-runbook.md`.)*

### Still owed to the operator at rev 9
PR creation (fine-grained-token lifetime, org-wide), the §11.4.209 independent reviews (D20 bans the aliases),
CON-629 (escape-ratchet ceiling), CON-630 (verifier-seam ledger row), CON-615 (the §12.9 text has no heading).

## HISTORY — 2026-12-04 ~22:00 UTC, CON-583: `fc_timer` selftest — two root causes, both fixed

Landed in an isolated worktree (not the CURRENT STATE above; that stays the conductor's).

1. **Candidate fingerprint resolved to a non-repository.** `fc_timer.sh` took a FIXED four levels above
   its own directory as the default repo root — correct only for the VENDORED layout. Self-hosted (this
   canon's own checkout) that is the PARENT of the repository (`/home/milosvasic/Projects`, not a git
   checkout), so every row carried `candidate_fingerprint=UNKNOWN` — rows the metatest V3-m6 guard
   refuses. Now resolved through the canon's ONE two-layout resolver (`scripts/lib/constitution_layout.sh`,
   `cl_owner_project_of`) + a `--show-superproject-working-tree` fallback, lazily so `FC_TIMING=0` stays a
   pure no-op. The selftest's own expectation was loosened by the same defect (its `ROOT` was the same
   parent) and is now derived independently from git.
2. **A wall-clock bound standing in for a state question.** The F-A signal-deferral assertions measured
   elapsed time from process start against `< 1500 ms`; ambient scheduling delay inflates that without
   bound (captured: 4944 ms for `F-A-run-XFSZ` while ten other signals in the same loop were 773–1141 ms;
   and 906 → 1105 ms for the same case under 16 extra spinners). The assertion now reads the property as
   STATE: the 3 s foreground child appends a marker after it finishes and python samples the marker the
   instant the case process is reaped — deferral ⇒ present, immediate ⇒ absent; the deferring variant of
   the same child is the per-signal control needle. Elapsed is printed for the record, never asserted.
