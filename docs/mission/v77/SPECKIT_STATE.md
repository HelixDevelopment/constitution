# v77 SPECKIT STATE — the exact SpecKit / Superspec state on which the v77 plan must be built

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T12:40:19Z |
| Status | active |

## Table of contents

- [1. Verdict in one paragraph](#1-verdict-in-one-paragraph)
- [2. How this was measured (re-runnable)](#2-how-this-was-measured-re-runnable)
- [3. Verified versions and wiring](#3-verified-versions-and-wiring)
- [4. Template-layer resolution — what actually gets copied](#4-template-layer-resolution--what-actually-gets-copied)
- [5. Spec 001 — the tally, measured from the checkboxes](#5-spec-001--the-tally-measured-from-the-checkboxes)
- [6. What 001 is actually FOR](#6-what-001-is-actually-for)
- [7. Are 001's 60 tasks still right work?](#7-are-001s-60-tasks-still-right-work)
- [8. Hook wiring — what fires, when, and what it injects](#8-hook-wiring--what-fires-when-and-what-it-injects)
- [9. Do superspec hooks fire for a NEW spec (002)?](#9-do-superspec-hooks-fire-for-a-new-spec-002)
- [10. The one blocking prerequisite: `.specify/feature.json`](#10-the-one-blocking-prerequisite-specifyfeaturejson)
- [11. Ready-to-run command sequence for spec 002](#11-ready-to-run-command-sequence-for-spec-002)
- [12. GAPs carried into v77](#12-gaps-carried-into-v77)
- [13. Honest boundary (§11.4.6)](#13-honest-boundary-1146)

## 1. Verdict in one paragraph

The SpecKit toolchain is **verified consistent and ready**: `specify` 1.0.7.dev0 on `PATH` matches `.specify/init-options.json` exactly, `specify check` exits 0, and the **superspec** bridge (v1.0.2, submodule `c20ac6c`, symlinked into `.specify/extensions/`) is **installed, enabled, and owns the top layer of all five template stacks** — so anything generated now carries Superspec's brainstorm section and `[TDD]`/`[REVIEW]`/`[SUBAGENT]` markers without anyone remembering to add them. Exactly **one** spec exists (`specs/001-v74-production-readiness`): **60 tasks, 0 done, 60 open, 13 phases**, and it is **not stale by intent but stale by measurement** — its premises hold where they are structural (the 65-item custody ratchet, the missing `agent_caps.conf` / `dispatch_stamp.sh` / `heartbeat/` / six unregistered commands, the single-heading-per-`§11.4.30x` corpus) and have **drifted where they quote counts** (`gate_ledger_deferrals.tsv` is 451 non-comment rows, not 634; `OWED-GATE-191` 131 not 137; `OWED-GATE-192` 198 not 266), so the executor must re-baseline those numbers rather than fail its own acceptance line. Three constraints bound the v77 plan: **(C1)** `.specify/feature.json` is **absent and gitignored** — every `setup-plan.sh` / `setup-tasks.sh` / `check-prerequisites.sh` call fails today until the feature directory is pinned, so the `specify` step is a hard prerequisite for `plan`; **(C2)** the `/speckit.*` **command layer is Claude-Code-only** (`.claude/skills` 15 speckit skills, `.pi/skills` 0, `.opencode/skills` 0), so a non-Claude session must drive **Route B** (scripts + CLI) — which is fully harness-agnostic and is the route this document verifies end to end; **(C3)** the six Superpowers skills superspec detects are **absent at its detection paths** (`.agents/skills/`, `~/.agents/skills/`) but **present in-tree** at `submodules/skill-doctor/skills/`, so the bridge runs in documented **fallback mode** for a one-line-path reason that v77 can close deliberately rather than by accident.

## 2. How this was measured (re-runnable)

Every number below came from a live probe on this checkout at HEAD `59b50c778961f25ea44ec5d4e7ce68f6b5ec415f` (branch `main`, 1 untracked file `config/full_suite_mutation_cursor.json`), not from a document and not from memory. Nothing was written except this file.

```bash
cd /home/milosvasic/Projects/constitution

specify --version                                  # 1.0.7.dev0
specify check                                      # exit 0 ("Specify CLI is ready to use!")
specify extension list                             # superspec v1.0.2, Enabled, 5 commands, 3 hooks
specify integration status                         # WARNING: 6 modified managed files
for t in spec-template plan-template tasks-template checklist-template constitution-template; do
  specify preset resolve "$t"                      # every one → extension:superspec v1.0.2
done
specify artifact list --json                       # 38 artifacts; 3 hook:* entries, all "additive"
cat .specify/extensions.yml                        # 3 hooks + settings.auto_execute_hooks: true
git -C submodules/superspec log -1 --format='%H %d'   # c20ac6c… (tag: v1.0.2)
ls specs/                                          # 001-v74-production-readiness ONLY
grep -cE '^\s*-\s*\[[ xX]\]' specs/001-*/tasks.md  # 60
grep -cE '^\s*-\s*\[[xX]\]'  specs/001-*/tasks.md  # 0
grep -cE '^\s*-\s*\[ \]'     specs/001-*/tasks.md  # 60
grep -nE '^## Phase' specs/001-*/tasks.md          # 13 phases
bash .specify/scripts/bash/create-new-feature.sh --dry-run --json --short-name "v77-plan" "probe"
                                                   # FEATURE_NUM 002, SPEC_FILE specs/002-v77-plan/spec.md
bash .specify/scripts/bash/setup-tasks.sh --json   # ERROR: Feature directory not found (see §10)
```text

Two CLI quirks, recorded so they are never misread as failures:

- `specify artifact list` **exits 2 without `--json`** (`specify artifact requires --json for now; text output is not yet implemented.`). The `--json` form exits 0.
- `specify preset list` prints `No presets installed.` — that is **correct and expected** here, not a fault. The extension layer supplies the templates (see §4).

## 3. Verified versions and wiring

| Item | Measured value | How |
| --- | --- | --- |
| `specify` CLI | **1.0.7.dev0** at `~/.local/bin/specify` (uv tool `specify-cli`) | `specify --version` |
| `.specify/init-options.json` | `speckit_version: 1.0.7.dev0`, `ai: claude`, `ai_skills: true`, `feature_numbering: sequential`, `script: sh`, `here: true` | `cat` |
| Version agreement | CLI **==** recorded version, so scripts and CLI cannot silently disagree | comparison |
| Toolchain health | `specify check` → **exit 0** | run |
| Extension | **superspec** "Superpowers Bridge" **v1.0.2**, `enabled: true`, `priority: 10`, **5 commands**, **3 hooks** | `specify extension list` |
| Extension source | `.specify/extensions/superspec` is a **tracked symlink** (git mode `120000`, blob `c728be6`) → `submodules/superspec` | `git ls-files -s`, `readlink -f` |
| Submodule `superspec` | HEAD `c20ac6c1ba069cc9a72dacb8044b7b193d3dde81`, **tag `v1.0.2`**, branch `main`, working tree clean | `git log`, `git status` |
| Registry | `.specify/extensions/.registry`: v1.0.2, `source: local`, enabled, priority 10, 5 commands registered for `claude`, `registered_skills: []`, installed 2026-12-05T22:06:04Z | `cat` |
| Integration | **`claude` only** — `default_integration: claude`, `installed_integrations: ["claude"]`, `invoke_separator: "-"` | `.specify/integration.json` |
| Integration status | **WARNING** — `Modified managed files: 6`, `Missing: 0`, `Invalid manifest paths: 0` | `specify integration status` |
| Workflow | `speckit` "Full SDD Cycle" v1.0.1: specify → gate → plan → gate → tasks → implement | `.specify/workflows/speckit/workflow.yml` |
| Scripts | 6 in `.specify/scripts/bash/`: `create-new-feature`, `setup-plan`, `setup-tasks`, `check-prerequisites`, `resolve-template`, `common` | `ls` |
| Command skills | `.claude/skills` **27 entries, 15 of them speckit** (10 core + 5 superspec) | `ls` |
| Other harnesses | `.pi/skills` 11 (**0** speckit) · `.opencode/skills` 12 (**0**) · `.agents/skills` **0** · `.kimi-code/skills` **0** | `ls` |
| `superpowers.yml` | **absent** → superspec detection has never been persisted | `ls` |

## 4. Template-layer resolution — what actually gets copied

`specify preset resolve <name>` reports the **top** layer that wins. Measured for all five:

| Template | Winning layer |
| --- | --- |
| `spec-template` | `extension:superspec v1.0.2` |
| `plan-template` | `extension:superspec v1.0.2` |
| `tasks-template` | `extension:superspec v1.0.2` |
| `checklist-template` | `extension:superspec v1.0.2` |
| `constitution-template` | `extension:superspec v1.0.2` |

The resolution order the scripts implement (`.specify/scripts/bash/common.sh:610` `resolve_template_content`) is: **project overrides** (`.specify/templates/overrides/<name>.md`) → **installed presets** (`.specify/presets/`, sorted by `.registry` priority) → **extension layers** → **core** `.specify/templates/<name>.md`. Measured: `.specify/presets` **does not exist** and `.specify/templates/overrides` **does not exist**, so for this checkout the real stack is **extension (superspec) → core**, and the extension's file is the one in force.

Consequence a v77 plan can rely on: `specs/002-*/tasks.md` generated from the stack arrives with the Superspec task-format, `[P]`/`[TDD]`/`[REVIEW]`/`[SUBAGENT]` marker vocabulary, a "Superpowers Execution" section with a per-marker discipline table and a checkpoint protocol; `specs/002-*/spec.md` arrives with an **Open Questions** section and a **Brainstorm Log**; `plan.md` arrives with **Execution Strategy** (TDD Requirements / Parallel Execution Opportunities / Human Checkpoints / Review Gates).

**One inconsistency worth knowing before it bites.** `speckit.superspec.tasks` (the `after_tasks` hook command) instructs reading the template at the **core** path `.specify/templates/tasks-template.md` (`.specify/extensions/superspec/commands/tasks.md`, step 2), not the resolved stack. The resolved stack is what `setup-tasks.sh` / `speckit.tasks` uses. So the hook's own re-read sees the **core** template while its sibling writes from the **extension** one. They agree on structure but not byte-for-byte; do not treat the hook's re-read as verification of the generated file's shape.

## 5. Spec 001 — the tally, measured from the checkboxes

`specs/001-v74-production-readiness/` — the only feature directory in `specs/`.

| File | Present |
| --- | --- |
| `spec.md` (32.5K) | yes |
| `plan.md` (15.5K) | yes |
| `tasks.md` (31.2K) | yes |
| `research.md` (8.9K) | yes |
| `checklists/` | **absent** |
| `contracts/`, `data-model.md`, `quickstart.md` | **absent** |
| `progress.yml` (superspec progress record) | **absent** |

| Tally | Value |
| --- | --- |
| Task checkbox lines | **60** |
| Unique task ids `T001`…`T060` | **60** (no gaps, no duplicates) |
| Done `[x]` | **0** |
| Open `[ ]` | **60** |
| Phases (`## Phase N`) | **13** |
| `[P]` markers | **37** |
| `[TDD]` / `[REVIEW]` / `[SUBAGENT]` markers | **0 / 0 / 0** |
| Functional requirements `FR-001…FR-045` | **45** (45 unique) |
| Success criteria `SC-001…SC-012` | **12** |
| User stories | **10** (US1–US3 P1, US4–US7 P2, US8–US10 P3) |

**State: spec + plan + tasks + research complete; execution NOT STARTED (0/60).** Because `progress.yml` is absent, `/speckit.superspec.status` falls back to file inference: `tasks` reads done, `execute` reads 0/60.

The **zero** `[TDD]`/`[REVIEW]`/`[SUBAGENT]` markers are diagnostic, not cosmetic: 001's task list carries SPEC-format markers (`[SETUP]`, `[FOUND]`, `[US1]`…`[US10]`, `[REL]`, `[P]`) and encodes its TDD/review obligations in **prose per task** ("**Accept** … **paired §1.1 mutation** … **Verify** an independent reader") instead of Superspec markers. So 001's `tasks.md` was **not** produced through `speckit.superspec.tasks`; the discipline is present, the marker vocabulary is not. A v77 execution driver that keys off `[TDD]`/`[SUBAGENT]` would silently treat every 001 task as unmarked — worth deciding explicitly rather than discovering at runtime.

### The 13 phases, verbatim

| # | Phase heading | Tasks |
| --- | --- | --- |
| 1 | `Phase 1: Setup (Shared Infrastructure)` | T001–T004 |
| 2 | `Phase 2: Foundational (Blocking Prerequisites)` | T005–T009 |
| 3 | `Phase 3: User Story 1 — A completion claim is provable, not asserted (Priority: P1) 🎯 MVP` | T010–T016 |
| 4 | `Phase 4: User Story 2 — The corpus says what it means and means one thing (Priority: P1)` | T017–T023 |
| 5 | `Phase 5: User Story 3 — No operator requirement is lost, no issue state stale (Priority: P1)` | T024–T026 |
| 6 | `Phase 6: User Story 4 — Every pull request reviewed and merged (Priority: P2)` | T027–T030 |
| 7 | `Phase 7: User Story 5 — The command surface exists out of the box (Priority: P2)` | T031–T037 |
| 8 | `Phase 8: User Story 6 — Concurrency and loops bounded and observable (Priority: P2)` | T038–T043 |
| 9 | `Phase 9: User Story 7 — Release machinery produces evidence (Priority: P2)` | T044–T050 |
| 10 | `Phase 10: User Story 8 — Domain closures (Priority: P3)` | T051–T054 |
| 11 | `Phase 11: User Story 9 — Documentation obligations carry a verdict (Priority: P3)` | T055–T056 |
| 12 | `Phase 12: User Story 10 — Mission closure runs LIVE (Priority: P3)` | T057 |
| 13 | `Phase 13: Release & Delivery` | T058–T060 |

(`### Phase dependencies` is an H3 inside "Dependencies & Execution Order", not a 14th phase.)

## 6. What 001 is actually FOR

001 is **not a product feature**. It is the **execution plan for the unfinished operator requirements of the previous mission (v74)** — the audit artefact that turns "the system claims it is production-ready" into "each claim resolves to a proof or a tracked debt". Its own framing: *"This feature IS verification infrastructure, so §11.4.224 (test-first) and §11.4.4(b) (four layers) bind every task that writes executable code. A task with no test is a task whose claim cannot be checked."*

The ten user stories are ten **classes of unproven claim**, ordered so that proof machinery precedes the claims that depend on it:

1. **US1 (P1, MVP)** — "a completion claim is provable, not asserted": shrink the §11.4.146(D3)/§11.4.135 custody ratchet with real guards, close the §11.4.209 review debt, and make §11.4.239–.262 mechanically resolvable rather than prose. This is the MVP because it is the anchor the other nine stories borrow credibility from.
2. **US2 (P1)** — "the corpus says what it means and means one thing": one anchor per number, no phantom citations, no undefined predicates (`§11.4.227` block integrity).
3. **US3 (P1)** — "no operator requirement is lost, no issue state stale": the §11.4.210 request-capture hook, the §11.4.300 items→Issues mirror declaration, the §11.4.283 token-efficiency arm.
4. **US4 (P2)** — the open-PR backlog merged or reasoned, plus the `R_max` (NO-GO r5) escalation as an honest decision packet rather than a silent stall (§11.4.276(E)(3)).
5. **US5 (P2)** — the six missing operator commands (`/deblock`, `/solo`, `/continue`, `/check_progress`, `/create_command`, `/report_issue`) plus generated help/autocompletion from `actions/registry.yaml`.
6. **US6 (P2)** — concurrency caps, an event-driven heartbeat, a declared endless-loop bound, session chunking, lane tool exclusion, and `dispatch_stamp.sh` refusing a dispatch without `class=`.
7. **US7 (P2)** — release machinery that prints the set it reasoned over, a regenerable release-progress doc, real-time forge watching, the model-label switch verified OFF by default, split release/debug trees, and a new operator setup prompt.
8. **US8 (P3)** — domain closures: Jev response-class gating + `decisions.jsonl` cap, the per-test-type coverage table, and the three residual lists driven to terminal.
9. **US9 (P3)** — the doc-material audit: 7 `NOT-RUN` and 2 `FAIL` obligations to verdicts, and 3 `PASS-VACUOUS` repaired so they can fail when mutated.
10. **US10 (P3)** — the mission's own LIVE exit test (constitution pinned against `llm_catalog`, §11.4.200 read-back).

Phases 1–2 exist so that **every later claim is measured against a captured "before"** (T001–T004) and leans on one shared set of instruments (T005–T009). Phase 13 is the release seam: full retest (§11.4.40), one promoted artifact pushed to every upstream with per-upstream read-back (§11.4.264/§11.4.299), and a traceability re-check (45/45 FRs cited, 40/40 P1 rows mapped).

## 7. Are 001's 60 tasks still right work?

**Verdict: the work is right; the numbers inside the acceptance lines are stale.** 001 has **0 of 60 done**, so none of it is history — but several tasks carry measured premises that have since drifted, and a faithful executor would fail its own acceptance line while doing the right thing. This section records what was re-measured, so the v77 plan can either re-baseline 001 or supersede the drifted lines explicitly.

### 7a. Premises re-measured TRUE (the tasks stand as written)

| Task | Premise | Measured now |
| --- | --- | --- |
| T001 | `scripts/extensions/validate_bridge.sh` exists | **PRESENT** |
| T002/T010–T013 | the custody ratchet is a real 65-item brownfield set | `config/custody_ratchet.tsv` → **65** `CON-` id rows |
| T006 | the sweep registry exists to be appended to | `config/constitution_rules_sweep.tsv` **PRESENT** |
| T013 | `config/custody_ratchet_exited.tsv` does not yet exist (T013 creates it) | **ABSENT** (consistent) |
| T020 | does `§12.9` still have a heading? | **YES** — `### §12.9 …` at `Constitution.md:10350`, so CON-615 closes **by citing a locator**, no authoring needed |
| T021 (corpus half) | one heading per `§11.4.30x` | **TRUE** — `.300 .301 .302 .303 .304` each appear **exactly once**; the double-claim is already resolved in the text |
| T024 | `scripts/hooks/request_capture.sh` does not exist | **ABSENT** (real work) |
| T025 | `.workable-items-sync.yaml` does not exist | **ABSENT** (real work) |
| T031–T036 | the six commands are not registered | `actions/registry.yaml` has **23** actions; **none** of `deblock`, `solo`, `continue`, `check_progress`, `create_command`, `report_issue`/`issue` is among them |
| T038 | `config/agent_caps.conf` does not exist | **ABSENT** |
| T039 | `scripts/heartbeat/` does not exist | **ABSENT** |
| T043 | `scripts/dispatch_stamp.sh` does not exist | **ABSENT** |
| T051–T054 | `scripts/jev/`, `scripts/release/`, `scripts/fastcycle/` exist to be extended | all **PRESENT** |
| T060 | 45 FRs / 12 SCs / 10 stories | **45 / 12 / 10** — exact |

### 7b. Premises re-measured DRIFTED (re-baseline before executing)

| Task | Text states | Measured now | Consequence |
| --- | --- | --- | --- |
| **T005** | `gate_ledger_deferrals.tsv` = **634 rows**; 137 on `OWED-GATE-191`; 266 on `OWED-GATE-192` | **451** non-comment rows; `OWED-GATE-191` **131**; `OWED-GATE-192` **198** | T005's acceptance ("enumerates 634 rows with zero unclassified") would **FAIL an honest implementation**. Re-baseline to the live counts, or make the acceptance assert *"every non-comment row classified, count printed and equal to the file's own line count"* instead of a literal. |
| **T021** (PR half) | PRs 48 and 49 double-claim an anchor and need triage | corpus already single-headed per number; **PR state not measured** (needs a platform read) | The corpus half is done; only the PR half remains, and it must be measured live before it is planned. |

### 7c. Two scope facts a v77 plan must decide, not inherit by accident

1. **001's `tasks.md` is not Superspec-marked** (0 `[TDD]`/`[REVIEW]`/`[SUBAGENT]`; §5). Any driver keyed on those markers sees zero TDD tasks in a list whose prose mandates TDD on nearly every task. Either add markers, or drive 001 from its prose contract and do not pretend the markers exist.
2. **`speckit.superspec.execute` mandates a human approval pause at every phase boundary** ("The agent MUST pause at every phase boundary and wait for explicit user approval. Never skip a checkpoint." — `commands/execute.md`). That is a deliberate design choice of the extension and it is **in tension** with this project's autonomous-loop / optimistic-done doctrine (§11.4.126, §11.4.230(D)/(E), §11.4.290). It is a **decision for the parent**, not a fact: run `speckit.superspec.execute` and accept 13 human gates on 001's 13 phases, or run the execution under the project's own loop and treat `superspec.execute` as advisory guidance only. A third, narrower conflict of the same kind: `commands/review.md` suppresses findings below **80** confidence, which cannot stand in for §11.4.134's zero-finding GO or §11.4.269's advisory-only rule — the review hook is useful input, never the verdict.

## 8. Hook wiring — what fires, when, and what it injects

`.specify/extensions.yml` (canonical, measured verbatim):

```yaml
installed:
- superspec
settings:
  auto_execute_hooks: true
hooks:
  after_tasks:
  - extension: superspec
    command: speckit.superspec.tasks      # enabled: true, optional: true, priority: 10, condition: null
  before_implement:
  - extension: superspec
    command: speckit.superspec.execute    # enabled: true, optional: true, priority: 10, condition: null
  after_implement:
  - extension: superspec
    command: speckit.superspec.review     # enabled: true, optional: true, priority: 10, condition: null
```text

**Registered in the artifact inventory** — all three, confirmed as live extension-layer `hook:*` artifacts with `"strategy": "additive"`, `"optional": true`, `"registered": true`:

- `hook:after_tasks:speckit.superspec.tasks` → `speckit.superspec.tasks`
- `hook:before_implement:speckit.superspec.execute` → `speckit.superspec.execute`
- `hook:after_implement:speckit.superspec.review` → `speckit.superspec.review`

**Exactly three events are wired, and none of them is on the specification step.** There is **no `before_specify`, no `after_spec`, no `after_plan`** hook in this checkout.

**What each hook injects (read from the extension's own command files, not remembered):**

| Hook | Command file | What it actually does |
| --- | --- | --- |
| `after_tasks` | `commands/tasks.md` (48 lines) | Re-derives the task breakdown from spec + plan + constitution, organises by Setup → Foundational → User Stories (by priority) → Polish, and **applies the marker vocabulary** `[P]` (parallel) / `[TDD]` (RED-GREEN-REFACTOR) / `[REVIEW]` (pause for review) / `[SUBAGENT]` (dispatchable), defines phase dependencies and checkpoint gates, and writes `specs/NNN-*/tasks.md`. Reads `writing-plans` if detected, else decomposes directly. |
| `before_implement` | `commands/execute.md` (59 lines) | Walks phases: `[TDD]` → RED-GREEN-REFACTOR, `[SUBAGENT]` → dispatch protocol, `[P]` → parallel launch, `[REVIEW]` → review protocol; **pauses for approval at every phase checkpoint**; flips task checkboxes as it completes them; **writes/updates `specs/NNN-*/progress.yml`**. |
| `after_implement` | `commands/review.md` (50 lines) | Reviews implementation against spec/plan/tasks/constitution: spec compliance, edge-case coverage, constitution compliance, code quality, test coverage; reports findings with confidence scores, **suppressing anything below 80**, grouped Critical > Important > Suggestion; optionally writes `specs/NNN-*/checklist-review.md`. |

**Who fires them — the mechanism, stated precisely.** The hooks are **not** auto-fired by the `specify` CLI. The CLI exposes them for an agent to consult and dispatch: `check_hooks_for_event(event_name)` is documented in the installed package as *"designed to be called by AI agents after core commands complete"*, and dispatch is the explicit `specify event run <command_name> <event_name> [timeout]` (default timeout 120 s). The generated skills encode the same contract: for an `optional: true` hook the skill **prints an offer** (`**Optional Pre-Hook** … To execute: /<command>`) and for an `optional: false` hook it must **actually invoke and await** it.

**One honest gap, and it is a naming trap.** `settings.auto_execute_hooks: true` is written into `.specify/extensions.yml` by the CLI as a **default when it normalises the config** (`get_project_config()` in `specify_cli/extensions/__init__.py` writes `{"auto_execute_hooks": True}` for a missing/empty/malformed file). A full grep of the installed CLI package for `auto_execute` returns **only those default-writing sites** — no branch reads the value. **UNCONFIRMED:** that `auto_execute_hooks: true` causes automatic execution. The behaviour that *is* evidenced is the other one: **the agent offers/logs the optional hooks and executes them when it chooses to**, and `optional: true` on all three means nothing runs unless the session acting on the skill chooses to run it. Treat "hooks are configured" as *registered and discoverable*, never as *automatically executed*.

## 9. Do superspec hooks fire for a NEW spec (002)?

**No — not at creation time.** Measured against both the config and the skills:

| Step of the 002 lifecycle | Superspec hook fires? | Why |
| --- | --- | --- |
| create the spec dir + `spec.md` (`speckit.specify`) | **NO** | the skill's pre-execution check reads `hooks.before_specify`; that key is **absent** from `.specify/extensions.yml` → "skip silently". No `after_spec` key either, so nothing fires after it. |
| `speckit.plan` | **NO** | no `after_plan` / `before_plan` key exists |
| `speckit.tasks` | **YES (offered)** — `after_tasks` → `speckit.superspec.tasks` | registered, enabled, optional, priority 10 |
| `speckit.implement` | **YES (offered, twice)** — `before_implement` → `speckit.superspec.execute`, then `after_implement` → `speckit.superspec.review` | registered, enabled, optional, priority 10 |

So for spec 002 the first superspec hook you will meet is the **`after_tasks`** one, on the **third** phase of the cycle. What it injects, concretely: the `[P]`/`[TDD]`/`[REVIEW]`/`[SUBAGENT]` marker vocabulary plus phase dependencies and checkpoint gates into `specs/002-*/tasks.md`; then `execute` adds TDD/checkpoint/`progress.yml` discipline at implement time; then `review` adds the spec- and constitution-compliance review pass at the end.

**And on 002 nothing fires for the `specify` step — which is the one step with a real trap in this checkout**: `.specify/feature.json` must be written by that step (§10). Since no `before_specify` hook exists here, **nothing will create it for you**; the value comes from the specify skill or from the operator's environment (`SPECIFY_FEATURE_DIRECTORY`).

**Because all three are `optional: true` under a Claude-Code-only integration (C2), a Pi/OpenCode session gets none of them automatically** — it has no `/speckit.*` skills at all. On that harness the hooks must be invoked as `specify event run …` or the equivalent work done by hand; nothing about them is harness-neutral except the underlying files they write.

## 10. The one blocking prerequisite: `.specify/feature.json`

**Measured now: it does not exist, and every downstream script fails because of it.**

```bash
$ bash .specify/scripts/bash/check-prerequisites.sh --json --require-tasks --include-tasks
ERROR: Feature directory not found. Set SPECIFY_FEATURE_DIRECTORY or run the specify command to create .specify/feature.json.
ERROR: Failed to resolve feature paths

$ bash .specify/scripts/bash/setup-tasks.sh --json
ERROR: Feature directory not found. Set SPECIFY_FEATURE_DIRECTORY or run the specify command to create .specify/feature.json.
```text

It is **deliberately machine-local** — `.specify/.gitignore:6` ignores `feature.json` ("Local pointer to the current feature directory. Rewritten every time you switch features, so it is per-checkout state rather than something to share."), so its absence after a clone is **correct behaviour, not corruption**. The remedy is documented in the resolution order (`common.sh`, `get_feature_paths`):

1. `SPECIFY_FEATURE_DIRECTORY` (env var, **explicit override** — and the scripts **persist it to `feature.json`** unless the caller passed `--no-persist`);
2. `.specify/feature.json` → `feature_directory`;
3. otherwise **hard error** (what we see).

**Consequence for the plan, stated as a hard ordering constraint:** the `specify` step (which writes `feature.json`) must run **before** `plan`, `tasks` or `implement`, or the session must set `SPECIFY_FEATURE_DIRECTORY` explicitly. This is why §11's step 1 is not optional ceremony: without it, steps 2–4 cannot resolve a feature directory at all — including for spec 001 if anyone tries to resume it today. Two writers of that file are evidenced: `create-new-feature.sh:383` calls `_persist_feature_json "$REPO_ROOT" "$FEATURE_DIR"` on a real (non-`--dry-run`) run, and `common.sh`'s `get_feature_paths` persists whenever `SPECIFY_FEATURE_DIRECTORY` is set (unless the caller passed `--no-persist`).

Note `check-prerequisites.sh --paths-only` is the documented read-only variant (`--no-persist` in the library) precisely so a pure path resolution never dirties the tree or overwrites a pinned value, and `create-new-feature.sh` **does not create a git branch** — verified by inspection (no `git checkout` / `git switch` / `git branch` anywhere in the script; it only computes `BRANCH_NAME`). That keeps step 1 **§11.4.288-safe**: work stays on `main`, only `specs/002-<slug>/` appears. Do not add a `before_specify` branch hook without reconciling it against §11.4.288.

## 11. Ready-to-run command sequence for spec 002

Two routes. Both resolve the **same** template stack (§4) and produce **identical** artefacts. Route A needs Claude Code; **Route B is the verified harness-agnostic path** and the one this document measured end to end.

### Route A — Claude Code skill layer (the documented path)

```text
/speckit-specify <feature description>      # step 1 — creates specs/002-<slug>/spec.md AND .specify/feature.json
/speckit-superspec-brainstorm 002           # OPTIONAL, recommended — sharpens edge cases + Open Questions
/speckit-plan                               # step 2 — plan.md from the resolved plan-template
/speckit-tasks                              # step 3 — tasks.md from the resolved tasks-template
/speckit-superspec-tasks 002                #   ↳ the after_tasks hook, when you choose to run it
/speckit-implement                          # step 4 — before_implement offers superspec-execute, after_implement offers superspec-review
/speckit-superspec-execute 002              #   ↳ optional; pauses at every phase checkpoint
/speckit-superspec-review                   #   ↳ optional; findings ≥80 confidence only
/speckit-superspec-status                   # progress + writes .specify/superpowers.yml (currently absent)
/speckit-analyze  /  /speckit-clarify       # OPTIONAL cross-artefact / ambiguity passes
```text

The skill names above are the directories actually present in `.claude/skills` (`speckit-specify`, `speckit-plan`, `speckit-tasks`, `speckit-implement`, `speckit-analyze`, `speckit-clarify`, `speckit-converge`, `speckit-checklist`, `speckit-constitution`, `speckit-taskstoissues`, `speckit-superspec-{status,brainstorm,tasks,execute,review}`). In skills-mode the invocation is `/skill:speckit-specify`; the `speckit.superspec.tasks` id in `extensions.yml` maps to `speckit-superspec-tasks` by replacing dots with hyphens.

### Route B — CLI + scripts (harness-agnostic; **verified** for numbers, schemas and failure modes)

```bash
cd /home/milosvasic/Projects/constitution

# ── 0. prove the toolchain (cheap; do it before anything writes)
specify check                       # exit 0 = ready
specify extension list              # superspec v1.0.2, Enabled, 5 commands, 3 hooks
specify integration status          # WARNING 6 modified managed files — read §12/G3 before any upgrade
for t in spec-template plan-template tasks-template; do specify preset resolve "$t"; done   # all → extension:superspec

# ── 1. CREATE SPEC 002  (writes specs/002-<slug>/spec.md AND .specify/feature.json)
#     preview first — measured output: {"BRANCH_NAME":"002-<slug>","SPEC_FILE":".../specs/002-<slug>/spec.md","FEATURE_NUM":"002","DRY_RUN":true}
bash .specify/scripts/bash/create-new-feature.sh --dry-run --json --short-name "<slug>" "<one-line description>"
bash .specify/scripts/bash/create-new-feature.sh --json          --short-name "<slug>" "<one-line description>"
#     OR, if you want the directory name to be exactly yours (the dry run above confirms 002):
export SPECIFY_FEATURE_DIRECTORY=specs/002-<slug>    # persisted to .specify/feature.json by get_feature_paths
mkdir -p "$SPECIFY_FEATURE_DIRECTORY"
bash .specify/scripts/bash/resolve-template.sh spec-template > "$SPECIFY_FEATURE_DIRECTORY/spec.md"
#     → then fill spec.md from the mode's content (user stories, Open Questions, Requirements, Success Criteria, Brainstorm Log)

# ── 2. CREATE PLAN  (setup-plan.sh copies the resolved plan-template, and SKIPS if plan.md already exists)
bash .specify/scripts/bash/setup-plan.sh --json    # → FEATURE_SPEC, IMPL_PLAN, FEATURE_DIR, BRANCH
#     edit "$FEATURE_DIR/plan.md": Summary, Technical Context, Constitution Check,
#     Execution Strategy (TDD / Parallel / Human Checkpoints / Review Gates), Complexity Tracking

# ── 3. CREATE TASKS
bash .specify/scripts/bash/setup-tasks.sh --json   # → FEATURE_DIR, TASKS_TEMPLATE + CONTENT, AVAILABLE_DOCS
bash .specify/scripts/bash/resolve-template.sh tasks-template > specs/002-<slug>/tasks.md
#     then fill phases/markers per the template (Phase 1 Setup → Phase 2 Foundational → one phase per user story → Polish)

# ── 4. EXECUTE
bash .specify/scripts/bash/check-prerequisites.sh --json --require-tasks --include-tasks
#     the pre-implement gate: succeeds only once feature.json + plan.md + tasks.md all resolve
#     then work tasks.md top-down; done = acceptance line passes + evidence captured + [ ] → [x]
#     (optionally consult/fire the two implement hooks:)
specify event run speckit.superspec.execute before_implement 120
specify event run speckit.superspec.review  after_implement  120

# ── 5. optional one-shot orchestration of the whole cycle (specify → gate → plan → gate → tasks → implement)
specify workflow run speckit --spec "<description>"
```text

**Two behaviours to rely on, measured, not assumed:**

- `setup-plan.sh` **will not overwrite** an existing `plan.md` — it reports `Plan already exists …, skipping template copy` and returns the paths. Safe to re-run; also means a re-run will not refresh a stale plan.
- `setup-tasks.sh` returns the template **content** inline (`TASKS_TEMPLATE_CONTENT`) as well as the path, so a task generator can work without a second file read; for an older script that omits it, read `TASKS_TEMPLATE` instead.

**Numbering, measured:** `feature_numbering: "sequential"` ⇒ prefix = next free 3-digit number after scanning `specs/`. Live dry run returned **`FEATURE_NUM 002`** and `SPEC_FILE …/specs/002-v77-plan/spec.md`, so **002 is the next spec** and no number is skipped or reused.

## 12. GAPs carried into v77

| # | GAP | Severity | Evidence |
| --- | --- | --- | --- |
| **C1** | `.specify/feature.json` **absent** ⇒ `setup-plan.sh` / `setup-tasks.sh` / `check-prerequisites.sh` all fail today | **BLOCKING** every phase after `specify` | §10; it is gitignored so this recurs after **every** clone |
| **C2** | `/speckit.*` command layer is **Claude-Code-only**: `.claude/skills` 15 speckit, `.pi/skills` 0, `.opencode/skills` 0, `.agents/skills` 0 | **BLOCKING** on any non-Claude harness; **non-blocking** via Route B | §3 |
| **C3** | The six Superpowers skills superspec detects are **absent at its detection paths**, so the bridge runs in documented **fallback mode** — but they are **present in-tree** at `submodules/skill-doctor/skills/` (`brainstorming`, `writing-plans`, `executing-plans`, `subagent-driven-development`, `test-driven-development`, `requesting-code-review` — all six verified present, 29 skills there) | **NON-BLOCKING**, cheap to close | §2; `.agents/skills` and `~/.agents/skills/<name>/SKILL.md` absent for all six |
| **C4** | `.specify/superpowers.yml` never written ⇒ detection is unpersisted and re-run every time | **NON-BLOCKING** | `ls` |
| **C5** | Integration carries **6 modified managed files** ⇒ `specify integration upgrade --force` would clobber local customisations | **NON-BLOCKING** if never forced | `specify integration status` → WARNING |
| **C6** | `auto_execute_hooks: true` has **no reader** found in the installed CLI ⇒ "configured" ≠ "executed" | **NON-BLOCKING**, but a claim trap | §8 |
| **C7** | `speckit.superspec.tasks` reads the **core** `tasks-template.md` while `setup-tasks.sh` resolves the **extension** one | **NON-BLOCKING** | §4 |
| **C8** | `speckit.superspec.execute` mandates a human pause at every phase boundary; `review` suppresses findings <80 confidence — the latter cannot stand in for §11.4.134 / §11.4.269 | **DECISION REQUIRED** (parent) | §7c |
| **C9** | 001's `tasks.md` carries **zero** `[TDD]`/`[REVIEW]`/`[SUBAGENT]` markers while its prose mandates the discipline | **DECISION REQUIRED** (parent) | §5 |
| **C10** | T005 quotes 634/137/266 deferral rows; live is 451/131/198 | **RE-BASELINE** before executing T005 | §7b |

## 13. Honest boundary (§11.4.6)

What this document **is**: a live, re-runnable measurement of the SpecKit/Superspec toolchain on HEAD `59b50c7`, the exact 001 tally, the 13 phase names, the hook wiring as configured *and* as registered, and a command sequence whose scripts, flags, JSON keys, exit conditions and failure modes were each read from the installed files rather than recalled.

What it is **not**, stated so nothing here is over-read:

- **Nothing in 002 exists.** No spec, plan, tasks or `feature.json` was created by this discovery pass — writing them is the next phase. The `--dry-run` touched nothing (`DRY_RUN: true`).
- **`auto_execute_hooks` behaviour is UNCONFIRMED** (§8). The evidenced contract is agent-driven offering plus `specify event run`; "true" is the CLI's written default, not a proven trigger.
- **PR 48/49/50 state was not measured** (§7b) — that needs a platform read with credentials, and assuming it would be a §11.4.6 guess.
- **`scripts/extensions/probe_bridge_layers.sh` was not re-run** in this pass, so the L1–L7 layer verdicts of the v76 report are **not** re-asserted here; this document measures the SpecKit/Superspec surface only.
- **A 001 tally of "0 done" is a measurement of checkboxes**, not a verdict that no work was done: §11.4.290 PROVISIONAL-DONE work would not appear as `[x]` unless the executor flipped it. No such claim is made either way.
- **Hook firing is described from the config + the skill/command texts.** Whether a given harness actually dispatches them in practice is harness behaviour, and C2 is the measured reason a non-Claude harness cannot.
- **Owed by other owners, not claimed here:** the README reachability link for this document (§11.4.212), its HTML/PDF twins (§11.4.65), and a `docs/mission/README.md` index entry. This pass wrote exactly one file.
