# Spec 002 is ready — the blocker is fixed, the spec is landed, plan and tasks are the next two commands

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T13:52:00Z |
| Status | active |
| Spec | [`specs/002-v77-efficiency-closure/spec.md`](../../../specs/002-v77-efficiency-closure/spec.md) |
| Measured at | HEAD `94518e84` (branch `main`), 2026-12-07T13:35–13:52Z |
| Blocking prerequisite | **CLOSED** — `.specify/feature.json` exists and is tracked |

## 1. Verdict in one paragraph

GAP **C1** of [`SPECKIT_STATE.md`](SPECKIT_STATE.md) §10 is **closed**: `.specify/feature.json` now exists, pins `specs/002-v77-efficiency-closure`, and has been narrowly **un-ignored** in `.specify/.gitignore` so it is a tracked file rather than per-checkout state — which is what makes the fix survive a fresh clone instead of recurring after every `git clone`. With the pointer in place, `check-prerequisites.sh` resolves the feature (it hard-errored before), `setup-tasks.sh` now fails only for the *correct* reason (no `plan.md` yet, "run /speckit-plan first"), and the SpecKit chain is unblocked through `specify` (minted `FEATURE_NUM=002`) and `plan`. The spec itself is written and carries all three mandatory template sections plus five independently testable user stories, 27 functional requirements and 9 success criteria. **No `plan.md` and no `tasks.md` exist yet, deliberately** — they are the next two commands (§3).

## 2. The evidence, quoted from the live run

### 2.1 The blocker file exists and is a *pinned*, *tracked* pointer

```text
$ cat .specify/feature.json
{"feature_directory":"specs/002-v77-efficiency-closure"}

$ git check-ignore -v .specify/feature.json
.specify/.gitignore:15:!feature.json	.specify/feature.json
$ echo $?
0                     # the matching rule is the NEGATION — the path is NOT ignored

$ git add --dry-run .specify/feature.json
add '.specify/feature.json'
```text

The un-ignore is **narrow and commented**: `.specify/.gitignore` keeps every other rule
(`extensions/*/local-config.yml`, `extensions/.cache/`) as-is and adds a six-line rationale above
`!feature.json` naming GAP C1, §11.4.30 (a 40-byte pin is not a build derivative) and the re-pin
expectation.

### 2.2 `check-prerequisites.sh` now resolves the feature — the exact command that failed before

```text
$ bash .specify/scripts/bash/check-prerequisites.sh --json --paths-only
{"REPO_ROOT":"/home/milosvasic/Projects/constitution","BRANCH":"002-v77-efficiency-closure",
 "FEATURE_DIR":"/home/milosvasic/Projects/constitution/specs/002-v77-efficiency-closure",
 "FEATURE_SPEC":"/home/milosvasic/Projects/constitution/specs/002-v77-efficiency-closure/spec.md",
 "IMPL_PLAN":"/home/milosvasic/Projects/constitution/specs/002-v77-efficiency-closure/plan.md",
 "TASKS":"/home/milosvasic/Projects/constitution/specs/002-v77-efficiency-closure/tasks.md"}
$ echo $?
0
```text

Before the fix the same call printed
`ERROR: Feature directory not found. Set SPECIFY_FEATURE_DIRECTORY or run the specify command to
create .specify/feature.json.` (`SPECKIT_STATE.md` §10). That error is gone.

### 2.3 `setup-tasks.sh` now fails for the *correct* reason, not the blocker

```text
$ bash .specify/scripts/bash/setup-tasks.sh --json
ERROR: plan.md not found in /home/milosvasic/Projects/constitution/specs/002-v77-efficiency-closure
Run /speckit-plan first to create the implementation plan.
$ echo $?
1
```text

`Feature directory not found` → `plan.md not found` is the difference the blocker fix bought: the
script now reaches the plan stage of its own ordering instead of stopping at path resolution.

### 2.4 `specify` minted the number and the toolchain is healthy

```text
$ bash .specify/scripts/bash/create-new-feature.sh --dry-run --json --short-name "v77-efficiency-closure" "…"
{"BRANCH_NAME":"002-v77-efficiency-closure","SPEC_FILE":"/home/milosvasic/Projects/constitution/specs/002-v77-efficiency-closure/spec.md","FEATURE_NUM":"002","DRY_RUN":true}

$ bash .specify/scripts/bash/create-new-feature.sh --json --short-name "v77-efficiency-closure" "Mission v77: decidable delivery efficiency and open-backlog closure"
{"BRANCH_NAME":"002-v77-efficiency-closure","SPEC_FILE":"/home/milosvasic/Projects/constitution/specs/002-v77-efficiency-closure/spec.md","FEATURE_NUM":"002"}
$ echo $?
0

$ specify check
…
Specify CLI is ready to use!
$ echo $?
0
```text

No git branch was created (§11.4.288): `create-new-feature.sh` only computes `BRANCH_NAME`, and
`git status` shows `specs/002-v77-efficiency-closure/` as the only new spec state on `main`.

### 2.5 The spec's own shape, measured

```text
$ wc -l specs/002-v77-efficiency-closure/spec.md
294 specs/002-v77-efficiency-closure/spec.md
$ grep -cE '^- \*\*FR-[0-9]{3}\*\*' specs/002-v77-efficiency-closure/spec.md
27
$ grep -cE '^- \*\*SC-[0-9]{3}\*\*' specs/002-v77-efficiency-closure/spec.md
9
$ grep -cE '^### User Story' specs/002-v77-efficiency-closure/spec.md
5
$ python3 … # every markdown link fragment resolves against the file's own headings
links 16 bad 0
```text

## 3. Exact next commands

Run them **in this order, from the repository root**. Nothing about spec 002 needs `SPECIFY_FEATURE_DIRECTORY`
exported any more — `.specify/feature.json` supplies it.

```bash
cd /home/milosvasic/Projects/constitution

# ── 0. (one-time, once the conductor approves the commit) make the blocker fix durable for clones
git add .specify/.gitignore .specify/feature.json
git commit -m "specify(v77): pin spec 002 and track .specify/feature.json — closes GAP C1"
#    Until this commit exists the fix is only true for THIS checkout.

# ── 1. PLAN  (copies the resolved plan-template; SKIPS if plan.md already exists)
bash .specify/scripts/bash/setup-plan.sh --json
#    → {"FEATURE_SPEC":…,"IMPL_PLAN":…/plan.md,"FEATURE_DIR":…,"BRANCH":"002-v77-efficiency-closure"}
#    then fill plan.md: Summary, Technical Context, Constitution Check,
#    Execution Strategy (TDD Requirements / Parallel Execution Opportunities /
#    Human Checkpoints / Review Gates), Complexity Tracking.
#    ANSWER THE SPEC'S OPEN QUESTIONS Q1 (the 36-item predicate) AND Q5 (condition-3 ownership)
#    in the plan or before it — Q2/Q3/Q6/Q7 may be carried into the plan as recorded decisions.

# ── 2. TASKS  (returns the template path AND its content inline)
bash .specify/scripts/bash/setup-tasks.sh --json
bash .specify/scripts/bash/resolve-template.sh tasks-template > specs/002-v77-efficiency-closure/tasks.md
#    then fill phases/markers: Phase 1 Setup → Phase 2 Foundational →
#    one phase per user story (P1 US1 first) → Polish.
#    The after_tasks superspec hook is OFFERED at this point (optional: true):
#      specify event run speckit.superspec.tasks after_tasks 120

# ── 3. GATE  (the pre-implement gate: succeeds only once plan.md + tasks.md both resolve)
bash .specify/scripts/bash/check-prerequisites.sh --json --require-tasks --include-tasks
```text

Optional, only when the session has the Claude-Code skill layer (Route A — see `SPECKIT_STATE.md` §11):

```text
/speckit-specify                     # already done via the scripts (Route B)
/speckit-plan
/speckit-tasks
```text

`setup-plan.sh` **will not overwrite an existing `plan.md`** — it reports
`Plan already exists …, skipping template copy`. That makes step 1 safe to re-run, and it also means a
re-run will never refresh a stale plan.

## 4. What the spec encodes (one line each)

| Group | Requirements | Encodes |
| --- | --- | --- |
| A | FR-001…FR-004 | Efficiency **condition 1** — every commit advances a tracked item, enforced at a seam, landing `CM-COMMIT-NAMES-ROADMAP-ITEM` (`OWED-GATE-175`) after removing its recorded blocker (no in-repo Roadmap manifest) |
| B | FR-005…FR-007 | **Condition 2** — a completed task moves its item in the **same** commit, checked against `item_history` by sha, class `task-complete-without-item-move` |
| C | FR-008…FR-011 | **Condition 3** — no generated artefact outside the sync wrapper; completes the in-flight `config/generated_artifacts.tsv` mechanism and lands `CM-GENERATED-ARTIFACTS-SINGLE-WRITER` |
| D | FR-012…FR-014 | **Condition 4** — a diagnosis lands as `{gate, test, deferral}`, links to the canonical row (§11.4.214), prose-only diagnoses refused |
| E | FR-015…FR-019 | The **backlog queue** — generated baseline partitioning every non-terminal item into `RELEASE-BLOCKING` / `REAL-WORK`, release-blocking first, closure criterion or `NEEDS-CLOSURE-CRITERION`, monotone-decreasing |
| F | FR-020…FR-023 | The **gate-deferral burn-down** — 451 rows to `{IMPLEMENTED, RETIRED, DEFERRED}`, 12 vanished names cited, `unimplemented=0 baseline=0 fails=0` |
| G | FR-024…FR-027 | **Reporting** — violations counted per condition with shas, control-needled instruments, wrapper-regenerated, four-layer coverage each |

User stories: **US1 P1** closure-disciplined commits · **US2 P2** ranked decidable backlog ·
**US3 P3** derivatives leave the agent's hands · **US4 P4** a defect is diagnosed once ·
**US5 P5** gate deferrals burn down. Each carries its own independent test, so any one can ship alone.

## 5. Numbers the spec uses, and where each came from

| Figure | Value | Source (measured, not quoted from memory) |
| --- | --- | --- |
| Efficiency audit window | 85 commits / 39 `fix` / 0 closures / 546→546 / 104 stranded | `docs/findings/efficiency_audit_v77.md` §1 |
| Non-terminal items | **535** (Task 386 · Bug 130 · Feature 19) | `select count(*) … current_location='Issues'`, HEAD `94518e84` |
| Items with a closure criterion | **0 of 535** | same query |
| Programme framing | **499 REAL-WORK + 36 RELEASE-BLOCKING = 535** | conductor's framing; the arithmetic reproduces **exactly**, the *predicate* does not yet (measured `High/high` severity = 40) → Open Question **Q1** |
| Registered gate deferrals | **451** rows | `scripts/gates/gate_ledger_deferrals.tsv`, comments excluded |
| Gate ledger verdict | **FAIL** — `LEDGER: unimplemented=2 baseline=0 fails=12` | `bash scripts/gates/cm_gate_ledger_ratchet.sh` |
| Vanished gate names owing a citation | **12** (`CM-CLOSURE`, `CM-COVENANT-114-{163,177,214,216,230,239,254,257,262}`, `CM-EVIDENCE-LAYER-MATCH-108`) | same run's `LEDGER-FAIL` lines |

## 6. Open items carried forward (nothing silently dropped)

| # | Item | Owner | Why it matters now |
| --- | --- | --- | --- |
| **C1-commit** | The `.specify/.gitignore` + `.specify/feature.json` change is **uncommitted** | conductor | The blocker is fixed for this checkout only until it lands; §3 step 0 |
| **Q1** | The predicate selecting the **36** release-blocking items is unpinned | operator decision (§11.4.66) or FR-015's driver | FR-016/FR-017 cannot be tested until it exists |
| **Q5** | Condition 3's registry + helper library are being written by a **concurrent work-stream** (`config/generated_artifacts.tsv` and `scripts/gates/lib/generated_artifact_causality.py` untracked at the measured HEAD; the gate site `scripts/gates/cm_generated_artifacts_single_writer.sh` **absent**, and its name registered in neither implementations nor deferrals) | conductor | Two agents minting rival mechanisms is exactly §11.4.227's failure; the plan must name one owner |
| **Q2/Q3/Q6/Q7** | Adoption fence, deferral-registry authority, item-reference primary location, the doc-sync entry point | plan | Carried as recorded decisions, not guesses |
| — | `docs/mission/README.md` has **0** `v77` entries | owed (§11.4.212) | This note and its v77 siblings are orphans from the mission index |
| — | HTML/PDF twins of this note | owed (§11.4.65) | Not generated in this pass |

## 7. Honest boundary (§11.4.6)

- **"Specify accepts it" is evidenced by the four commands in §2**, not by a validator: `specify` 1.0.7.dev0
  exposes no `validate`/`lint` subcommand (measured from `specify --help`), so acceptance means
  *the toolchain minted the number, resolved the feature, and read the file as `FEATURE_SPEC`*. No claim
  beyond that is made.
- **`check-prerequisites.sh --json --require-tasks --include-tasks` still FAILS today**, correctly: there
  are no `tasks.md` yet. It is listed in §3 as the gate to run *after* plan and tasks, never as evidence now.
- **No plan, no tasks, no brainstorm session.** The spec's `Brainstorm Log` section is empty by design; the
  content was derived from measured artefacts, and `/speckit.superspec.brainstorm 002` remains optional.
- **The §2 counts move while agents work** (the open total changed `546 → 535` inside the discovery window).
  They are stamped with HEAD and time so a reader can tell a stale number from a current one, and FR-015
  makes the baseline generated precisely because a prose number cannot stay true.
- **Three pi-lens markdown findings remain** on the spec (`MD060`, a table-style rule, 8 occurrences); the
  13 genuinely-broken ToC fragments (`MD051`) were fixed and re-measured to `links 16 bad 0`. Nothing in
  the file's structure is ragged: a table-column audit found no ragged table.
