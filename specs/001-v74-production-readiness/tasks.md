---

description: "Task list for v74 Production-Readiness — unfinished operator requirements"
---

# Tasks: v74 Production-Readiness — unfinished operator requirements

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T01:39:26Z |
| Status | active |

## Table of contents

- [Format: `\[ID\] \[P?\] \[Story\] Description`](#format-id-p-story-description)
- [Path Conventions](#path-conventions)
- [Phase 1: Setup (Shared Infrastructure)](#phase-1-setup-shared-infrastructure)
- [Phase 2: Foundational (Blocking Prerequisites)](#phase-2-foundational-blocking-prerequisites)
- [Phase 3: User Story 1 — A completion claim is provable, not asserted (Priority: P1) 🎯 MVP](#phase-3-user-story-1-a-completion-claim-is-provable-not-asserted-priority-p1-mvp)
- [Phase 4: User Story 2 — The corpus says what it means and means one thing (Priority: P1)](#phase-4-user-story-2-the-corpus-says-what-it-means-and-means-one-thing-priority-p1)
- [Phase 5: User Story 3 — No operator requirement is lost, no issue state stale (Priority: P1)](#phase-5-user-story-3-no-operator-requirement-is-lost-no-issue-state-stale-priority-p1)
- [Phase 6: User Story 4 — Every pull request reviewed and merged (Priority: P2)](#phase-6-user-story-4-every-pull-request-reviewed-and-merged-priority-p2)
- [Phase 7: User Story 5 — The command surface exists out of the box (Priority: P2)](#phase-7-user-story-5-the-command-surface-exists-out-of-the-box-priority-p2)
- [Phase 8: User Story 6 — Concurrency and loops bounded and observable (Priority: P2)](#phase-8-user-story-6-concurrency-and-loops-bounded-and-observable-priority-p2)
- [Phase 9: User Story 7 — Release machinery produces evidence (Priority: P2)](#phase-9-user-story-7-release-machinery-produces-evidence-priority-p2)
- [Phase 10: User Story 8 — Domain closures (Priority: P3)](#phase-10-user-story-8-domain-closures-priority-p3)
- [Phase 11: User Story 9 — Documentation obligations carry a verdict (Priority: P3)](#phase-11-user-story-9-documentation-obligations-carry-a-verdict-priority-p3)
- [Phase 12: User Story 10 — Mission closure runs LIVE (Priority: P3)](#phase-12-user-story-10-mission-closure-runs-live-priority-p3)
- [Phase 13: Release & Delivery](#phase-13-release-delivery)
- [Dependencies & Execution Order](#dependencies-execution-order)
  - [Phase dependencies](#phase-dependencies)
  - [Parallel opportunities](#parallel-opportunities)
- [Implementation Strategy](#implementation-strategy)
  - [MVP first (US1 only)](#mvp-first-us1-only)
  - [Incremental delivery](#incremental-delivery)
  - [Notes for whoever executes this](#notes-for-whoever-executes-this)

**Input**: Design documents from `specs/001-v74-production-readiness/`

**Prerequisites**: `plan.md` (required), `spec.md` (required), `research.md` (required)

**Tests**: included deliberately. This feature *is* verification infrastructure, so §11.4.224 (test-first) and §11.4.4(b) (four layers) bind every task that writes executable code. A task with no test is a task whose claim cannot be checked.

**Organization**: grouped by user story so each story is independently implementable, testable and demonstrable. Story order follows `plan.md` Phase A–J.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: may run in parallel — different files, no dependency on an unfinished sibling.
- **[Story]**: `US1`–`US10`, or `SETUP` / `FOUND` / `REL` for the non-story phases.
- Every task names exact paths and carries:
  - **Refs** — the FR(s) and/or SC(s) it closes;
  - **Accept** — the machine-checkable acceptance line. A task is not done when
    the code exists; it is done when **Accept** passes and its evidence is captured.
- **Verify** — who/what checks it, honouring §11.4.240 (producer ≠ verifier): the
  task's own author never certifies it.

## Path Conventions

Single-project repository. Paths are repo-root relative:
`scripts/<domain>/`, `tests/<domain>/`, `config/`, `docs/mission/v74/`, `specs/001-v74-production-readiness/`.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: produce the "before" numbers every later claim is measured against. No behaviour change.

- [ ] T001 [SETUP] Record the bridge baseline exactly as measured — run `bash scripts/extensions/validate_bridge.sh`, capture stdout to `qa-results/p3/bridge_baseline.txt` and pin the run id. **Refs** SC-011. **Accept** the captured file contains the run's own score line (`4/7 EVALUABLE CHECKS PASSED` at `44d49e65`) or whatever the live run prints; no score is typed by hand. **Verify** a second reader re-runs the command and diffs.
- [ ] T002 [P] [SETUP] Capture the custody "before" state — run `bash scripts/gates/cm_status_custody_sweep.sh`, record exit code, findings counts, and `wc -l config/custody_ratchet.tsv` into `docs/mission/v74/p3_custody_baseline.md` (§11.4.44 header). **Refs** SC-001. **Accept** the baseline file exists with the three numbers and the command that produced them.
- [ ] T003 [P] [SETUP] Verify the tracker is self-consistent before touching it — `workable-items validate --db docs/workable_items.db` and `workable-items diff --db … --issues … --fixed …`. **Refs** SC-002 (prerequisite). **Accept** both exit 0; the captured output records the item count.
- [ ] T004 [P] [SETUP] Confirm the four new artefacts are §11.4.44-clean — `python3 scripts/testing/doc_header_scaffold.py --check` over `specs/001-v74-production-readiness/*.md` plus `docs/mission/v74/P3_speckit_lifecycle.md`. **Refs** §11.4.44. **Accept** `missing=0` for those files.

**Checkpoint**: before-state captured; nothing else may claim progress until it is.

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: the shared instruments US1–US9 all lean on.

**⚠️ CRITICAL**: no user-story task starts until this phase is green.

- [ ] T005 [FOUND] Build the per-gate deferral-custody instrument — `scripts/gates/ledger_per_gate_custody.py` classifying `scripts/gates/gate_ledger_deferrals.tsv` (634 rows; 137 on `OWED-GATE-191`, 266 on `OWED-GATE-192`) into `per-gate-id` / `grouped-with-reason` / `bucketed`, plus its report and guide. **Refs** FR-004. **Accept** the report enumerates 634 rows with zero unclassified; **paired §1.1 mutation** in `tests/gates/test_ledger_per_gate_custody_mutation.sh` (a fabricated bucketed row without a reason MUST be classified `bucketed`). **Verify** an independent reader replays the mutation and confirms RED→GREEN. §11.4.18: in-source block + `docs/scripts/ledger_per_gate_custody.md`.
- [ ] T006 [FOUND] Wire the new gate and the existing anchor-seam gate into the sweep registry — add rows to `config/constitution_rules_sweep.tsv` (the custody row is already at line 38 `CON-STATUS-CUSTODY-SWEEP`). **Refs** FR-004, SC-003. **Accept** the sweep runs both rows and its captured output shows each row's verdict; a probe that the sweep would notice a missing script (rename one, capture the FAIL, restore).
- [ ] T007 [P] [FOUND] Author the §11.4.18 companion guide for every script T005 creates, so the script-docs ratchet does not grow. **Refs** §11.4.18 (constraint on all script tasks). **Accept** the ratchet's `missing_guide` and `not-fully-documented` counts do not increase versus the T002 baseline.
- [ ] T008 [P] [FOUND] Record the gate-ledger baseline — run the ledger gate (`CM-GATE-LEDGER-RATCHET` surface) before and after T005/T006 and capture the unimplemented count. **Refs** SC-003, §11.4.227(A). **Accept** two captured counts; the later is `≤` the earlier and the delta is explained.
- [ ] T009 [FOUND] Checkpoint: run the pre-build sweep and capture it. **Refs** plan Phase B. **Accept** the sweep's verdict file exists; a non-green result blocks Phase 3 and is reported, not worked around.

**Checkpoint**: the foundational instruments exist and are wired — user-story work can begin.

---

## Phase 3: User Story 1 — A completion claim is provable, not asserted (Priority: P1) 🎯 MVP

**Goal**: shrink the custody ratchet with real guards, close the review debt, and make §11.4.239–.262 mechanically resolvable.

**Independent Test**: `bash scripts/gates/cm_status_custody_sweep.sh` exits 0 on a strict subset of the T002 baseline.

- [ ] T010 [P] [US1] Custody population, batch 1 — pick 12 ids from `config/custody_ratchet.tsv`, and for each add a `guard_registry` row (matching the exact `CON-NNN` id) plus an executable guard under `tests/custody/guards/` that fails on the pre-fix artifact and passes after. **Refs** SC-001 (enables FR-001/FR-003). **Accept** the 12 items now satisfy L2–L5 in `scripts/custody/custody_sweep.py`; the ratchet file shrinks by 12 in the same delivery. **Verify** the sweep, run by someone other than the author.
- [ ] T011 [P] [US1] Custody population, batch 2 — next 12 ratcheted ids, disjoint from T010. **Refs** SC-001. **Accept** as T010.
- [ ] T012 [P] [US1] Custody population, batch 3 — next 12 ratcheted ids, disjoint from T010/T011. **Refs** SC-001. **Accept** as T010.
- [ ] T013 [US1] Custody population, batch 4 — the remaining ratcheted ids, including the 22 whose id appears in no executable file at all (`P1_items_census.md` measured 22/65). For each: locate an existing guard or author one; a guard that cannot exist becomes a permanent-exit row in `config/custody_ratchet_exited.tsv` with a measured reason. **Refs** SC-001, FR-001. **Accept** the ratchet set is a strict subset of the T002 baseline and every exit row carries a reason; no silent removal (§11.4.122).
- [ ] T014 [US1] Close the review debt — enumerate the landings whose §11.4.209 review never ran (the archaeology's `git log -80 --grep` found 12; `docs/CONTINUATION.md` carries 2 `REVIEW-OWED` mentions today — reconcile both counts), then run the review for each on the Opus-`xhigh` substrate or record a genuine unavailability plus the sanctioned Sonnet fallback **as a captured fact**. Output `docs/mission/v74/p3_review_owed.tsv`. **Refs** FR-003. **Accept** every enumerated landing has a verdict line naming model + effort (or the recorded fallback fact); zero rows are empty.
- [ ] T015 [US1] Audit §11.4.239–§11.4.262 — for each anchor in the band, record its enforcement seam or author a per-anchor deferral with a measured blocker, in `docs/mission/v74/p3_239_262_enforcement.tsv` + the ledger. **Refs** FR-001, SC-003. **Accept** every anchor in the band resolves to `seam:<path>` or `deferred:<tracked-id>`; zero `unresolved`.
- [ ] T016 [US1] Re-measure every `UNCONFIRMED` row in the mission backlog — each gets `confirmed` / `refuted` / `deferred-with-blocker` plus a **class-matched control needle** (§11.4.201(7)(b), §11.4.273). Output `docs/mission/v74/p3_unconfirmed_verification.md`. **Refs** FR-002. **Accept** zero rows remain `UNCONFIRMED`; every negative result cites its positive control.

**Checkpoint**: US1 demonstrable — the custody sweep is green on a shrunken set and every reviewed landing has a recorded verdict.

---

## Phase 4: User Story 2 — The corpus says what it means and means one thing (Priority: P1)

**Goal**: one anchor per number, no phantom citations, no undefined "proper form".

*Runs in parallel with Phase 3: touches governance text and corpus gates, not the custody/audit tooling.*

- [ ] T017 [P] [US2] Make CON-600's "proper form" checkable — define the predicate over `docs/requests/constitution_requests.md`, implement `scripts/gates/cm_requests_proper_form.sh` + `tests/gates/test_cm_requests_proper_form_mutation.sh`, and record the operator's confirmation of the predicate (§11.4.66) or state that it is the agent's reading. **Refs** FR-005. **Accept** the gate FAILs on a fabricated malformed row and PASSes on the current file; the definition is quoted in the script header.
- [ ] T018 [P] [US2] Resolve CON-614 (`toolkit aliases as one system + Kimi Code + llmctl`) by artefact, not by tracker word — search for a citable implementation; if none, author the integration point or record the measured absence and open a shaped item. Output `docs/mission/v74/p3_con614_evidence.md`. **Refs** FR-006. **Accept** the row closes only with a `path` that reproduces its claim; otherwise the item stays open with the search recorded.
- [ ] T019 [US2] Assemble the anchor-by-anchor operator ruling packet for §11.4.290 / §11.4.292 / §11.4.288 / §11.4.156 → `docs/mission/v74/p3_operator_ruling_packet.md`, one question per anchor with the concrete choice and its consequence. **Refs** FR-010 (**DEFERRED execution** — operator-owned). **Accept** the packet exists and each of the four anchors has exactly one answerable question; the FR stays deferred until the operator answers.
- [ ] T020 [P] [US2] Close CON-615 by measurement — at the delivery commit, record whether `§12.9` has a heading (`Constitution.md:10329` at `44d49e65`) and close the item citing `path:line` **or** author the rule in `Constitution.md` + `CLAUDE.md` + `AGENTS.md` in lockstep if the heading is gone. **Refs** FR-007. **Accept** the closure cites a locator that `sed -n '<line>p'` prints, or the mirrored authoring passes the propagation gate.
- [ ] T021 [P] [US2] Triage the double-claimed anchor's PRs (48, 49) — read the platform, merge the correct one, close the other with a recorded reason against the corpus numbering note (`Constitution.md:13488`), and re-assert that each `§11.4.30x` number has exactly one heading. **Refs** FR-008, SC-004. **Accept** `grep -c '^### §11\.4\.30[0-9]' Constitution.md` shows one line per number and `gh pr view 48,49` shows no open state (or a recorded blocker).
- [ ] T022 [P] [US2] Author the §11.4.140 prefix-chain amendment (clauses H–K) in `Constitution.md` + both mirrors with lockstep hash equality, plus its propagation gate. **Refs** FR-009. **Accept** the anchor-block-integrity gate passes across the three files and the new clauses are cited by the registry's own grammar text.
- [ ] T023 [US2] Re-verify the whole corpus after T020–T022 — run anchor-block integrity and the propagation-gate family; capture the verdicts. **Refs** SC-004, FR-007/FR-008/FR-009 acceptance. **Accept** zero duplicate blocks, zero mirror drift; the captured output is attached to the delivery.

**Checkpoint**: corpus integrity holds; US2 demonstrable on its own.

---

## Phase 5: User Story 3 — No operator requirement is lost, no issue state stale (Priority: P1)

*Parallel with Phases 3 and 4: touches hooks, `docs/requests/`, `docs/jev/`.*

- [ ] T024 [US3] Wire the §11.4.210 operator-request auto-capture hook — `scripts/hooks/request_capture.sh` + registration in the live hook settings (operator consent required to register; unregistered = PROVISIONAL, stated as such) + a test that submits a prompt through the real hook path. **Refs** FR-011, SC-005. **Accept** a captured before/after pair shows a new newest-first row in `docs/requests/history.md` with track/alias/timezone fields and no manual step; if registration is withheld, the task reports PROVISIONAL and the item stays open.
- [ ] T025 [P] [US3] Declare and verify the items→Issues mirror — a tracked `.workable-items-sync.yaml` with `enabled: true`, `scope.recursive`, `mode: dry-run` first; run the verifier and record its three-valued exit. **Refs** FR-012. **Accept** the verifier's exit code and per-leg verdicts are captured; any unreadable leg reports UNCONFIRMED (exit 2), never "synced".
- [ ] T026 [P] [US3] Extend the token-efficiency harness with the decision-layer arm and record the honest result — BEFORE (`JEV_GATE=off`) vs AFTER on a frozen workload, provider usage fields. If the BEFORE arm cannot run (no validated endpoint), record `UNCONFIRMED` naming the missing arm. **Refs** FR-013 (**live arm conditionally deferred**). **Accept** the record carries either a measured pair or the literal `UNCONFIRMED:` with the reason; no inferred improvement.

**Checkpoint**: intake is mechanical; US3 demonstrable.

---

## Phase 6: User Story 4 — Every pull request reviewed and merged (Priority: P2)

*After Phase 3, so merged work is custody-backed.*

- [ ] T027 [US4] Merge the open PRs as PROVISIONAL — for each of 48/49/50: read it back from the platform, review, merge with findings filed as tracked items, then declare PROVISIONAL-DONE with the verification job scheduled (§11.4.290). **Refs** FR-014. **Accept** `gh pr list --state open` no longer lists them, or each carries a recorded reason + `gh` error text; every filed finding has a `CON-NNN` id.
- [ ] T028 [US4] Enforce the pre-release PR condition — add the "no open PR at release" check to the release seam and `config/delivery.conf`, so FR-015/FR-016 hold mechanically rather than by intent. **Refs** FR-015, FR-016, SC-006. **Accept** a fabricated open-PR fixture makes the check FAIL; the real state is captured.
- [ ] T029 [US4] Produce the J-09 escalation packet — the review stopped at `R_max` 5 (NO-GO r5); assemble the findings, the two options and their consequences for decision **D8**, and record the escalation under §11.4.276(E)(3). **Refs** FR-017 (**DEFERRED execution**). **Accept** the packet exists, cites `docs/jev/DECISIONS.md:16`, and the FR stays deferred until D8 is answered.
- [ ] T030 [US4] Plan the J-11/J-10 bundle without executing across the blocker — record the bundle contents, the exact post-D8 sequence (bundle → PR → merge → PROVISIONAL pre-release → push to all upstreams) and the unblock dependency. **Refs** FR-018 (**DEFERRED**, chained on FR-017). **Accept** the plan names each step with its proving command and states the chained blocker.

**Checkpoint**: US4 deliverable is the merged-or-reasoned PR set plus two honest escalations.

---

## Phase 7: User Story 5 — The command surface exists out of the box (Priority: P2)

*Lane 1 of Phase G. All seven tasks touch `actions/` + `tests/actions/` — mutually [P] because each adds its own registry row and its own generated file.*

- [ ] T031 [P] [US5] `/deblock` — registry row + generated per-agent command + the unblock action it performs (releases a blocked long-op/lock with recorded evidence, §11.4.232/G). **Refs** FR-019. **Accept** both the `/DEBLOCK` and `DEBLOCK ::` forms expand identically; the command refuses when nothing is blocked.
- [ ] T032 [P] [US5] `/solo` — registry row + generated command + its behaviour (single-agent mode, no fan-out). **Refs** FR-020. **Accept** as T031.
- [ ] T033 [P] [US5] `/continue` — registry row + generated command that respawns dead agents via the §11.4.147 registry with no work lost. **Refs** FR-021. **Accept** the command's dry-run lists the dead registry rows it would respawn; nothing is silently dropped.
- [ ] T034 [P] [US5] `/check_progress` — registry row + generated command that reports progress and fans out further subagents when stalled (ties to §11.4.97/§11.4.103). **Refs** FR-022. **Accept** on a stalled fixture it dispatches; on a proceeding fixture it does not.
- [ ] T035 [P] [US5] `/create_command` — registry row + generated command that mints a new registered action (data, not code, per the registry's own design). **Refs** FR-023. **Accept** minting a command produces a registry row + a generated file and is idempotent on re-run.
- [ ] T036 [P] [US5] `/report_issue` with `/issue` alias — registry row + generated command delegating to the existing item-creation engine (`scripts/reporting/report_item.sh`). **Refs** FR-024. **Accept** the command creates a real item in `docs/workable_items.db` with Type/Status/id and syncs the derived docs; a refused classification is reported, never guessed.
- [ ] T037 [US5] Help + autocompletion + docs for every registered command — generated from `actions/registry.yaml` so a new row cannot be undocumented. **Refs** FR-025, SC-007. **Accept** every registered action appears in `--help` and in the completion file; a fabricated registry row appears in both without a code change.

**Checkpoint**: US5 demonstrable in a clean clone for all six commands plus help.

---

## Phase 8: User Story 6 — Concurrency and loops bounded and observable (Priority: P2)

*Lane 2 of Phase G: `scripts/hooks/`, `scripts/dispatch_stamp.sh`, `config/agent_caps.conf`.*

- [ ] T038 [US6] Concurrency cap engine — three declared sets (`max 40` / `default 25` / `min 12`) in `config/agent_caps.conf` + enforcement that refuses the 41st dispatch and names the cap. **Refs** FR-026. **Accept** captured refusal for #41 and acceptance for #40; the caps are config, never hardcoded in two places.
- [ ] T039 [P] [US6] Root-level event-driven heartbeat — `scripts/heartbeat/` with a producer and a subscriber, distinct from a polled status file (§11.4.232(C) liveness). **Refs** FR-027. **Accept** a captured event arrives without polling; an idle producer emits nothing rather than a static value.
- [ ] T040 [P] [US6] Constitutional endless-loop detection — a declared bound, a detector that terminates and records, and the anchor text stating it. **Refs** FR-028. **Accept** a deliberately looping harness is stopped and a tracked record explains the stop; the bound is declared once in config.
- [ ] T041 [P] [US6] Session chunking, lane cap, handoff watchdog, context clearing — one mechanism, four declared thresholds, each individually observable. **Refs** FR-029. **Accept** each of the four is demonstrated by its own captured probe; none is a plan-only artefact.
- [ ] T042 [P] [US6] Lane tool exclusion + measured token reduction — restrict a lane's tool surface and measure the token delta before/after on a fixed workload. **Refs** FR-030. **Accept** the measured deltas are captured; a reduction is claimed only if the measurement shows it.
- [ ] T043 [US6] `dispatch_stamp.sh` refuses a dispatch without `class=` — plus the test that a well-formed dispatch still passes. **Refs** FR-031, SC-008. **Accept** missing `class=` exits non-zero with a usage message; present `class=` exits 0.

**Checkpoint**: US6 demonstrable — caps, heartbeat, loop stop, chunking, exclusion, dispatch refusal each with its own captured probe.

---

## Phase 9: User Story 7 — Release machinery produces evidence (Priority: P2)

*Lane 3 of Phase G: `scripts/release/`, `scripts/fastcycle/`, `scripts/sync/`, `scripts/labels/`.*

- [ ] T044 [US7] Release gate over the enumerated union of recent releases — the input set is listed and recorded, not implied. **Refs** FR-034. **Accept** the gate prints the release set it reasoned over and a fabricated older release changes the verdict.
- [ ] T045 [P] [US7] Root-level release-progress document generator — emits a §11.4.44-compliant document with a revision header and machine counts. **Refs** FR-035. **Accept** the document regenerates byte-identically on unchanged input and its header passes the header check.
- [ ] T046 [P] [US7] Back FR-032 with an artefact — `docs/jev/WORK_LOG.md:120` claims `scripts/fastcycle` closed convergence "with in-repo artefacts"; either that artefact reproduces the 2–3-day convergence or the requirement stays open with the measurement recorded. **Refs** FR-032. **Accept** a `path` that reproduces the claim, or the item is explicitly reopened with the search evidence.
- [ ] T047 [P] [US7] Real-time PR/Issue event watch across forges — a watch mechanism with a declared poll/webhook strategy and a captured event. **Refs** FR-033. **Accept** a captured event from a real forge (or an honest `credentials_absent` SKIP naming the variable only); no fabricated event.
- [ ] T048 [P] [US7] Verify the model-name label switch defaults OFF — fresh-clone labeler run shows the 3-field legacy label, plus a regression test that a default-on switch would fail. **Refs** FR-036. **Accept** the captured label output carries no model field by default; flipping the switch on changes it.
- [ ] T049 [P] [US7] Split release and debug build trees — separate output roots with distinct `.gitignore` handling and a test that neither leaks into the other. **Refs** FR-038. **Accept** a release build produces no debug artefacts and vice versa; both roots are ignored by version control (§11.4.30).
- [ ] T050 [US7] Author the new version of the setup prompt — the operator-facing on-ramp reflecting the current mechanisms, checked against the commands actually registered. **Refs** FR-037. **Accept** every command and path the prompt names exists; the doc carries a revision header and is reachable from the README (§11.4.212).

**Checkpoint**: US7 demonstrable — each of the seven has an artefact that reproduces its claim.

---

## Phase 10: User Story 8 — Domain closures (Priority: P3)

*Lane 4 of Phase G: `scripts/jev/`, `config/`, test-type inventory.*

- [ ] T051 [US8] Jev J-02 gate — classify 402/429/5xx/auth responses and cascade with per-endpoint cooldown. **Refs** FR-039. **Accept** a fixture for each response class produces the declared action; cooldown is observable and per-endpoint.
- [ ] T052 [P] [US8] `decisions.jsonl` rotation/cap + ambient `JEV_MODEL`/`JEV_CA_FILE` hazard reporting. **Refs** FR-040. **Accept** the cap is applied and each rotation recorded; with the ambient variables set, the status output names them as a hazard rather than honouring them silently.
- [ ] T053 [P] [US8] Test-type coverage — regenerate the per-type table; every type is either run-with-verdict or carries a §11.4.3 SKIP reason code from the closed set. **Refs** FR-041. **Accept** zero types in an unstated state; each SKIP reason is a member of the declared set.
- [ ] T054 [P] [US8] Drive the three P4 residual lists to terminal — `P4_jev_calibration.md` (enforce-mode blockers), `P4_codegraph_lumen_efficiency.md` (follow-ups), `P4_helixqa_gap.md` §7 (owed): each row `fixed-with-evidence` or `SKIP-with-reason`. **Refs** FR-042. **Accept** zero rows left as "tracked, will do" without a blocker and a carrier.

**Checkpoint**: US8 demonstrable — no domain list has an open row without a reason.

---

## Phase 11: User Story 9 — Documentation obligations carry a verdict (Priority: P3)

*Lane 5: `docs/` obligations + the P5 instrument. Depends on gates landed in Phase G for its re-run.*

- [ ] T055 [P] [US9] Turn the 7 `NOT-RUN` obligations into run-with-verdict or SKIP-with-reason, and the 2 `FAIL` into PASS or a tracked-open item — updating `docs/mission/v74/P5_doc_materials_audit.md` with a new revision. **Refs** FR-043, SC-010. **Accept** the regenerated distribution has zero `NOT-RUN` without a reason code.
- [ ] T056 [P] [US9] Repair the 3 `PASS-VACUOUS` obligations so each can FAIL when mutated (§1.1) — capture the mutation RED for each. **Refs** FR-044, SC-010. **Accept** zero `PASS-VACUOUS`; each repaired check has its mutation output attached.

**Checkpoint**: US9 demonstrable — the P5 instrument reports no vacuous and no unreasoned rows.

---

## Phase 12: User Story 10 — Mission closure runs LIVE (Priority: P3)

- [ ] T057 [US10] LIVE-test the Constitution against `llm_catalog` — bump the constitution pin from its stale revision, prove the read-back equals the intended revision (§11.4.200), run `update via curl`, and repeat per released version until a run reports zero issues. **Refs** FR-045 (**DEFERRED** to mission P7 by ordering). **Accept** a captured run with the pin read from the target and a zero-issue verdict, or the honest blocker. **Verify** the deployed revision is read from the target, not from the plan.

---

## Phase 13: Release & Delivery

- [ ] T058 [REL] Full suite on the candidate — §11.4.40 complete retest on the clean baseline, with §12.6/§12.9/§12.12 floors measured **before** the heavy work begins. **Refs** SC-001…SC-012 (the aggregate). **Accept** the suite's own verdict file on the candidate fingerprint; a refusal from a host-safety floor is recorded, never bypassed.
- [ ] T059 [REL] Promote one artifact and deliver — §11.4.264 build once, §2.1/§11.4.299 push to every upstream with per-upstream `git ls-remote` read-back, submodule-first ordering where applicable. **Refs** SC-006. **Accept** every declared upstream reports `CURRENT`/containing, or `MIRROR-LAG`/`UNREACHABLE` is reported with its exact text; the delivery is not called complete while any leg lags.
- [ ] T060 [REL] Re-check traceability and regenerate the P3 summary — assert 40/40 P1 `unfinished` rows map to an FR and a task or a named deferral; assert every FR is cited by ≥1 task; assert every deferral's unblock condition is still accurate; bump `docs/mission/v74/P3_speckit_lifecycle.md`. **Refs** SC-002, SC-012. **Accept** the automated check prints 40/40, 45/45 FRs cited, and the deferral table matches `spec.md` §Deferrals exactly.

---

## Dependencies & Execution Order

### Phase dependencies

- **Setup (T001–T004)** → nothing before it; everything measures against it.
- **Foundational (T005–T009)** → blocks all user stories. T005 before T006 (the gate must exist to be wired).
- **US1 (T010–T016)** → needs Foundational. T013 after T010–T012 (same ratchet file). T014/T015/T016 are independent of the batch order.
- **US2 (T017–T023)** → needs Foundational only; runs parallel with US1. T023 after T020–T022.
- **US3 (T024–T026)** → needs Foundational only; parallel with US1/US2.
- **US4 (T027–T030)** → **after US1** (merged work must be custody-backed). T029 before T030 (chained).
- **US5 (T031–T037)** → Foundational only; seven mutually parallel tasks, T037 last (it documents whatever T031–T036 registered).
- **US6 (T038–T043)** → Foundational only; T038 and T043 are the two seams other lanes use, so they land first within the lane.
- **US7 (T044–T050)** → Foundational; T044 (release gate) informs T059.
- **US8 (T051–T054)** → Foundational; T051 before T052 (same Jev path).
- **US9 (T055–T056)** → repairs may start immediately; the re-run needs Phase G's gates.
- **US10 (T057)** → after T059 (release) — mission ordering.
- **REL (T058–T060)** → last; T060 after T059 so the traceability reflects delivered state.

### Parallel opportunities

- Setup: T002/T003/T004 in parallel after T001.
- Foundational: T007/T008 in parallel once T005 lands.
- US1 batches T010/T011/T012 in parallel (disjoint id sets, disjoint guard files); T013 must wait.
- US1 ‖ US2 ‖ US3 — different paths, no shared file.
- US5's T031–T036 all in parallel (one registry row + one generated file each).
- US6's T039/T040/T041/T042 in parallel; T038 and T043 before them.
- US7's T045–T049 in parallel (five distinct script roots).
- US8's T052/T053/T054 in parallel after T051.

## Implementation Strategy

### MVP first (US1 only)

1. Phase 1 Setup → 2. Phase 2 Foundational → 3. Phase 3 US1 batches.
4. **Stop and validate**: the custody sweep green on a strict subset of the baseline, with SC-001 captured. That alone converts "done" from a claim into something checkable, which is the whole point of the mission's P3.

### Incremental delivery

2. US2 + US3 in parallel with US1's later batches → corpus integrity and mechanical intake.
3. US4 → merge the PR backlog behind the custody chain.
4. Phase G lanes (US5–US8) + US9 → the surface work, four lanes at once.
5. US10 after release → the mission's own exit test.
6. REL → one artifact, every upstream, traceability closed.

### Notes for whoever executes this

- Every script task ships its §11.4.18 in-source block **and** `docs/scripts/<name>.md`.
- Every gate task ships its paired §1.1 mutation and proves the mutation RED first (§11.4.115(F) — a guard never observed failing mints no verdicts).
- Deletion-capable scripts route through `safe_rm_rf` (§11.4.287); a test never touches the operator's real trees.
- A task that finds its premise false (as T020's §12.9 check may) closes the requirement with the measurement instead of building an unnecessary artefact — and says so.
- Nothing here authorises a waiver, a skip or a force-push.
