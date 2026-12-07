# Implementation Plan: v74 Production-Readiness — unfinished operator requirements

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T01:39:26Z |
| Status | active |

## Table of contents

- [Summary](#summary)
- [Technical Context](#technical-context)
- [Constitution Check](#constitution-check)
- [Project Structure](#project-structure)
  - [Documentation (this feature)](#documentation-this-feature)
  - [Source Code (repository root)](#source-code-repository-root)
- [Phases](#phases)
  - [Phase 0 — Research (complete)](#phase-0-research-complete)
  - [Phase A — Setup (T001–T004)](#phase-a-setup-t001t004)
  - [Phase B — Foundational (T005–T009)](#phase-b-foundational-t005t009)
  - [Phase C — US1 custody closure (T010–T016)](#phase-c-us1-custody-closure-t010t016)
  - [Phase D — US2 corpus integrity (T017–T023) — parallel with C](#phase-d-us2-corpus-integrity-t017t023-parallel-with-c)
  - [Phase E — US3 intake truth (T024–T026) — parallel with C and D](#phase-e-us3-intake-truth-t024t026-parallel-with-c-and-d)
  - [Phase F — US4 PR delivery (T027–T030)](#phase-f-us4-pr-delivery-t027t030)
  - [Phase G — Independent surfaces (T031–T054), four parallel lanes](#phase-g-independent-surfaces-t031t054-four-parallel-lanes)
  - [Phase H — US9 documentation verdicts (T055–T056) — parallel with G](#phase-h-us9-documentation-verdicts-t055t056-parallel-with-g)
  - [Phase I — US10 mission closure (T057) — after release](#phase-i-us10-mission-closure-t057-after-release)
  - [Phase J — Release & delivery (T058–T060)](#phase-j-release-delivery-t058t060)
- [Delivery rules that shape the plan](#delivery-rules-that-shape-the-plan)
- [Complexity Tracking](#complexity-tracking)
- [Constitution Check — re-evaluation after Phase 1 design](#constitution-check-re-evaluation-after-phase-1-design)

**Branch**: `001-v74-production-readiness` (identifier only; landing is on `main` per §11.4.288) | **Date**: 2026-12-06 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/001-v74-production-readiness/spec.md`

**Note**: This plan is hand-authored in the installed `.specify/templates/plan-template.md` format. `bash scripts/extensions/validate_bridge.sh` measured **4/7** at `44d49e65`: the three `speckit-*` skills (which supply these templates) are live, while `superb`, the `:8443` gateway and the llama.cpp `rpc-server` are absent, so the bridge could not be used to *drive* execution. See `research.md` §2 — no claim is made that the bridge generated this plan.

## Summary

Turn the v74 mission's own measured backlog into an executable, evidence-bound spec. The inputs are already gathered: `P1_prompt_archaeology.md` (40 `unfinished` requirements of 82), `P1_items_census.md` (564 of 616 items not terminal; 65/65 done-claims unguarded), `P2_anchor_enforcement_gap.md` (272 anchors classified; 403 of 634 deferral rows bucketed on two ids), `P5_doc_materials_audit.md` (7 NOT-RUN, 3 vacuous, 2 FAIL of 19 obligations), and the P4 reports that already built custody, closed the 19 silent-debt anchors, repaired doc headers and fixed 40 danger zones.

The technical approach is **sequential where evidence is missing, parallel where it is not**: custody (US1) first because it is the instrument every later PASS depends on; corpus integrity (US2) and intake capture (US3) in parallel with it; PR delivery (US4) after custody so merged work is trustworthy; then the independent surface stories (US5 commands, US6 concurrency, US7 release machinery, US8 domain, US9 doc verdicts) fanned out; LIVE mission closure (US10) last, gated on the release.

## Technical Context

**Language/Version**: Bash 5.x (POSIX-ish with explicit `#!/usr/bin/env bash`), Python 3.11+ (stdlib only where possible), Go 1.x for the workable-items engine (`scripts/workable-items/`), Markdown/YAML/TSV as data.

**Primary Dependencies**: git; sqlite3; `gh` (present at `/usr/bin/gh`, but `gh pr create` was recorded org-wide failing — `docs/jev/WORK_LOG.md:56`); the vendored `submodules/superspec` (extension, by reference not by copy); `.specify/` (spec-kit 1.0.7.dev0).

**Storage**: `docs/workable_items.db` (SSoT, §11.4.93) + `docs/custody.db` sidecar (guard_registry, verdicts); TSV registries under `config/` and `scripts/gates/`; `docs/requests/history.md` (§11.4.208); `decisions.jsonl` (Jev event stream).

**Testing**: the project's own four-layer discipline (§11.4.4(b)) — pre-build gates, post-build gates, LIVE runtime evidence, paired §1.1 mutations. Gate wrappers live in `scripts/gates/` (486 scripts at `44d49e65`); the sweep registry is `config/constitution_rules_sweep.tsv`.

**Target Platform**: Linux host (this repository is a standalone checkout whose `.git` is the repo root; the `constitution/` submodule layout of consumers is a different topology — `P3_bridge_repair.md` records the false-null that a `../../..` default caused).

**Project Type**: governance corpus + its enforcement tooling (library-of-gates, CLI scripts, one Go engine, documentation).

**Performance Goals**: not latency-bound. The binding constraints are (§12.6) ≤60% of host RAM, (§12.12) thread/`RLIMIT_NPROC` headroom, (§12.9) free-space floor before byte-writing operations. A full gate sweep must remain runnable inside those bounds.

**Constraints**: every claim needs §11.4.262 machine evidence; no waffle-word causes (§11.4.6); no force-push (§11.4.113); all work lands on `main` (§11.4.288) and is pushed to every upstream with read-back (§11.4.299); a deletion-capable script routes through `safe_rm_rf` (§11.4.287).

**Scale/Scope**: 45 functional requirements across 10 user stories; 40 of them trace one-for-one to the P1 archaeology's `unfinished` rows; 60 ordered tasks; 5 execution-deferred requirements whose unblock conditions are operator-owned or mission-ordered.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Anchor | Applies to this feature as | Status at plan time |
| --- | --- | --- |
| §11.4.44 | every in-scope doc in this feature carries `Revision` + `Last modified` | spec/plan/tasks/research carry them; the P3 summary carries them |
| §11.4.197 | no requirement left un-wired; every one terminal or tracked | 45 FRs, 4+2 explicit deferrals, 0 drops |
| §11.4.226 | evidence class ≥ defect layer at every closure | encoded in SC-012 and in every task's acceptance line |
| §11.4.227 | extend, don't restate; per-gate ledger custody | FR-004 targets the 403-row bucketing |
| §11.4.240/.249 | producer ≠ verifier; gate ≠ verifier | each task's acceptance names an instrument the implementer does not author |
| §11.4.227(B) | anchor-block integrity across mirrors | FR-007/FR-008/FR-009 assert it |
| §11.4.288 | work lands on `main`; branch is a SpecKit identifier | stated in spec header and assumptions |
| §11.4.299 | merged is not delivered until pushed + read back | SC-006 + T058 |
| §11.4.287 | destructive-path safety in any new script | applies to every task that deletes |
| §11.4.18 | every new script ships an in-source block + a `docs/scripts/<name>.md` guide | each script-authoring task states it |
| §12.6/.9/.12 | host-safety floors before heavy work | T001/T058 measure first |

**Verdict: PASS** — no complexity exception is claimed. The one place this plan could have violated §11.4.227 was inventing a second custody mechanism; it does not, because `P4_guard_custody.md` already built the one of record.

## Project Structure

### Documentation (this feature)

```text
specs/001-v74-production-readiness/
├── research.md          # Phase 0 — the gathered knowledge index (written)
├── spec.md              # Phase 1 — 45 FRs traced to sources (written)
├── plan.md              # Phase 1 — this file
├── tasks.md             # Phase 2 — 60 ordered, atomically-testable tasks
└── (data-model.md / contracts/ intentionally absent: this feature has no
    application schema of its own — its "entities" are ledger rows defined by
    existing instruments, enumerated in spec.md §Key Entities)
```

The mission-facing summary lives at `docs/mission/v74/P3_speckit_lifecycle.md`
(the P3 phase deliverable), which carries the bridge measurement, the
40-row traceability table and the honest boundary.

### Source Code (repository root)

```text
Constitution.md / CLAUDE.md / AGENTS.md      # governance corpus (mirrors in lockstep)
scripts/
├── custody/                                  # custody schema + sweep + §1.1 pair (exists)
├── gates/                                    # gate wrappers + gate_ledger_deferrals.tsv (exists, 634 rows)
├── hooks/                                    # PreToolUse/UserPromptSubmit guards (capture hook lands here)
├── extensions/validate_bridge.sh             # bridge measurement (read-only for this feature)
├── action_prefix_lib.sh + generate_agent_prefix_commands.sh
├── dispatch_stamp.sh                         # FR-031 refusal
├── audit/                                    # review-owed + unconfirmed verification instruments
└── jev/                                      # J-02 cascade, decisions.jsonl rotation
config/
├── custody.conf, custody_ratchet.tsv         # custody consumer DATA
├── constitution_rules_sweep.tsv              # gate wiring (row CON-STATUS-CUSTODY-SWEEP at line 38)
└── delivery.conf                             # PR delivery mode (§11.4.297)
actions/registry.yaml + actions/generated/    # command surface (23 registered actions)
docs/
├── mission/v74/P3_speckit_lifecycle.md       # this phase's summary
├── workable_items.db, custody.db             # SSoT + sidecar
└── requests/history.md, constitution_requests.md
tests/                                        # per-instrument tests incl. paired §1.1 mutations
```

**Structure Decision**: single-project layout (this repository IS the project). No new top-level
directory is introduced: every artefact lands in an existing convention
(`scripts/<domain>/`, `config/`, `docs/mission/v74/`, `specs/`). The
`specs/001-v74-production-readiness/` directory is the only addition, and it is
the SpecKit-conventional location (`feature_numbering: sequential` in
`.specify/init-options.json`; no `specs/` directory existed before, so this is
`001`).

## Phases

Execution phases below are the delivery waves; `tasks.md` numbers tasks in this
order so the list can be walked top to bottom.

### Phase 0 — Research (complete)
`research.md` indexes the measured inputs and re-measures the three facts that
moved since the archaeology (`44d49e65` vs `3be2181c`).

### Phase A — Setup (T001–T004)
Establish the baseline every later claim is measured against: bridge score
recorded as-is, custody sweep run and captured, tracker integrity verified, and
the artefact directory wired into the docs obligations. Nothing here changes
behaviour; it produces the "before" numbers.

### Phase B — Foundational (T005–T009)
The shared instruments that more than one story needs: per-gate deferral custody
(FR-004, needed by US1 and US2), the custody gate wired into the sweep registry
and green on `HEAD`, the anchor seam-coverage gate added to the sweep, and the
§11.4.18 documentation for each new script. **Checkpoint: no user-story work
starts until B is green.**

### Phase C — US1 custody closure (T010–T016)
Shrink the ratchet by populating real guards; close the review debt (FR-003);
audit §11.4.239–.262 (FR-001); verify the backlog's UNCONFIRMED rows (FR-002).
This is the longest phase and the one that makes later PASSes meaningful.

### Phase D — US2 corpus integrity (T017–T023) — parallel with C
Runs concurrently with Phase C: different files (governance text and corpus
gates) from Phase C's (custody/verdict/audit tooling). No file-scope overlap.

### Phase E — US3 intake truth (T024–T026) — parallel with C and D
Hook wiring, mirror declaration, token-impact measurement recording.

### Phase F — US4 PR delivery (T027–T030)
After Phase C, so merged work is custody-backed. Includes the two deferred
Jev-chain requirements, whose deliverable here is the escalation packet, not the
merge.

### Phase G — Independent surfaces (T031–T054), four parallel lanes
- Lane 1 (US5, T031–T037): command surface — registry data + generated output.
- Lane 2 (US6, T038–T043): concurrency, heartbeat, loop detection, chunking, lane exclusion, dispatch refusal.
- Lane 3 (US7, T044–T050): release machinery.
- Lane 4 (US8, T051–T054): Jev J-02/J-12, test types, P4 residuals.

Lanes touch disjoint paths (`actions/`, `scripts/hooks/` + `scripts/dispatch_stamp.sh`, `scripts/release/` + `scripts/fastcycle/` + `scripts/sync/` + `scripts/labels/`, `scripts/jev/` + `config/`) so the §11.4.176 claim registry can hand each lane to a separate track without a lock.

### Phase H — US9 documentation verdicts (T055–T056) — parallel with G
The P5 instrument depends on gates landed in G, so its re-run is the last action
of the lane it can reach; the repairs (T056) can start immediately.

### Phase I — US10 mission closure (T057) — after release
LIVE `llm_catalog` run; deferred by mission ordering.

### Phase J — Release & delivery (T058–T060)
Full suite on the candidate fingerprint (§11.4.40), one artifact promoted
(§11.4.264), push to every upstream with read-back (§11.4.299), and the
traceability re-check that closes the spec.

## Delivery rules that shape the plan

1. **Evidence before assertion.** No task is "done" from the tracker's word. Rows
   028/029/030 are the canonical example: the tracker says `Implemented`, the
   archaeology held them `unfinished`, and this plan keeps them open until an
   artefact path reproduces their behaviour.
2. **Absence blocks like a FAIL** (§11.4.135). A missing verdict is not a pass,
   so Phase J cannot run while any required verdict is absent.
3. **Deferral is a first-class terminal state** only with a named blocker, an
   unblock condition and a carrier task — never "later" (§11.4.302).
4. **One writer per file set.** The four Phase-G lanes are partitioned by path so
   no two run concurrently in the same file (§11.4.119/§11.4.176).
5. **Nothing re-tasks delivered work.** Where a P4 report already built an
   instrument, the task is to *use and extend* it, and the plan says which.

## Complexity Tracking

> No Constitution Check violations are claimed, so this table records the two
> decisions a reviewer is most likely to question, and why the simpler
> alternative was rejected.

| Decision | Why needed | Simpler alternative rejected because |
| --- | --- | --- |
| One FR per P1 row (45 FRs, not ~12 themes) | the operator's requirement is that **nothing is silently dropped**; a themed FR would absorb 3–5 rows and make an individual drop invisible | themed FRs read better but cannot prove 40/40 coverage; the traceability table is the proof |
| Phases C/D/E run in parallel while F waits | C touches `scripts/custody/` and `scripts/audit/`; D touches governance text + corpus gates; E touches `scripts/hooks/` and `docs/requests/` — disjoint; F's PR merges must be custody-backed | strictly sequential delivery would roughly triple wall-clock for no evidential gain (§11.4.230(A)) |

## Constitution Check — re-evaluation after Phase 1 design

Re-checked against the drafted spec/tasks: all rows above still PASS. Two
refinements: (a) FR-003's review substrate may require the §11.4.209(A) Sonnet
fallback, which must be *recorded as a fact*, not assumed — the task says so;
(b) FR-013's live arm may be unmeasurable today, and the task requires the honest
`UNCONFIRMED` rather than an inferred improvement (§11.4.6).
