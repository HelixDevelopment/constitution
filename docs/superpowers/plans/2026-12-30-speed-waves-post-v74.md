# Speed waves after the V74 tag: sequenced plan for S1a to S14

**Revision:** 2
**Last modified:** 2026-12-30T18:20:00Z

| Field | Value |
| --- | --- |
| Status | DRAFT plan; nothing here starts before the V74 tag |
| Tracked item | `CON-PENDING-SPEED-WAVES-PLAN` (no id minted); wave items use placeholders `CON-PENDING-SPEED-S0` ... `CON-PENDING-SPEED-S14` |
| Authority | Operator ruling of 2026-12-30, relayed by the conductor, not verbatim: speed, performance and efficiency of the development cycle is ABSOLUTELY CRITICAL; the remaining speed waves continue AFTER the V74 tag; V74 itself is not expanded |
| Source study | The 2026-12-28 speed study (`PLAN_v3.md`, `measure.md`). Both files are machine-local, outside this repository; this plan quotes them. Frozen numbers are in `config/speed_baseline_2026_12.json` (tracked) |
| Labels | MEASURED (read from tracked data or git), QUOTED (from the study, not re-run here), UNCONFIRMED (no tracked evidence) |

## Table of contents

- [Sequencing rule](#sequencing-rule)
- [Baseline, quoted](#baseline-quoted)
- [Wave status](#wave-status)
- [Per-wave plan](#per-wave-plan)
- [Constraints on every wave](#constraints-on-every-wave)
- [Operator decisions still open](#operator-decisions-still-open)
- [What this plan does not claim](#what-this-plan-does-not-claim)

## Sequencing rule

0. Relation to the stop order: the 2026-12-30 operator ruling (`docs/operator_decisions/2026-12-30_release_bar_and_speed.md`, PR #171) supersedes the stop-after-V74 order for speed work only; PR #171 lands first.

1. Nothing in this plan starts before the V74 tag exists on `main` (operator ruling: V74 is not expanded; release seams do not move mid-release).
2. The first action after the tag is wave scheduling WITH the operator: which waves, in what order, with which of D1 to D8 decided. No wave is dispatched on the conductor's own choice of order.
3. Landing order inside a wave follows section [Wave status](#wave-status). Waves that add manifest rows serially still conflict on shared files until S8 lands; develop in parallel, land serially.
4. A wave is dropped, not stretched, if its stated evidence cannot be produced (section [Constraints](#constraints-on-every-wave)).

## Baseline, quoted

Only measured or quoted numbers appear here. Figures marked QUOTED-ML come from the machine-local study (`PLAN_v3.md`, `measure.md`) and are not verifiable from this repository. No after figure of our own is stated anywhere in this plan, and no 10x claim is made.

| Measure | Value | Label and source |
| --- | --- | --- |
| PRs in the study | 42 (#120 to #161): 35 merged, 6 open, 1 closed | QUOTED, `speed_baseline_2026_12.json` `quoted` |
| First commit to merge | median 3.8 h, mean 8.0 h, P75 9.3 h | QUOTED, same |
| Same, frozen by S0 on 33 merged PRs found in git | median 3.54 h, P75 6.92 h | MEASURED, `speed_baseline_2026_12.json` `values` |
| Non-merge commits / base merges / PRs with a base merge | 206 / 48 / 25 of 33 | MEASURED, same |
| Twin-only commits (only HTML, PDF or DOCX twins) | 18 of 206 | MEASURED, same (S0: 33 PRs) |
| Review reports and NO-GO | 112 reports, 82 NO-GO (73%) by one heuristic; 117 and 84 by another; 84 and 55 under the S0 one-file-one-round definition | QUOTED, same (definitions differ; S0 fixed one) |
| Round-1 NO-GO share | 36 of 42 (86%) | QUOTED |
| Full suite | 13.7 h wall, 26 units at the 900 s cap | QUOTED |
| Harness minutes per PR, fix and queue time, reopen or escape rate | UNKNOWN | no tracked measurement; S0 events start collecting |

The study's own conclusion (QUOTED, section 0) is that no source supports a literal 10x; the order is a target, not a prediction. The separate analysis of 2026-12-24 estimated 2 to 2.5x (UNCONFIRMED).

## Wave status

Read from `main` at `49f577a13` (2026-12-30): `scripts/speed/pr_metrics.py`, `config/speed_baseline_2026_12.json`, `scripts/review/precheck.sh` exist; `scripts/review/risk_tier.py`, `config/review_risk_tiers.tsv`, `mutation_plan.py`, `next_action.py` and `changelog.d/` do not; `Constitution.md` has no §11.4.276(K).

| Package | State | Evidence |
| --- | --- | --- |
| S0 measurement and frozen baseline | LANDED | PR #162; `config/speed_baseline_2026_12.json` |
| S3 mechanical pre-review check | LANDED | PR #164 (`scripts/review/precheck.sh`, engine refusal in the PR step library). The optional dispatch hook (decision D7) is a separate, unregistered item |
| S5 twins rendered at tag only | DROPPED | operator answer relayed 2026-12-29: drop S5, PR #163 closed (`docs/requests/history.md`, request `R-2026-12-29T09-29Z`). Twin-related work is not re-opened here |
| S1a, S1b, S1c, S2, S4, S6, S7, S8, S9, S10, S11, S12, S13, S14 | OPEN | none of the NEW files they name exist; existing files are not yet changed for the wave |

Coordination note: the PLAN_v3 acceptance and S7 dependency on S5 (twin rule) need re-reading after the drop; see S7. Operator decision D8 of the study already proposed "S0, S3, S5 now, the rest after the tag"; the 2026-12-30 ruling keeps "the rest after the tag".

## Per-wave plan

Common rule: one PR per package, target at most 15 files and 1000 changed lines, at most 3 review rounds (decision P4, hard stop). Every new check ships a golden pass, golden fail, negative control and paired mutation. Owner-order below is the order of the study; the operator may change it at scheduling.

### Wave 2 (first after the tag): S1a, S1b, S1c, S2, S6

**S1a, constitution clause (K) protocol v3 (text, tier T3).** Goal: the written rules for risk tier, mechanical check first, exhaustive round 1, delta-only later rounds, hard stop, background mutation families. Files: `Constitution.md` §11.4.276, its mirrors (`CLAUDE.md`, `AGENTS.md`, `GEMINI.md`, `QWEN.md`), generated index surfaces, `scripts/gates/covenant_reviewed_digests.tsv`, CHANGELOG, deferral rows. Baseline: round-1 NO-GO 36 of 42 (QUOTED). Evidence: exactly one block per carrier, mirrors in lockstep, digests updated by the reviewer, 12 written scenarios each with one answer. Depends on D1 and D2. Risk: governance text is never T0; wording that lowers (H.9) surfaces would be a defect. Jev: no code change; the text must not reduce the scope of review for the calibration and gate surfaces.

**S1b, §11.4.209 note for T0 on a Sonnet-class model (text, T3).** Goal: allow one independent Sonnet-class review for prose-only changes. Files: §11.4.209 and one sentence in §11.4.231(E). Baseline: T0 was 5 PRs, 6.3 h of 405.8 h in the replay (QUOTED-ML), so the gain is small by the study's own numbers. Evidence: as S1a plus three scenarios (mixed doc and code, README change, anchor text). Depends on D3 and the S1a wording. Risk: binding text must never classify as T0.

**S1c, small constitution notes (text, T3).** Goal: parallel background upstream pushes (delivery still complete only at read-back parity), a §1.1 pointer to the background-mutation rule. The twin note of the study is VOID after the S5 drop. Files: §11.4.299, §1.1. Evidence: as S1a. Depends on S1a. Risk: parity semantics of §11.4.299 must stay intact.

**S2, risk-tier router (script and data, T3).** Goal: compute the tier from changed paths and a tracked map. Files: new `scripts/review/risk_tier.py`, `config/review_risk_tiers.tsv`, golden table (do not reuse the name `tier_route.py`). Baseline: replay of 40 PRs, T2 25 PRs 349.7 h (86%) (QUOTED-ML). Evidence: golden table of at least 40 historical diffs labelled by someone other than the implementer; a PR editing the map is still judged by the base map; unknown path gives T3; three mutations fail. Depends on nothing technically; effective with S4. Risk: a wrong T0 on a critical surface; unreadable diff must be BLIND. Jev: files under the Jev decision and calibration paths are mapped T3.

**S6, census line leaves the tree (script, T3).** Goal: stop the numeric census in the full-suite guide from conflicting between branches. Files: `scripts/full_suite/run_full_suite.py` (census and guide functions), the runner-guide step of `scripts/release/release_all.sh`. Baseline: base merges 48 over 33 PRs (MEASURED). Evidence: adding a suite file without a row still exits 3; two branches each adding a suite merge with no guide conflict. Do not run the forbidden manifest-gate mutation or git-env tests; the owner reruns affected full-suite units per the repository rules. Depends on nothing; keep separate from S8. Risk: `--verify-manifest` is a release-path check.

### Wave 3: S4, S7, S8

**S4, findings schema and protocol enforcement (script, T3).** Goal: structured findings, round cap, delta-only check, tier-aware reviewer substrate. Files: `scripts/fastcycle/review/review_record.py`, the PR step and config libraries, new review rubric guide. Evidence: Sonnet refused on T1 to T3; round 4 refused without a recorded decision; a new round-2 critical finding still blocks; replay on 8 historical multi-round items labelled by someone other than the implementer, demoting no finding later confirmed real. Depends on S1a, S1b, S2, D4. Risk: highest of the plan; any demotion of a real defect fails the guardrail. Rollback switch `review_protocol=v2`. Jev: review of the calibration surface stays on the full protocol.

**S7, CHANGELOG fragments (script, T2).** Goal: one fragment file per item, assembled at release. Files: `changelog.d/`, new assemble script, `config/generated_artifacts.tsv`, `config/delivery.conf` shared-file list. Baseline: 23 of 206 commits touch only twins and shared rows (QUOTED-ML). Evidence: assembly byte-identical over 3 runs and any file order; duplicate or malformed fragment fails; interruption loses no fragment. The study made S7 depend on S5; with S5 dropped that dependency is UNCONFIRMED and must be re-decided at scheduling.

**S8, shared rows as fragments (script, T3, three PRs: deferrals, sweep, manifest).** Goal: remove serial landing on shared TSV files. Files: `scripts/gates/gate_ledger_deferrals.tsv`, `config/constitution_rules_sweep.tsv`, `config/full_suite_manifest.tsv` and their readers. Baseline: manifest changed in 9 of 17 merges in the 2026-12-24 analysis (QUOTED, guide). Evidence: loader output equals the current file row for row at migration; every reader found by a control-needled search is switched; empty directory is BLIND; no `merge=union`. Depends on S6. Risk: dropped rows; deferral ids must still come from the allocator.

### Wave 4: S9, S10, S11

**S9, mutation smoke set and background runner (script, T3, two PRs).** Goal: run the changed gate's paired mutation before landing, long families in the background as a §11.4.290 job. Files: new `scripts/review/mutation_plan.py`, job runner, `release_all.sh` refusal. Baseline: the full suite is 13.7 h and two mutation rows record 4339 s and 4407 s (QUOTED); harness share UNKNOWN. Evidence: seeded gate defect caught; a surviving mutant reopens the item and blocks a fixture tag; killed runner gives overdue, never pass. Depends on S1a, S2, D2. Risk: a false pass on the release path; long mutation families are sharded by mutant, never sampled for landing. Jev: the Jev calibration gates are T3, so all affected mutations run before landing.

**S10, parallel asynchronous upstream parity push (script, T3).** Goal: push to upstreams in parallel with time limits, resumable read-back. Files: `scripts/sync/push_all_upstreams.sh`, PR step library parity and retire steps. Evidence: local bare remotes (one slow, one refusing, one diverged); nothing forced; closure refused while pending. Depends on S1c. Baseline: pushes are sequential today (QUOTED); no minutes figure exists, UNCONFIRMED.

**S11, remove waits between rounds (script, T2).** Goal: one printed next action per open PR from the journal and S0 events. Files: new `scripts/review/next_action.py`. Baseline: gaps of 1.5 to 15 h between rounds (QUOTED-ML); 59% of between-round time in waits over 8 h (QUOTED-ML, UNCONFIRMED, plus or minus 15%). Evidence: a fixture journal per state gives the exact action; unknown state is BLIND; two callers cannot claim one action. Depends on S0 (landed) and S3 (landed). Whether this is the largest single lever is UNCONFIRMED.

### Wave 5: S12, S13

**S12, affected selection and verdict cache (script, T3, two PRs).** Already landed part: the verdict-cache adapter (PRs #135 and #165, `docs/guides/full_suite_verdict_cache_adapter.md`, `scripts/full_suite/verdict_cache_adapter.py`, modes `--cache off|shadow|verify`); S12 is the remaining wiring of affected selection and the PR-path use. Goal: reuse PASS verdicts and run only the affected set on the PR path; release path refuses the cache. Files: wiring of `scripts/fastcycle/gates/affected_set.py` and `verdict_cache.py` into the full-suite runner. Evidence: shadow mode with zero disagreements over an agreed window before use; poisoned entry rejected. Depends on S0 shadow data and a traced input map that does not exist yet (UNCONFIRMED effort). Risk: a cached false PASS.

**S13, keep a GO across a clean base merge (text and script, T3).** Not in the originally approved package. Goal: avoid re-review when `main` moves without touching the PR. Files: §11.4.297(C)(2)(g) note, merge condition in the PR step library. Baseline: 25 of 33 merged PRs had a base merge (MEASURED). Evidence: each condition broken alone forces a new review. Depends on D5, S7, S8, S9. Not for T3 changes. Starts only if the operator decides D5.

### Wave 6: S14 pilot verdict

**S14 (report, T0).** Compare the pilot with the frozen baseline under the study's rules: at least 20 comparable merged PRs after wave 4, at least 10 of them T2, compared within tier and size band, abandoned and replaced items counted from their first commit, median and P75 and total hours reported. "Achieved 10x" may be written only if the measured tier-matched median AND P75 are both at least 10 times lower; otherwise the true figure is reported.

## Constraints on every wave

- Unchanged: data safety, security, host safety, gate verdicts, proof of the batch, §11.4.239 critical-invariant surfaces, every release seam (§11.4.40, .185, .236, .298), the force-push ban, author is not reviewer, §11.4.276(H.9) as the only critical-surface definition.
- Jev real-time calibration must not break (operator CRITICAL order, `docs/requests/history.md` request `R-2026-12-29T13-36Z`). The calibration surface is: `scripts/jev/jev-calibrate-schedule.sh`, `scripts/jev/jev-calibrate.sh`, `lib_calibrate_rows.sh`, the timer units in `scripts/jev/systemd/` (`jev-calibrate.timer`, `jev-calibrate-weekly.timer`, `jev-calibrate-trigger.timer`, `jev-calibrate-stale.timer` and their services) and `tests/jev/`. All of it is mapped T3 by S2; no wave removes or reorders its gates; S6, S8 and S12 change how gates and manifests are listed or cached, so each wave PR must show the Jev gate rows unchanged in the manifest diff (or list each change and why).
- Trend metrics only: speed measures never gate, rank or reward (§11.4.230(E.6)).
- Guardrails (study section 3.3, QUOTED): pause a related package on any critical defect found after landing that the old protocol would have caught, on a reopen or escape rate above baseline once S0 computes it, on any release passing a seam with an unfinished background job, or when the 20-defect seeded test finds fewer than v2.
- Host safety: heavy runs on NVMe scratch only; one gate at a time under `nice`, with load checked first.

## Operator decisions still open

QUOTED from the study (D1 to D8), none recorded as decided in tracked docs: D1 fresh versus inherited round budget after a structural replacement (note: P4 of 2026-12-24 already says no automatic fresh budget, so D1 may be answered by that decision, UNCONFIRMED); D2 landing while long mutation families run; D3 T0 boundary and Sonnet effort; D4 reviewers per tier; D5 whether to allow S13; D6 tracked twins (moot for per-PR work after the S5 drop, tag-time handling UNCONFIRMED); D7 registering the S3 dispatch hook in user settings; D8 timing, answered by the 2026-12-30 ruling (after the tag). Scheduling with the operator is the first post-tag action.

## What this plan does not claim

- No improvement figure for any wave. The study's effect table is an ESTIMATE and is deliberately not copied.
- No 10x. It is the operator's target; the study found no support for it per PR and suggests only throughput (finished items per day, a different metric) could approach it.
- No verification that the study's source files are unchanged; they were not readable from the tracked tree, and line numbers in them must be re-checked on `main` before any implementation.
