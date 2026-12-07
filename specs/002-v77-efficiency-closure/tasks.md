# Tasks — 002 v77 efficiency & closure

| Field | Value |
| --- | --- | --- |
| **Revision** | 1 |
| **Last modified** | 2026-12-08T00:00:00Z |
| **Plan** | `specs/002-v77-efficiency-closure/plan.md` |
| **Rule** | one task = one artifact, ≤20 min, evidence quoted or the task is not done |

## Phase P1 — Instrument honesty (blocking: no closure before this)

- [ ] T001 Close R2 — the gate-wiring instrument refuses and nothing consumes the refusal. Wire its verdict into a seam, or retire it and cite the removal. Evidence: the instrument's exit code changing a gate outcome.
- [ ] T002 Close R3 — 235 of 350 gates outside the §11.4.32 sweep. Register the safe fast ones; add a reason column for the rest. Evidence: before/after registered counts.
- [ ] T003 Fix the `rb_curl` missing `-L`: a 301 read-back reports `UNCONFIRMED` while the run exits 0. Evidence: read-back before/after for the renamed upstream.

## Phase P2 — v74 tag bar (34 items)

### P2a — operator-dependent (4)
- [ ] T004 CON-498 — needs operator act. Record the exact command and block.
- [ ] T005 CON-574 — needs operator act. Record and block.
- [ ] T006 CON-624 — needs operator act. Record and block.
- [ ] T007 CON-645 — needs operator act. Record and block.

### P2b — main-red gates (3)
- [ ] T008 CON-450 — verify premise, fix at root, close with evidence.
- [ ] T009 CON-653 — verify premise, fix at root, close with evidence.
- [ ] T010 CON-654 — verify premise, fix at root, close with evidence.

### P2c — secret-scanner false-PASS / blind spots (9)
- [ ] T011–T019 — first three per cycle; each must be reproduced as a false-PASS before it is fixed, and the same input must FAIL afterwards.

### P2d — the remaining tag items
- [ ] T020–T034 — destructive-path guard critical, unproducible §11.4.40 retest (CON-642/669), release-tool auth skips (CON-517/479/485), upstream/submodule governance (CON-402/519/541), mandatory-anchor absences (CON-641/645/665/667/668), failed fixes (CON-255/257).

## Phase P3 — Test-type completeness

- [ ] T035 full-automation — three failing assertions at `tests/test_run_full_suite.sh:1558/1562/2393`; the sweep cannot conclude while its baseline is red.
- [ ] T036 HelixQA — no real bank run; 6 of 8 go.mod replace targets absent. Either produce a bank run or record an honest SKIP with the blocker tracked.
- [ ] T037 performance + benchmarking — now `tier=default`; confirm they execute in a default run.

## Phase P4 — Docs and materials

- [ ] T038 Reconcile the two divergent workable-items DDLs (`schema.sql` says v4, `schema_embed.sql` says 8, live DB says 8). **First — this is the only one that can corrupt data.**
- [ ] T039–T043 user manuals for the 5 highest-traffic undocumented components.
- [ ] T044–T046 the 3 diagrams that block comprehension, derived from source where possible.
- [ ] T047 §11.4.60 composite export sync across all eight classes.

## Phase P5 — Multi-subscription (parallel)

- [ ] T048 `pi-msub` identity defect — stable claim (`user_id`) instead of secret; add `UNDETERMINED`; mutant: two slots, different secrets, same claim → verify MUST FAIL.
- [ ] T049 Claude logins 2–5 with `/msub capture` after each. Operator-only.
- [ ] T050 Kimi login 2 with `/msub capture`. Operator-only.
- [ ] T051 Verify the pool: 5 distinct Claude + 2 distinct Kimi, all oauth.
- [ ] T052 Prove failover under a real limit. **Cannot be claimed without a real limit hit.**

## Phase P6 — Release

- [ ] T053 Quiesce the tree — no agents writing.
- [ ] T054 §11.4.40 full retest on the quiescent tree.
- [ ] T055 Tag and push to all 9 upstreams with read-back.
- [ ] T056 Post-release parity check on every upstream.

## Phase P7 — LLM Catalog loop

- [ ] T057 Run its update script against the released code.
- [ ] T058 Exhaustive LIVE testing; gather issues.
- [ ] T059 Repeat until zero Constitution-related findings.

## Phase P8 — PR merge

- [ ] T060 Constitution merged to main through the PR path.
- [ ] T061 LLM Catalog merged to main through the PR path.

## Dependencies

P1 blocks P2. P2 blocks P6. P5 is independent of P1–P4. P6 blocks P7. P7 blocks P8.
T048 blocks T051. T049/T050 are operator-only and block T051.

## Honest boundary

34 of 536 items close here. 502 defer with recorded reasons, including 47 low-severity defects that
ship. T052 is unprovable until a real limit is hit; T049/T050 cannot be done by an agent.
