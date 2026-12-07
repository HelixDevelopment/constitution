# Feature Specification: Mission v77 — decidable delivery efficiency and open-backlog closure

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T13:45:00Z |
| Status | active |
| Feature number | `002` (minted by `create-new-feature.sh`, `FEATURE_NUM=002`) |
| Feature directory | `specs/002-v77-efficiency-closure/` (`.specify/feature.json` pins it) |
| Branch | `002-v77-efficiency-closure` is the SpecKit **label only**; no git branch was created and none will be — work lands on `main` per §11.4.288 |
| Input | Mission v77 brief: make delivery efficiency decidable and close the open backlog |

## Table of contents

- [1. Why this feature exists — the measured problem](#1-why-this-feature-exists--the-measured-problem)
- [2. Measured starting point](#2-measured-starting-point)
- [3. User Scenarios & Testing](#3-user-scenarios--testing-mandatory)
  - [User Story 1 — Every commit advances a tracked item (Priority: P1)](#user-story-1---every-commit-advances-a-tracked-item-priority-p1)
  - [User Story 2 — The open backlog is a ranked, decidable queue (Priority: P2)](#user-story-2---the-open-backlog-is-a-ranked-decidable-queue-priority-p2)
  - [User Story 3 — Generated artefacts leave the agent's hands (Priority: P3)](#user-story-3---generated-artefacts-leave-the-agents-hands-priority-p3)
  - [User Story 4 — A defect is diagnosed once (Priority: P4)](#user-story-4---a-defect-is-diagnosed-once-priority-p4)
  - [User Story 5 — Gate deferrals burn down to zero (Priority: P5)](#user-story-5---gate-deferrals-burn-down-to-zero-priority-p5)
- [4. Edge Cases](#edge-cases)
- [5. Open Questions](#open-questions)
- [6. Requirements](#requirements-mandatory)
- [7. Key Entities](#key-entities)
- [8. Success Criteria](#success-criteria-mandatory)
- [9. Assumptions](#assumptions)
- [10. Honest boundary](#honest-boundary-1146)
- [11. Brainstorm Log](#brainstorm-log)

## 1. Why this feature exists — the measured problem

Mission v77's efficiency audit (`docs/findings/efficiency_audit_v77.md`, §1–§2, measured over a 20-hour window) found that work was happening and delivery was not:

| Metric | Measured |
| --- | --- |
| Commits | 85 |
| Of which `fix(...)` | 39 (46 %) |
| Workable items closed | **0** |
| Open items before → after | 546 → 546 |
| Commits stranded off every upstream (found, then pushed) | 104 |

Rework was concentrated in derivatives, not logic: six of the eight most-churned files were build derivatives (`docs/custody.db` 14 commits, `config/constitution_rules_sweep.tsv` 13, `config/full_suite_manifest.tsv` 10, `README.md` 10, `scripts/gates/gate_mutation_class_coverage.tsv` 9), each regenerated and re-committed independently by a different agent run.

The audit's §3 root-cause table names four mechanisms, and its §5 converts the operator's target ("100 % efficiency") into four **decidable** conditions, because "an undefined target cannot be reached":

1. Every commit advances a tracked item (no commit without an item reference).
2. Every completed task closes or advances its item in the **same** commit.
3. No generated artefact is committed outside the sync wrapper.
4. No defect is diagnosed twice (a diagnosis lands as a gate or test).

The audit's §6 fixes the reporting unit: **efficiency is the count of commits violating the four conditions**, not a percentage. This feature exists to make those four conditions structural (enforced by seams, not by prose — §11.4.205), and to give the delivery loop an unambiguous queue derived from the real backlog rather than from a hand-maintained list.

## 2. Measured starting point

Every number below was measured on this checkout, not carried from a document. Stall boundary stated so it can be trusted: **measured 2026-12-07T13:35–13:47Z at HEAD `94518e84`** (previous HEAD `7b1b6669` is the audit commit). Counts move while agents work — the authoritative figure is the generated baseline of FR-015, not this table.

| Measure | Value | How |
| --- | --- | --- |
| Non-terminal workable items (`current_location='Issues'`) | **535** | `select count(*) from items` (read-only) |
| … by type | Task 386 · Bug 130 · Feature 19 | same query |
| … by status | Queued 480 · In progress 35 · Ready for testing 16 · Reopened 2 · Operator-blocked 2 | same query |
| Items with a non-empty `closure_criteria` | **0 of 535** | same query — matches the audit's §6/3 finding |
| … by severity | High/high 40 · Medium/medium 147 · Low/low 343 · none 5 | same query |
| Registered gate deferrals | **451** data rows in `scripts/gates/gate_ledger_deferrals.tsv` | line count, comments excluded |
| Gate ledger, current verdict | **FAIL** — `LEDGER: unimplemented=2 baseline=0 fails=12` | `bash scripts/gates/cm_gate_ledger_ratchet.sh` |
| … gate names IMPLEMENTED / DEFERRED in that run | 312 / 416 | same run |
| … vanished names owing a removal citation | 12 (`CM-CLOSURE`, `CM-COVENANT-114-{163,177,214,216,230,239,254,257,262}`, `CM-EVIDENCE-LAYER-MATCH-108`) | same run's `LEDGER-FAIL` lines |

Three facts follow from this table and shape the whole spec:

- **The backlog baseline arithmetic the programme is framed on is `535 = 499 + 36`.** The conductor's programme framing is **499 REAL-WORK items** and **36 RELEASE-BLOCKING items**; the live non-terminal total is 535, so the two sets partition it exactly. The partition **predicate** that selects the 36 is not yet pinned in any artefact — that is Open Question Q1, and FR-016 makes pinning it a deliverable rather than an assumption.
- **Condition 3 has in-flight work that is not yet a gate.** At the measured HEAD, `config/generated_artifacts.tsv` (50 lines, a declared derivative→generator map) and `scripts/gates/lib/generated_artifact_causality.py` exist but are **untracked**, while the executable gate site named by that registry's own header, `scripts/gates/cm_generated_artifacts_single_writer.sh`, **does not exist** and the name is registered in neither `gate_ledger_implementations` nor `gate_ledger_deferrals.tsv`. A concurrent work-stream owns that path. §11.4.227(A) forbids landing a gate name with no seam: this spec therefore treats it as an existing partial mechanism to be completed, not a mechanism to duplicate.
- **Condition 1's seam already has a registered name and a recorded blocker.** `CM-COMMIT-NAMES-ROADMAP-ITEM` (`OWED-GATE-175`) asserts exactly condition 1's rule, and its row records why it is not yet landable: *"no machine-readable Roadmap or per-item codebase-context manifest is defined in-repo"*. Condition 1 is therefore mostly a **manifest** problem, not a checker problem.

## 3. User Scenarios & Testing *(mandatory)*

### User Story 1 - Every commit advances a tracked item (Priority: P1)

An agent finishes a piece of work and commits it. The commit names the workable item it advances, and when the commit records a task as complete, the same commit moves that item's status (and its rendered documents). A reviewer, or a script, can therefore answer "what did this window of work deliver?" by reading the commit log against the tracker, without asking anyone.

**Why this priority**: this is the audit's dominant finding — 85 commits, 46 % of them fixes, **zero** closures, and an open count that did not move. Conditions 1 and 2 are the two that convert activity into delivery; nothing else in this feature moves the ledger at all if these are not enforced. They are also cheap: the rule already has a registered gate name and the tracker already has the columns.

**Independent Test**: over a window of at least 50 commits, a control-needled scan reports **0** commits with no resolvable item reference and **0** commits that flip a task checkbox without a matching item status transition in the same commit. Delivers value alone: the "what got delivered" question becomes answerable from git, even if nothing else in this spec ships.

**Acceptance Scenarios**:

1. **Given** a commit created through the sanctioned path with a `Roadmap-Item: CON-NNN` trailer naming a row that exists in `docs/workable_items.db`, **When** the commit seam evaluates it, **Then** the commit is accepted and the item id is recorded against the commit sha.
2. **Given** a commit with no item reference, **When** it reaches the commit seam, **Then** it is refused with the reason and the missing-trailer remedy, and nothing is committed.
3. **Given** a commit that marks a task complete in `specs/*/tasks.md` **and** moves the named item to a terminal status with the matching type-aware closure word (§11.4.33) in the same commit, **When** the check runs over that commit, **Then** it reports the pair as a matched transition.
4. **Given** a commit that marks a task complete **without** any item transition, **When** the check runs, **Then** it is reported as a violation class `task-complete-without-item-move` naming both the task and the unreferenced item.
5. **Given** the same 50-commit window scanned with the item-reference checker disabled, **When** the scan runs, **Then** the reported violation count rises above zero — the check is proven able to fail (§1.1), not merely observed passing.

---

### User Story 2 - The open backlog is a ranked, decidable queue (Priority: P2)

A delivery loop asks "what next?" and gets a deterministic answer from a generated artefact: the release-blocking items first, then the real work, each carrying a mechanical closure criterion. The answer does not depend on which agent is asking or on what was hand-typed last week.

**Why this priority**: conditions 1 and 2 cannot be satisfied without items that can be *closed decidably*, and today **0 of 535** items carry a closure criterion, which makes every closure a judgement call. Release-blocking work also has to sort ahead of everything else or the loop optimises the wrong queue. Second because it depends on nothing and everything else depends on it.

**Independent Test**: run the baseline generator three times on an unchanged tree and get byte-identical output (§11.4.50); the file partitions all 535 non-terminal items into `RELEASE-BLOCKING` + `REAL-WORK` with no item unassigned, no item duplicated, and the closure-criterion-present count reported; the loop's claim order reads the file and returns a release-blocking item before any real-work item.

**Acceptance Scenarios**:

1. **Given** the generated baseline file, **When** every non-terminal row of `docs/workable_items.db` is looked up in it, **Then** each appears exactly once with exactly one partition value from `{RELEASE-BLOCKING, REAL-WORK}`.
2. **Given** the generated baseline, **When** its partition counts are summed, **Then** they equal the live non-terminal total (535 at the measured HEAD) and the two partition subtotals are reported explicitly, so the programme framing `499 REAL-WORK + 36 RELEASE-BLOCKING` either reproduces or is corrected in one place.
3. **Given** an item with no closure criterion, **When** the baseline is generated, **Then** the row is marked `NEEDS-CLOSURE-CRITERION` and counted, and the count is monotone-decreasing across successive generations (§11.4.135 ratchet).
4. **Given** the loop asks for the next item, **When** any release-blocking item is still actionable, **Then** the returned item is release-blocking, never a real-work item.

---

### User Story 3 - Generated artefacts leave the agent's hands (Priority: P3)

An agent changes a fact in its source; the documents and manifests that derive from it are regenerated by one wrapper, once, and committed with the source change. The same derivative is no longer born, changed and re-committed by several agents a day, so the commit log shows real change instead of churn.

**Why this priority**: it is the audit's second-largest measured waste (six of eight hot files are derivatives) and the largest source of merge-conflict surface, but it does not by itself move the closure count — hence P3, behind the two conditions that do.

**Independent Test**: over a window, 0 commits touch a path declared in the derivative registry without a run marker from the declared wrapper; and a deliberately hand-edited derivative is refused at the seam while the same change applied in its generator and regenerated is accepted.

**Acceptance Scenarios**:

1. **Given** a derived path listed in `config/generated_artifacts.tsv`, **When** a commit modifies it, **Then** the commit either carries the declared wrapper's run marker or is refused, naming the generator the change belongs in.
2. **Given** a hand edit applied directly to a listed derived path, **When** the seam evaluates it, **Then** it is refused with the generator name in the message.
3. **Given** the registry itself, **When** it is validated, **Then** every listed path resolves to an owning generator that exists, and a control needle proves the validator can see a deliberately broken row (§11.4.273).
4. **Given** the executable gate site for the rule, **When** its paired §1.1 mutation is applied (hand-edit allowed), **Then** the gate FAILs.

---

### User Story 4 - A defect is diagnosed once (Priority: P4)

An agent diagnoses a defect. The diagnosis is landed as an executable check — a gate with a paired mutation test, or a test — in the same change, so the next session does not re-diagnose the same defect from scratch. Where a check genuinely cannot exist yet, a registered deferral row naming a live tracked item takes its place.

**Why this priority**: the audit records the gate-ledger phantoms surviving four months *as a comment*. It is real waste, but it is smaller in commit volume than conditions 2 and 3 and it is partly served by the gate-ledger machinery that already exists.

**Independent Test**: over a window, 0 diagnoses are recorded as prose only; every diagnosis row names a landing artefact of class `gate`, `test`, or `deferral`; and a fixture diagnosis with no landing artefact is refused.

**Acceptance Scenarios**:

1. **Given** a change that records a diagnosis, **When** it is evaluated, **Then** the diagnosis names exactly one landing artefact whose class is in the closed set `{gate, test, deferral}`.
2. **Given** a diagnosis whose subject and scope match an existing ledger row, **When** it is recorded, **Then** it links to that canonical row (§11.4.214) and creates no second fix path.
3. **Given** a diagnosis recorded only in prose (a comment, a note, a document paragraph), **When** it is evaluated, **Then** it is refused and the remedy names the gate/test/deferral that would land it.

---

### User Story 5 - Gate deferrals burn down to zero (Priority: P5)

A named gate that has no executable seam is either implemented (gate site plus paired mutation test), retired with a cited reason, or deferred against a live tracked item — and the unimplemented count only ever goes down.

**Why this priority**: this is the largest single body of *known* debt (451 registered deferrals) and the ledger currently FAILs, but it is a debt-burn-down rather than a cause of the measured rework, so it sorts last among the five.

**Independent Test**: `bash scripts/gates/cm_gate_ledger_ratchet.sh` prints `LEDGER: unimplemented=0 baseline=0 fails=0` and exits 0; every one of the 451 registry rows carries exactly one disposition from `{IMPLEMENTED, RETIRED, DEFERRED}` with its evidence; and no name vanishes from the corpus without a citation in `scripts/gates/gate_ledger_removals.tsv`.

**Acceptance Scenarios**:

1. **Given** the 12 vanished names measured at HEAD `94518e84`, **When** the burn-down is complete, **Then** each has a removal citation row or a restored gate site, and the `fails=` count is 0.
2. **Given** a gate name newly introduced by a change, **When** the ledger runs, **Then** the change FAILs unless it brings a gate site with a paired mutation test or a registered deferral naming a live tracked item.
3. **Given** the registry row for a gate that is already covered by another gate's scope, **When** it is dispositioned, **Then** it is `RETIRED` with the covering gate named — never implemented as a second, divergent name.

---

### Edge Cases

- **The baseline moves under the loop.** Closure work changes the open count while agents work (measured: `546 → 535` inside this discovery window). A frozen baseline number in a document is stale by construction; the baseline must be generated per run and a stale report is itself a finding.
- **A commit legitimately closes several items.** One commit may advance more than one item, but it may not close a task whose item it does not move, and it may not name an item that does not exist.
- **A generated artefact must be committed by hand once.** A newly created generator's first output has no run marker. The seam must accept a first-introduction marker explicitly, or refuse with a documented bootstrap path — it must not silently allow unmarked hand edits.
- **A diagnosis is a documentation-only change.** §11.4.224(F) exempts pure prose from the coverage floor; it does not exempt a *diagnosis of a defect* from landing as a check. A documentation-only commit that diagnoses nothing is out of scope of condition 4.
- **A gate name is retired on purpose.** Retirement is legal and must stay legal (§11.4.166 pattern); deleting a name to lower the ratchet is the gaming channel the removal-citation requirement closes.
- **The programme framing numbers drift.** `499 + 36` is the conductor's framing; if a mechanical predicate yields different subtotals, the artefact is authoritative and the framing is corrected in one place — never adjusted silently in prose.
- **Two agents touch the same derivative.** The single-writer rule must resolve by declared ownership, not by whoever commits last; a concurrent writer is a defect, not a race to tolerate.

## Open Questions

| # | Question | Status | Resolution |
| --- | --- | --- | --- |
| Q1 | **What predicate selects the 36 RELEASE-BLOCKING items?** The framing `535 = 499 + 36` is exact, but no artefact pins the predicate. Candidate predicates: `severity in {High, high}` (measured 40 — does not reproduce 36); the §11.4.298 release-gate blockers; the 12 critical rows of `ISSUES_LEDGER.md` §6 plus their dependants; an operator-named list. | Open | — (this is FR-016's deliverable, must be answered with a recorded §11.4.66 decision or a mechanical rule that reproduces the subtotal) |
| Q2 | **Refuse, or warn first?** Conditions 1–4 bind hundreds of existing commits if applied retroactively. Does the commit seam refuse from day one, or adopt a one-time monotone-decrease baseline (§11.4.135 / §11.4.224(E) adoption fence) and bind only new commits? | Open | — (recommendation: adoption fence with a checked-in baseline; needs operator decision) |
| Q3 | **What is authoritative for the deferral registry — the header or the rows?** `gate_ledger_deferrals.tsv` opens with *"RETIRED 2026-12-07"* blocks while 451 data rows remain. The ledger gate reads the rows and reports `unimplemented=2`. | Open | — (FR-013 must declare one authority and make the other inert) |
| Q4 | **Is the derived-artefact registry complete?** `config/generated_artifacts.tsv` lists 50 lines; the audit's hot set includes `docs/custody.db`, `config/full_suite_manifest.tsv`, `scripts/gates/gate_mutation_class_coverage.tsv`, `README.md`. Are all present, and is `docs/custody.db` a derivative or source of truth? | Open | — (must be resolved by enumerating the registry against the audit's §2 table with a control needle) |
| Q5 | **Who owns condition 3's gate?** A concurrent work-stream has `config/generated_artifacts.tsv` + `scripts/gates/lib/generated_artifact_causality.py` untracked and the gate site absent. This spec must not mint a rival mechanism. | Open | — (needs the conductor to assign ownership before the plan is written) |
| Q6 | **Does the item reference live in the commit message or the DB?** §11.4.293(A) mandates a `Roadmap-Item:` trailer; the DB also has `commit_ref`. Two places, one truth. | Open | — (FR-001 must declare the primary and make the other derived) |
| Q7 | **What does "the sync wrapper" mean concretely?** `scripts/testing/sync_issues_docs.sh` regenerates the tracker set; `scripts/testing/sync_readme_export.sh` the README; `scripts/testing/sync_governance_twins.sh` the governance twins. Is "the wrapper" the set, or a single entry point that calls the set? | Open | — (recommendation: one declared entry point; needs confirmation before FR-005 is written as a seam) |

## Requirements *(mandatory)*

### Group A — Efficiency condition 1: every commit advances a tracked item

- **FR-001**: Every commit created through the sanctioned commit path MUST carry exactly one tracked-item reference naming a row that exists in `docs/workable_items.db`. The reference's primary location (commit trailer `Roadmap-Item:` vs `items.commit_ref`) MUST be declared, and the other location MUST be derived from it, never independently authored.
- **FR-002**: The item-reference rule MUST be enforced at a seam (the commit path or its hook), not by documentation. The refusing component MUST name the missing reference and the remedy, and MUST exit non-zero. Prose-only enforcement is a §11.4.205 violation.
- **FR-003**: `CM-COMMIT-NAMES-ROADMAP-ITEM` (`OWED-GATE-175`) MUST be landed as an executable gate with a paired §1.1 mutation test, and its recorded blocker — *"no machine-readable Roadmap or per-item codebase-context manifest is defined in-repo"* — MUST be removed by defining that manifest as a tracked data file, or the deferral MUST be re-justified with the manifest's owning item named.
- **FR-004**: The manifest of an item's codebase context (the paths its work may touch) MUST be machine-readable and MUST be derivable for at least every RELEASE-BLOCKING item; a commit touching a path outside the context MUST carry the §11.4.293(A) `Out-of-scope:` trailer with a reason from the closed set `{fix-gate-or-test, generated-regeneration, upstream-merge, operator-order}`.

### Group B — Efficiency condition 2: a completed task moves its item in the same commit

- **FR-005**: A commit that records a task as complete (`- [ ]` → `- [x]`, or an equivalent completion marker in `specs/*/tasks.md`) MUST move the referenced item's status in the **same** commit, with the type-aware closure word of §11.4.33 and the atomic migration of §11.4.19.
- **FR-006**: The same-commit pairing MUST be checked mechanically against the item's history (`item_history`), keyed by the commit sha, and a violation MUST be reported as class `task-complete-without-item-move` naming both the task and the item.
- **FR-007**: A commit that closes or advances an item MUST also refresh the item's derived documents through the declared doc-sync entry point (the wrapper named by FR-009), so the tracker and its rendered twins cannot drift apart inside one commit.

### Group C — Efficiency condition 3: no generated artefact outside the sync wrapper

- **FR-008**: Every committed artefact whose content is derived from another source MUST be declared in `config/generated_artifacts.tsv` with exactly one owning generator, and the registry MUST be validated (every path resolves to a generator that exists) with a control needle proving the validator can fail.
- **FR-009**: A change to a declared derived path MUST be produced by that generator, invoked through the declared wrapper, in the same commit as the source change that necessitated it. A hand edit to a declared derived path MUST be refused at the seam, naming the generator the change belongs in.
- **FR-010**: The executable gate for this rule — named `CM-GENERATED-ARTIFACTS-SINGLE-WRITER` by the registry header but absent from the tree at the measured HEAD and unregistered in the deferral ledger — MUST be landed with a paired §1.1 mutation test, or registered as a deferral against a live tracked item, per §11.4.227(A). A concurrent work-stream already holds the registry and its helper library; this feature MUST complete that mechanism rather than mint a second one.
- **FR-011**: Concurrent writers to one derived path MUST resolve by declared ownership; a second writer MUST be refused rather than serialised, because serialisation preserves the churn the condition exists to remove.

### Group D — Efficiency condition 4: a defect is diagnosed once

- **FR-012**: A diagnosis recorded during work MUST name exactly one landing artefact whose class is in the closed set `{gate, test, deferral}`: a gate site under `scripts/gates/` with a paired §1.1 mutation test, a test that fails on the defect, or a registered deferral row naming a live tracked item.
- **FR-013**: A diagnosis whose subject and scope match an existing ledger row MUST link to that canonical row (§11.4.214) and MUST NOT create a second fix path or a new identifier.
- **FR-014**: A diagnosis recorded only as prose MUST be refused, and the refusal MUST name the gate, test, or deferral that would land it.

### Group E — The backlog queue

- **FR-015**: The open-backlog baseline MUST be GENERATED by one deterministic driver from `docs/workable_items.db`, `docs/mission/v77/WORK_INVENTORY.tsv` and `docs/mission/v77/ISSUES_LEDGER.tsv`, producing `config/v77_backlog_baseline.tsv` whose header declares the partition predicate. Hand-editing the generated file MUST be refused (FR-009 applies to it too).
- **FR-016**: The baseline MUST partition every non-terminal item into exactly one of `{RELEASE-BLOCKING, REAL-WORK}` — the programme framing being **499 REAL-WORK** and **36 RELEASE-BLOCKING** over 535 non-terminal items — MUST report both subtotals next to the live total, and MUST record the predicate that produced them. When the subtraction does not reproduce, the artefact is authoritative and the difference is reported, never adjusted in prose.
- **FR-017**: The baseline MUST sort every RELEASE-BLOCKING item ahead of every REAL-WORK item for the loop's claim order, computed from the baseline, never from a hand-maintained list.
- **FR-018**: Every baseline row MUST carry either a mechanical closure criterion or the marker `NEEDS-CLOSURE-CRITERION`; the count of the marker MUST be monotone-decreasing across successive generations (§11.4.135 ratchet), and today's count (0 criteria present across 535 items) MUST be its first, recorded baseline.
- **FR-019**: Items whose premise is measurably false or duplicated — the 7 `CLOSEABLE-CONFIRMED`, 3 `STALE-CONFIRMED`, 2 `DUPLICATE-CONFIRMED`, 1 `SUBJECT-ABSENT` and 1 `NOT-REPRODUCED` rows of `WORK_INVENTORY.tsv` — MUST be resolved by the sanctioned closure path (Fixed.md migration, duplicate link, or re-scope) rather than counted as real work forever.

### Group F — The gate-deferral burn-down

- **FR-020**: Every row of `scripts/gates/gate_ledger_deferrals.tsv` MUST carry exactly one disposition from `{IMPLEMENTED, RETIRED, DEFERRED}` with its evidence: `IMPLEMENTED` = a gate site plus a paired §1.1 mutation test; `RETIRED` = a cited reason in `scripts/gates/gate_ledger_removals.tsv` (parse artefact, covered by another gate, repealed contract); `DEFERRED` = a live tracked item id.
- **FR-021**: The ledger's unimplemented count MUST be monotone-decreasing and MUST reach 0 with `baseline=0`, so `bash scripts/gates/cm_gate_ledger_ratchet.sh` exits 0.
- **FR-022**: The 12 vanished gate names measured at HEAD `94518e84` (`CM-CLOSURE`, `CM-COVENANT-114-{163,177,214,216,230,239,254,257,262}`, `CM-EVIDENCE-LAYER-MATCH-108`) MUST each receive a removal citation or a restored gate site, so the `fails=` count reaches 0.
- **FR-023**: One authority MUST be declared for the deferral registry — its `RETIRED` header blocks or its 451 data rows — and the other MUST be made inert so that no reader can mistake the header for the row set.

### Group G — Reporting and evidence

- **FR-024**: Efficiency MUST be reported as the **count of commits violating conditions 1–4** over a named commit range, per condition, with the violating shas listed; a percentage MUST NOT be reported as the primary metric.
- **FR-025**: Every count in the report MUST be produced by an instrument that carries a positive and a negative control needle (§11.4.273), so a zero violation count is evidence rather than silence.
- **FR-026**: The report MUST be regenerated by the declared doc-sync entry point and exported to the project's standard formats (§11.4.65), and an absent or stale report MUST be reported as a finding, never as a pass.
- **FR-027**: Each of conditions 1–4 MUST be covered by the four-layer discipline of §11.4.4(b): a pre-build gate, a post-build check, a runtime check over a real commit range, and a paired §1.1 mutation proving the check can fail.

### Key Entities

- **Workable item** — a row of `docs/workable_items.db`: `atm_id`, `type`, `status`, `severity`, `closure_criteria`, `reproduction_state`, `investigation_state`, `commit_ref`. The single source of truth for work (§11.4.93).
- **Commit record** — a git commit plus its resolved item reference, its touched paths, and whether any touched path is a declared derived artefact.
- **Derived-artefact registry row** — `path → owning generator → invoking wrapper` (`config/generated_artifacts.tsv`).
- **Baseline partition row** — `atm_id → {RELEASE-BLOCKING | REAL-WORK} → closure criterion | NEEDS-CLOSURE-CRITERION → rank`.
- **Gate ledger row** — `gate name → {IMPLEMENTED | RETIRED | DEFERRED} → evidence path or tracked item`.
- **Diagnosis record** — `subject + scope → canonical ledger id → landing artefact {gate | test | deferral}`.
- **Violation** — `commit sha → condition id ∈ {1,2,3,4} → reason class → evidence path`.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Over a measured window of at least 50 commits, the count of commits violating **condition 1** is **0**, and the same scan with the checker disabled reports a non-zero count (the check is proven able to fail).
- **SC-002**: Over the same window, the count of commits violating **condition 2** is **0**; every task-completion commit pairs with a same-commit item transition keyed by its sha.
- **SC-003**: Over the same window, the count of commits violating **condition 3** is **0**; every change to a declared derived path carries its generator's run marker.
- **SC-004**: Over the same window, the count of diagnoses recorded as prose only is **0**; every diagnosis row names a landing artefact of class `gate`, `test`, or `deferral`.
- **SC-005**: `config/v77_backlog_baseline.tsv` regenerates byte-identically across three runs on an unchanged tree, partitions all non-terminal items (535 at the measured HEAD) with **0** unassigned and **0** duplicated, and reports the `REAL-WORK` / `RELEASE-BLOCKING` subtotals beside the live total (framing: 499 + 36).
- **SC-006**: The `NEEDS-CLOSURE-CRITERION` count decreases monotonically across successive generations, starting from the recorded baseline of 535 items with 0 criteria.
- **SC-007**: `bash scripts/gates/cm_gate_ledger_ratchet.sh` prints `LEDGER: unimplemented=0 baseline=0 fails=0` and exits 0, and all 451 registry rows carry a disposition with evidence.
- **SC-008**: In a measured window after this feature lands, the non-terminal item count **strictly decreases** — the delivery signal the audit found absent (0 closures over 85 commits) is present, and the before/after counts are recorded against named HEADs.
- **SC-009**: The efficiency report is machine-generated, control-needled, regenerated by the doc-sync entry point, and its four per-condition counters sum to the reported total violation count.

## Assumptions

- The SQLite tracker (`docs/workable_items.db`) remains the single source of truth for work, and rendered Markdown derives from it (§11.4.93 / §11.4.95). This spec adds no second tracker.
- The commit path is a seam that can refuse (§11.4.205 / §11.4.234): this repository has a sanctioned commit path and hook infrastructure, so conditions 1–3 can be enforced without inventing a new gatekeeper.
- A concurrent work-stream owns condition 3's registry and helper library; this feature completes that mechanism instead of duplicating it.
- The audit's measured window (85 commits, 46 % fixes, 0 closures) is representative of the loop being fixed; it is the baseline SC-008 is measured against.
- Item counts move while agents work (measured `546 → 535` during discovery). Every success criterion is therefore evaluated against a generated artefact with its HEAD recorded, never against a number quoted in prose.
- The 451 deferral rows are structural debt, not a blocker for conditions 1 and 2; the burn-down proceeds in parallel (§11.4.230(D.4)).
- No success criterion in this spec proves any individual fix correct; that remains §11.4.108 four-layer verification, §11.4.40 full-suite retest, and §11.4.185 manual QA per item.

## Honest boundary (§11.4.6)

This specification encodes four **decidable** conditions and a **generated** queue. It does not claim:

- that satisfying all four makes delivery efficient in absolute terms — it makes inefficiency **countable**, which is the audit's own framing (§6: "efficiency is reported as the count of commits violating them, which is measurable, rather than as a percentage, which is not");
- that the programme framing `499 + 36` has a pinned predicate — the arithmetic reproduces exactly (`535 = 499 + 36`) but the selector does not (measured `High/high` severity = 40, not 36), so Q1 is an open question and FR-016 makes the predicate a deliverable;
- that any closure, gate, or burn-down item is **correct** because a check passes — correctness stays §11.4.108 / §11.4.115 / §11.4.185 territory;
- that the measured numbers in §2 are current: they are stamped `2026-12-07T13:35–13:47Z` at HEAD `94518e84` and will drift, which is precisely why the baseline is generated (FR-015) and stale reports are findings (FR-026);
- that a gate without a paired mutation proves anything (§1.1), which is why FR-027 requires the paired mutation for each of the four conditions;
- that this spec's own reachability obligations are met: a `docs/mission/README.md` index entry, the HTML/PDF twins, and the §11.4.212 README link for the sibling readiness note are owed and are not claimed here.

## Brainstorm Log

<!--
  Maintained by /speckit.superspec.brainstorm. This spec was written from measured
  artefacts (docs/findings/efficiency_audit_v77.md §5, docs/mission/v77/*) rather
  than from a brainstorm session; no session has been run for 002 yet.
-->

<!-- Example entry:
### Session YYYY-MM-DD
**Focus**: ...
**Key insights**: ...
**Spec updates**: ...
-->
