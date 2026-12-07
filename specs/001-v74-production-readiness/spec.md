# Feature Specification: v74 Production-Readiness — the unfinished operator requirements, organised for execution

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T01:22:19Z |
| Status | active |

## Table of contents

- [User Scenarios & Testing *(mandatory)*](#user-scenarios-testing-mandatory)
  - [User Story 1 - A completion claim is provable, not asserted (Priority: P1)](#user-story-1---a-completion-claim-is-provable-not-asserted-priority-p1)
  - [User Story 2 - The governance corpus says what it means and means one thing (Priority: P1)](#user-story-2---the-governance-corpus-says-what-it-means-and-means-one-thing-priority-p1)
  - [User Story 3 - No operator requirement is lost, and no issue state is stale (Priority: P1)](#user-story-3---no-operator-requirement-is-lost-and-no-issue-state-is-stale-priority-p1)
  - [User Story 4 - Every pull request is reviewed and merged (Priority: P2)](#user-story-4---every-pull-request-is-reviewed-and-merged-priority-p2)
  - [User Story 5 - The command surface exists out of the box (Priority: P2)](#user-story-5---the-command-surface-exists-out-of-the-box-priority-p2)
  - [User Story 6 - Concurrency and loops are bounded, observable and self-terminating (Priority: P2)](#user-story-6---concurrency-and-loops-are-bounded-observable-and-self-terminating-priority-p2)
  - [User Story 7 - Release machinery produces evidence, not intention (Priority: P2)](#user-story-7---release-machinery-produces-evidence-not-intention-priority-p2)
  - [User Story 8 - Domain closures: Jev, CodeGraph/Lumen, HelixQA, test types (Priority: P3)](#user-story-8---domain-closures-jev-codegraphlumen-helixqa-test-types-priority-p3)
  - [User Story 9 - Documentation obligations carry a verdict, never a silence (Priority: P3)](#user-story-9---documentation-obligations-carry-a-verdict-never-a-silence-priority-p3)
  - [User Story 10 - The mission's own exit test runs LIVE (Priority: P3)](#user-story-10---the-missions-own-exit-test-runs-live-priority-p3)
  - [Edge Cases](#edge-cases)
- [Requirements *(mandatory)*](#requirements-mandatory)
  - [Functional Requirements](#functional-requirements)
  - [Deferrals *(explicit — a deferral is never a silent drop)*](#deferrals-explicit-a-deferral-is-never-a-silent-drop)
  - [Key Entities](#key-entities)
- [Success Criteria *(mandatory)*](#success-criteria-mandatory)
  - [Measurable Outcomes](#measurable-outcomes)
- [Assumptions](#assumptions)

**Feature Branch**: `001-v74-production-readiness` (identifier only — per §11.4.288 the work lands on `main`)

**Created**: 2026-12-06

**Status**: Draft — awaiting the §11.4.209 independent review before execution begins

**Input**: The v74 mission's own measured findings: `docs/mission/v74/P1_prompt_archaeology.md` (82 recovered operator requirements), `P1_items_census.md` (616 items), `P2_anchor_enforcement_gap.md` (272 anchors), `P2_danger_zones.md`, `P2_test_type_coverage.md`, `P5_doc_materials_audit.md` (19 obligations), and the delivered P4 phase reports. Indexed in `research.md`.

**Scope rule.** This feature specifies **only work the sources measure as not done or not proven**. Work already delivered and verified by the P4 phase reports is cited as evidence, never re-specified. Every requirement below carries `Source:` naming the P1 archaeology row (by its numeric id) or the P2/P4/P5 document section it came from — nothing in this specification was invented.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - A completion claim is provable, not asserted (Priority: P1)

An operator (or a successor agent) opens any item marked done or ready and can reach, without asking anyone, the registered guard that protects it, the RED/GREEN verdict pair that proved it, and the evidence of the class that item's layer requires. Where that chain cannot exist yet, the gap is a counted, shrinking, per-item deferral — not a silence.

**Why this priority**: `P1_items_census.md` measured **65 of 65** done-claiming items with no registered guard and no `guard_registry`/`verdicts` store. `P4_guard_custody.md` then built the chain and admitted a 65-id ratchet baseline. What remains is populating it item by item and closing the review debt. Until this holds, every other "done" in the project is a claim, so no other story's completion can be trusted.

**Independent Test**: run `bash scripts/gates/cm_status_custody_sweep.sh` — it must exit 0 on a strict subset of `config/custody_ratchet.tsv`, and the count of ratcheted (still-unguarded) ids must be measurably lower than the baseline of the previous delivery.

**Acceptance Scenarios**:

1. **Given** a done-claiming item with no `guard_registry` row, **When** the custody sweep runs, **Then** it reports `L2-NO-GUARD` and the item must be in the shrink-only ratchet, or the sweep FAILs.
2. **Given** an item whose verdict pair exists, **When** the pair's GREEN iterations are below the declared floor, **Then** the sweep reports `L4-GREEN-ITERATIONS-BELOW-FLOOR` and the item is not proven.
3. **Given** a gate name registered only under `OWED-GATE-191` or `OWED-GATE-192`, **When** per-gate custody is asserted, **Then** the row is reported as nominal custody until it carries its own tracked id or an explicit grouped-deferral reason.

---

### User Story 2 - The governance corpus says what it means and means one thing (Priority: P1)

An agent reading `Constitution.md` and its mirrors finds one anchor per number, one heading per rule, no rule cited that does not exist, and no request row whose "proper form" is undefined.

**Why this priority**: the corpus is the enforcement substrate; a duplicate number or a citation to a non-existent clause produces phantom enforcement. `P2_anchor_enforcement_gap.md` recorded the lineage of both defects; three of the six US2 rows are re-measured in `research.md` §3 and have moved.

**Independent Test**: `grep -c '^### §11\.4\.30[0-9]' Constitution.md` shows exactly one heading per number; the anchor-block-integrity gate (`§11.4.227(B)`) passes; every `§12.9`-class citation resolves to a heading.

**Acceptance Scenarios**:

1. **Given** the three governance files, **When** anchor-block integrity runs, **Then** zero duplicate blocks and zero mid-body carrier miscounts are reported.
2. **Given** CON-615's claim that §12.9 has no heading, **When** the corpus is measured at the delivery commit, **Then** either the heading exists at a cited `path:line` and the item closes with that locator, or it does not and the rule is authored in `Constitution.md` plus both mirrors.
3. **Given** an open pull request that mints an anchor number already taken, **When** it is triaged, **Then** it is closed or rebased to the free number with the resolution recorded in `Constitution.md`.

---

### User Story 3 - No operator requirement is lost, and no issue state is stale (Priority: P1)

Every prompt the operator issues is captured mechanically at intake and appears as a tracked item; the GitHub Issues that mirror this project's items stay in sync by a declared, read-back-verified mechanism.

**Why this priority**: §11.4.210 promotes the capture hook from optional to mandatory; `P1_prompt_archaeology.md` row 073 records the operator's verbatim requirement and notes the hook is **not wired** (CON-645). Without capture, this very specification is the second-best artefact.

**Independent Test**: submit a prompt through the live hook path and confirm a new row appears in `docs/requests/history.md` with track/alias fields, without any manual step; then run the issues-mirror verifier and confirm its three-valued exit code.

**Acceptance Scenarios**:

1. **Given** a session prompt, **When** it is submitted, **Then** `docs/requests/history.md` gains a newest-first row mechanically (hook), not by an agent remembering.
2. **Given** the mirror mechanism declared for one upstream, **When** the verifier cannot read a leg, **Then** that leg reports UNCONFIRMED (never "synced").
3. **Given** the token-impact requirement (row 068), **When** the decision layer's BEFORE/AFTER harness has not produced a measured pair, **Then** the item stays open and says `UNCONFIRMED` rather than reporting an improvement.

---

### User Story 4 - Every pull request is reviewed and merged (Priority: P2)

Open PRs 48/49/50 are reviewed, polished and either merged to `main` or closed with a recorded reason; no PR is left open across a production release.

**Why this priority**: three separate operator requirements (rows 007, 077, 079) and CON-624 all converge on the same three open PRs. It is P2 not P1 because the custody chain (US1) is what makes the merged result trustworthy.

**Independent Test**: `gh pr list --repo <declared repo> --state open` returns empty or every remaining PR carries a recorded reason; `git log <upstream>/main` contains the merge commits.

**Acceptance Scenarios**:

1. **Given** an open PR at the delivery commit, **When** the delivery completes, **Then** it is merged or closed with a recorded reason, and the state was read back from the platform, not assumed.
2. **Given** the org-wide `gh pr create` failure recorded in `docs/jev/WORK_LOG.md:56`, **When** triage runs, **Then** the failure is reported as BLOCKED with its exact text, never bypassed with a direct push.

---

### User Story 5 - The command surface exists out of the box (Priority: P2)

Six commands the operator asked for by name — `/deblock`, `/solo`, `/continue`, `/check_progress`, `/create_command`, `/report_issue` (`/issue`) — plus help and autocompletion, are available in a fresh clone with no per-project code change.

**Why this priority**: seven separate requirements (rows 019–025), all `Queued`. The action registry (`actions/registry.yaml`, 23 registered actions, `schema_version: 1`) is the declared single source of truth, so adding a command is adding data plus generated output.

**Independent Test**: in a clean clone, invoke each command's slash form and its `::` form; both must expand and execute identically; `<cmd> --help` must print usage generated from the registry.

**Acceptance Scenarios**:

1. **Given** a registered action row, **When** the generator runs, **Then** the per-agent command file is emitted and byte-stable on re-run (idempotent).
2. **Given** a command whose prerequisite engine does not exist, **When** it is invoked, **Then** it refuses with a reason naming the missing engine — it never silently succeeds.
3. **Given** a user typing a command prefix, **When** autocompletion is installed, **Then** every registered action is offered.

---

### User Story 6 - Concurrency and loops are bounded, observable and self-terminating (Priority: P2)

Agent concurrency obeys three declared caps (max 40 / default 25 / min 12); a root-level event-driven heartbeat exists; an endless loop is detected and terminated by a constitutional mechanism; a dispatch without `class=` is refused.

**Why this priority**: six requirements (rows 018, 026, 027, 035, 037, 038) that all protect host safety and token budget once US1–US4 start fanning out. `§12.6`/`§12.12` bound resources; these rows make the *agents* bound too.

**Independent Test**: dispatch an agent without `class=` and confirm refusal; run a deliberately looping harness and confirm the detector stops it and records the stop; read the heartbeat surface and confirm it is event-driven (not a poll of a static file).

**Acceptance Scenarios**:

1. **Given** a dispatch call with no `class=`, **When** `dispatch_stamp.sh` runs, **Then** it exits non-zero with a usage message.
2. **Given** 41 concurrent agents requested with a cap of 40, **When** the cap engine runs, **Then** it refuses the 41st and names the cap.
3. **Given** a repeated identical (command, output) pair beyond the declared bound, **When** the loop detector runs, **Then** the loop is terminated and a tracked item records it.

---

### User Story 7 - Release machinery produces evidence, not intention (Priority: P2)

The release gate considers the union of recent releases; a machine-written release-progress document is generated at the repo root; PR/Issue events from every forge are watched in real time; a deployment converges in 2–3 days; release and debug build trees are separate; the model-name label switch defaults to OFF; a new setup prompt exists.

**Why this priority**: seven requirements (rows 028–029, 032–034, 036, 039). Rows 028, 029 and 030 were marked `Implemented` by the tracker with **no artefact path** — under the archaeology's evidence rule they stay `unfinished` until an artefact exists, which is itself the finding this story fixes.

**Independent Test**: for each of the seven, a named artefact path exists and a command reproduces its output; a tracker row saying "Implemented" without such a path keeps the item open.

**Acceptance Scenarios**:

1. **Given** a gate that reasons over "the union of recent releases", **When** a release is attempted, **Then** the gate's input set is enumerated and recorded, not implied.
2. **Given** the release-progress generator, **When** it runs, **Then** it writes a root-level document carrying the §11.4.44 revision header.
3. **Given** the label switch, **When** a fresh clone runs the labeler, **Then** the model-name field is disabled by default (`false`) and the legacy 3-field label is emitted.

---

### User Story 8 - Domain closures: Jev, CodeGraph/Lumen, HelixQA, test types (Priority: P3)

The Jev J-02 gate classification, the `decisions.jsonl` rotation and ambient-variable hazard, the test-type coverage gaps, and the Jev-calibration / CodeGraph-Lumen / HelixQA residual lists each reach a terminal state with evidence or an explicit reason.

**Why this priority**: P3 — this is the last set of known-open domain work; it depends on US1's evidence discipline to be provable.

**Independent Test**: each of the four source lists (`P2_test_type_coverage.md` §4, `P4_jev_calibration.md` §203, `P4_codegraph_lumen_efficiency.md` §follow-ups, `P4_helixqa_gap.md` §7) has zero rows in an open state that is not either `fixed-with-evidence` or `SKIP-with-reason`.

**Acceptance Scenarios**:

1. **Given** a test type with zero coverage, **When** the coverage table is regenerated, **Then** the type carries either a passing run or a §11.4.3 SKIP reason code.
2. **Given** `decisions.jsonl` growth, **When** the rotation cap is applied, **Then** the file is capped and the rotation is recorded once per rotation.
3. **Given** ambient `JEV_MODEL`/`JEV_CA_FILE` set, **When** the Jev status runs, **Then** the ambient value is reported as a hazard rather than silently honoured.

---

### User Story 9 - Documentation obligations carry a verdict, never a silence (Priority: P3)

All 19 obligations in `P5_doc_materials_audit.md` end with a real verdict: the 7 NOT-RUN become run or SKIP-with-reason, the 2 FAIL become PASS or tracked-open, and the 3 PASS-VACUOUS acquire assertions that can fail.

**Why this priority**: a vacuous PASS is worse than a FAIL because it hides. §11.4.201 forbids both directions.

**Independent Test**: re-run the P5 instrument; the verdict distribution contains no `NOT-RUN` without a reason code and no `PASS-VACUOUS`.

**Acceptance Scenarios**:

1. **Given** a deferred gate (`OWED-GATE-192` class), **When** the obligation is reported, **Then** the row says NOT-RUN with that deferral id — never PASS.
2. **Given** a PASS-VACUOUS row, **When** it is repaired, **Then** a mutation of the asserted condition makes the check FAIL (§1.1).

---

### User Story 10 - The mission's own exit test runs LIVE (Priority: P3)

The Constitution is tested LIVE against the real `llm_catalog` project through `update via curl`, repeating on each released version, until the run reports zero issues.

**Why this priority**: this is the mission's definition of done (`MISSION.md` P7) and cannot precede the release. Deferred by ordering, not by choice.

**Independent Test**: a captured run against `llm_catalog` at a pinned constitution revision reports zero issues, with the pin recorded from the target.

**Acceptance Scenarios**:

1. **Given** `llm_catalog` pinned at revision X while the submodule worktree sits at Y, **When** integration is tested, **Then** the pin is bumped first and the read-back proves the deployed revision equals the intended one.
2. **Given** a release tag, **When** the LIVE run is repeated, **Then** each new version's run is a separate record.

---

### Edge Cases

- **A requirement whose "done" artefact exists but is untraceable to the item** (rows 028/029/030): the requirement is not closed by the tracker's word; either the artefact is produced/found and cited, or the item stays open with the search recorded.
- **An operator-owned decision inside a spec requirement** (rows 042, 048): the requirement remains specified, its *execution* is marked DEFERRED with the blocking decision named and an unblock condition, so it can never look abandoned.
- **A requirement already satisfied at the current HEAD** (row 031 measured here): closes with the `path:line` locator plus the measurement command — a stale "unfinished" is not carried forward as if true.
- **Two requirements sharing one artefact** (rows 007/077/079 → PRs 48/49/50): one closure may satisfy several FRs; the mapping must still name each FR, and the closure evidence must show each.
- **A gate that would land RED** (`P4_silent_debt_anchors.md` reclassified three such candidates): authoring a gate that fails on arrival is not progress; it becomes a per-anchor deferral with its measurement.
- **Host-safety refusal during any task** (§12.6/§12.9/§12.12): the task stops and records the refusal; it never widens limits to proceed.
- **A bridge check that cannot ever pass** (check 1, DROPPED): remains dropped with its reason; it is not re-labelled PASS.

## Requirements *(mandatory)*

Every requirement is one requirement from the measured corpus. `Source:` is mandatory and cites either a P1 archaeology row id or a document section. FR numbering is sequential in user-story order; the cross-reference table in `docs/mission/v74/P3_speckit_lifecycle.md` maps each P1 id → FR id → task ids.

### Functional Requirements

#### US1 — Verifiable completion & custody

- **FR-001**: Every anchor in the §11.4.239–§11.4.262 band MUST resolve to a named executable enforcement seam **or** a per-anchor registered deferral with a measured blocker; an anchor resolving to neither is reported. `Source: P1 row 043 (CON-627 "mechanically enforce §11.4.239–§11.4.262")`.
- **FR-002**: Every row the mission backlog itself marks `UNCONFIRMED` MUST be re-measured and given one of `confirmed` / `refuted` / `deferred-with-blocker`, each with control-needled evidence (§11.4.201(7)(b), §11.4.273). `Source: P1 row 044 (CON-628)`.
- **FR-003**: Each of the landings whose §11.4.209 independent review never ran MUST receive that review, or a recorded §11.4.276(E)(3) escalation naming the operator decision it waits on. `Source: P1 row 056 (`docs/CONTINUATION.md:114`, 12 `REVIEW-OWED` landings; re-measured count in research.md §3)`.
- **FR-004**: The 403 deferral rows keyed to `OWED-GATE-191` (137) and `OWED-GATE-192` (266) MUST acquire per-gate custody — each gate its own tracked id, or an explicitly grouped deferral carrying a written reason and a countable scope. `Source: P2_anchor_enforcement_gap.md §"The two numbers that matter" #2; counts re-measured in research.md §3`.

#### US2 — Governance corpus integrity

- **FR-005**: CON-600's "proper form" MUST be made checkable — the requirement is restated as a mechanical predicate over `docs/requests/constitution_requests.md` and the item closes on the predicate passing, or the operator's own definition is recorded and the predicate implements it. `Source: P1 row 016 (CON-600)`.
- **FR-006**: The "toolkit aliases as one system + Kimi Code + llmctl" requirement MUST have a citable artefact path (found or built); the tracker's `Implemented` word alone does not close it. `Source: P1 row 030 (CON-614) — tracker `Implemented`, no artefact`.
- **FR-007**: CON-615's claim that §12.9 is cited without a heading MUST be resolved by measurement: if the heading exists, the item closes citing `path:line`; if not, the rule is authored in `Constitution.md` **and** both mirrors in the same change. Measured at `44d49e65`: heading present at `Constitution.md:10329`. `Source: P1 row 031 (CON-615); re-measured in research.md §3`.
- **FR-008**: The double-claimed anchor number MUST end with exactly one heading per number and the two competing pull requests closed or rebased with the resolution recorded in the corpus numbering note. Measured at `44d49e65`: headings unique; the PRs remain open. `Source: P1 row 040 (CON-624, PRs 48/49)`.
- **FR-009**: The §11.4.140 prefix-chain amendment (clauses H–K) MUST be authored, mirrored in lockstep, and covered by its propagation gate. `Source: P1 row 041 (CON-625)`.
- **FR-010**: Anchor-by-anchor operator rulings on §11.4.290 / §11.4.292 / §11.4.288 / §11.4.156 MUST be obtained; this FR's **execution is DEFERRED** — see Deferrals. `Source: P1 row 042 (CON-626 "needs the operator")`.

#### US3 — Zero-loss intake & issue truth

- **FR-011**: The §11.4.210 operator-request auto-capture hook MUST be wired in the live hook path and verified by submitting a prompt and reading the resulting ledger row — not by asserting the hook file exists. `Source: P1 row 073 (CON-645)`.
- **FR-012**: The workable-items→Issues mirror (§11.4.300) MUST be declared, enabled for this project's upstreams and recursive scope, and verified by read-back; an unverified leg reports UNCONFIRMED. `Source: P1 row 017 (CON-601)`.
- **FR-013**: The decision layer's token/throughput impact MUST be measured through the §11.4.283 BEFORE/AFTER harness and recorded as a measured pair, or recorded as `UNCONFIRMED` with the missing arm named. `Source: P1 row 068 (verbatim operator requirement; `docs/jev/MASTER_TODO.md:33` "BEFORE arm UNCONFIRMED")`.

#### US4 — PR & merge delivery

- **FR-014**: Every pull request open at delivery time MUST be merged as PROVISIONAL with its findings filed, or closed with a recorded reason. `Source: P1 row 007`.
- **FR-015**: The unmerged PRs the operator observed MUST each be reviewed and merged where possible, with the platform read back. `Source: P1 row 077`.
- **FR-016**: Every PR created or already open MUST be fully reviewed, polished and merged to `main` before a production release. `Source: P1 row 079`.
- **FR-017**: The J-09 independent Opus-`xhigh` review of the hotfix MUST complete; **execution DEFERRED** on operator decision D8 (§11.4.276(E)(3)). `Source: P1 row 048`.
- **FR-018**: The J-11/J-10 bundle → hotfix PR → merge → PROVISIONAL pre-release → push to all upstreams MUST complete; **execution DEFERRED**, chained on FR-017. `Source: P1 row 049`.

#### US5 — Command surface

- **FR-019**: `/deblock` MUST be available out of the box (registry row + generated per-agent command + help). `Source: P1 row 019 (CON-603)`.
- **FR-020**: `/solo` MUST be available out of the box. `Source: P1 row 020 (CON-604)`.
- **FR-021**: `/continue` MUST be available out of the box and MUST respawn dead agents with no work lost. `Source: P1 row 021 (CON-605)`.
- **FR-022**: `/check_progress` MUST be available out of the box and MUST fan out further subagents when progress is stalled. `Source: P1 row 022 (CON-606)`.
- **FR-023**: `/create_command` (command factory) MUST be available out of the box. `Source: P1 row 023 (CON-607)`.
- **FR-024**: `/report_issue` (alias `/issue`) MUST be available out of the box and MUST create a workable item through the existing engine. `Source: P1 row 024 (CON-608 "engine exists, command does not")`.
- **FR-025**: Every registered command MUST have `--help`, autocompletion, and documentation generated into the constitution. `Source: P1 row 025 (CON-609)`.

#### US6 — Agent concurrency & loop safety

- **FR-026**: Agent concurrency MUST be governed by three declared sets with `max == 40`, `default == 25`, `min == 12`, enforced by a cap engine that refuses beyond `max`. `Source: P1 row 018 (CON-602 "no cap engine on main")`.
- **FR-027**: A root-level, **event-driven** heartbeat mechanism MUST exist (not a file polled by hand). `Source: P1 row 026 (CON-610)`.
- **FR-028**: Endless-loop detection MUST be constitutional, with a declared bound and a recorded termination. `Source: P1 row 027 (CON-611)`.
- **FR-029**: Session chunking, lane cap, handoff watchdog and context clearing MUST exist as one mechanism with declared thresholds. `Source: P1 row 035 (CON-619)`.
- **FR-030**: Lane tool exclusion MUST be implemented and the token reduction it promises MUST be measured (down, not asserted). `Source: P1 row 037 (CON-621)`.
- **FR-031**: `dispatch_stamp.sh` MUST refuse a dispatch that omits `class=`. `Source: P1 row 038 (CON-622)`.

#### US7 — Release machinery

- **FR-032**: Deployment convergence of 2–3 days MUST be backed by a citable artefact (the tracker's `Implemented` has no path today). `Source: P1 row 028 (CON-612)`.
- **FR-033**: A real-time PR/Issue event watch across every forge MUST exist as a citable artefact. `Source: P1 row 029 (CON-613)`.
- **FR-034**: The release gate MUST evaluate against the enumerated union of recent releases. `Source: P1 row 032 (CON-616)`.
- **FR-035**: A root-level release-progress document generator MUST exist and emit a §11.4.44-compliant document. `Source: P1 row 033 (CON-617)`.
- **FR-036**: The model-name label switch MUST default to OFF (`false`), verified by a fresh-clone labeler run. `Source: P1 row 034 (CON-618; switch shipped default-OFF in `0bde982a`, item still open)`.
- **FR-037**: A new version of the setup prompt MUST be authored. `Source: P1 row 036 (CON-620)`.
- **FR-038**: Release and debug build trees MUST be split. `Source: P1 row 039 (CON-623)`.

#### US8 — Domain closure

- **FR-039**: The Jev J-02 gate MUST classify 402/429/5xx/auth responses and cascade with per-endpoint cooldown. `Source: P1 row 045 (`docs/jev/MASTER_TODO.md:28`)`.
- **FR-040**: `decisions.jsonl` MUST be rotated/capped, and ambient `JEV_MODEL`/`JEV_CA_FILE` MUST be reported as a hazard. `Source: P1 row 050 (`docs/jev/MASTER_TODO.md:38`)`.
- **FR-041**: Every test type the project declares must either run with a captured verdict or carry a §11.4.3 SKIP reason code; no type may sit in an unstated state. `Source: P2_test_type_coverage.md §1 table + §3`.
- **FR-042**: The residual lists of `P4_jev_calibration.md` (enforce-mode blockers), `P4_codegraph_lumen_efficiency.md` (follow-ups) and `P4_helixqa_gap.md` §7 (owed) MUST each reach `fixed-with-evidence` or `SKIP-with-reason`. `Source: the three P4 reports' owed-work sections`.

#### US9 — Documentation evidence obligations

- **FR-043**: Of the 19 obligations in `P5_doc_materials_audit.md` §2, the 7 `NOT-RUN` MUST become run-with-verdict or SKIP-with-reason, and the 2 `FAIL` MUST become PASS or a tracked-open item. `Source: P5 §2 (measured PASS 7 / PASS-VACUOUS 3 / FAIL 2 / NOT-RUN 7)`.
- **FR-044**: The 3 `PASS-VACUOUS` obligations MUST acquire assertions that FAIL when mutated (§1.1). `Source: P5 §2 rows 9–11`.

#### US10 — Mission completion LIVE

- **FR-045**: The Constitution MUST be LIVE-tested against the real `llm_catalog` through `update via curl`, repeated per released version, until a run reports zero issues; **execution DEFERRED** to mission phase P7 (see Deferrals). `Source: P1 row 075`.

### Deferrals *(explicit — a deferral is never a silent drop)*

| FR | Deferred because | Unblock condition | Carried by |
| --- | --- | --- | --- |
| FR-010 | Operator-owned decision (§11.4.21 / §11.4.66): anchor-by-anchor rulings on §11.4.290/.292/.288/.156 cannot be made by an agent | The operator answers the ruling packet | T019 (packet), then a follow-on item |
| FR-017 | Blocked on operator decision **D8** recorded as pending in `docs/jev/DECISIONS.md:16`; the review stopped at `R_max` 5 under §11.4.276(E)(3) | D8 decided | T029 (escalation packet) |
| FR-018 | Chained on FR-017 (its PR cannot be reviewed before J-09 completes) | FR-017 unblocked | T030 |
| FR-045 | Mission ordering: `MISSION.md` P7 follows P6 (release). The `llm_catalog` pin was also measured stale | v74 release tagged and pin bumped | T057 |
| FR-013 (live arm only) | The BEFORE arm needs a reachable decision endpoint; `P4_jev_calibration.md` measured zero calibratable types | A validated decision endpoint exists | T026 records the honest `UNCONFIRMED` today |
| FR-003 (substrate only) | Reviews need the Opus-`xhigh` substrate; a genuine unavailability requires the recorded Sonnet fallback per §11.4.209(A) | Opus reachable, or the fallback fact recorded | T012 |

### Key Entities

- **Requirement (P1 row)**: a recovered operator requirement with a numeric id, verbatim text, `path:line` source, date and evidence-based status (`done`/`partial`/`unfinished`/`unknown`).
- **Workable item**: a row in `docs/workable_items.db` with a `CON-NNN` stable id (§11.4.54), a Type (§11.4.16), a Status (§11.4.15) and a custody chain (§11.4.146(D3)).
- **Guard registration**: a `guard_registry` row keyed by the item's exact stable id, naming an executable guard.
- **Verdict pair**: a RED-then-GREEN pair written by the harness, bound to two distinct artifact fingerprints, with iteration count and class-matched evidence files.
- **Deferral row**: a `scripts/gates/gate_ledger_deferrals.tsv` row naming a gate, its tracked id and its reason.
- **Custody ratchet**: `config/custody_ratchet.tsv`, a shrink-only set of ids admitted at the one-time baseline.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: The ratcheted (unguarded) done-claiming set is a **strict subset** of the previous delivery's baseline and `cm_status_custody_sweep.sh` exits 0 — measured by comparing `config/custody_ratchet.tsv` line counts across deliveries.
- **SC-002**: **0** of the 40 `unfinished` P1 requirements is left without a spec requirement and a task or a named deferral — checkable by the traceability table (40 rows) versus `tasks.md` FR citations.
- **SC-003**: **0** requirements keyed only to `OWED-GATE-191`/`OWED-GATE-192` remain after FR-004; the two counts (137/266 at `44d49e65`) fall to their grouped-deferral residue and the fall is recorded.
- **SC-004**: `grep -c '^### §11\.4\.[0-9]*'` per anchor number is exactly 1 across `Constitution.md` (no duplicate anchor numbers), and the anchor-block-integrity gate passes.
- **SC-005**: A prompt submitted through the live hook produces a `docs/requests/history.md` row with no manual step — demonstrated by a captured before/after pair.
- **SC-006**: `gh pr list --state open` for the declared repo returns empty at delivery, or every remaining PR carries a recorded reason.
- **SC-007**: Each of the six commands resolves in both its slash and `::` forms in a clean clone, and `--help` output is registry-derived.
- **SC-008**: A dispatch without `class=` is refused with a non-zero exit (captured), and a deliberately looping harness is terminated and recorded.
- **SC-009**: Each of the seven US7 requirements has an artefact path that reproduces its output in one command; the three "Implemented-with-no-path" items close only with such a path.
- **SC-010**: The P5 instrument re-run reports **0** `NOT-RUN`-without-reason and **0** `PASS-VACUOUS` rows, with the verdict distribution captured.
- **SC-011**: `bash scripts/extensions/validate_bridge.sh` score is recorded as-is each delivery (4/7 at `44d49e65`); no delivery claims a higher score without the run's own output line.
- **SC-012**: Every PASS in this feature cites a §11.4.262 machine-created artefact (path + sha256), and no PASS is reported in a class below its requirement's floor (§11.4.226).

## Assumptions

- The custody chain built by `P4_guard_custody.md` (`scripts/custody/`, `docs/custody.db`, `config/custody_ratchet.tsv`, gate wired at `config/constitution_rules_sweep.tsv:38`) is the mechanism of record; this feature populates it rather than building a second one (§11.4.227 extend-don't-restate).
- The 19 silent-debt anchors are **already closed** by `P4_silent_debt_anchors.md` (8 mapped, 1 implemented, 10 deferred with their own ids); no requirement here re-opens them.
- §11.4.44 headers, §11.4.18 script guides and the 40 danger-zone sites were repaired by the P4 phase reports; the FRs here target what those reports list as *remaining*.
- The bridge's authoring half is live (checks 2–5 PASS), so the installed `.specify/templates/` define the artefact format. Its execution-driving half is absent (checks 6–8 FAIL) — hand-authoring is therefore the honest method, not a shortcut.
- The action registry (`actions/registry.yaml`) is the single source of truth for commands; adding a command is a data row plus generated output, never a code fork.
- Work lands on `main` (§11.4.288); the `001-` branch name in this document is a SpecKit identifier only.
- `superb`, the `:8443` gateway and the llama.cpp `rpc-server` remain external blockers; no requirement in this feature depends on them, and none is re-labelled.
