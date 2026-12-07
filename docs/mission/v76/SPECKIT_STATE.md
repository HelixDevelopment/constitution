# v76 SPECKIT STATE — the exact current state of the SpecKit / Superpowers / Superspec machinery

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T11:20:58Z |
| Status | active |

## Table of contents

- [1. Verdict in one paragraph](#1-verdict-in-one-paragraph)
- [2. How this was measured (and how to re-measure)](#2-how-this-was-measured-and-how-to-re-measure)
- [3. Bridge layer state L1–L7](#3-bridge-layer-state-l1l7)
- [4. SpecKit core — what exists](#4-speckit-core--what-exists)
- [5. Superspec bridge — installed / configured / callable](#5-superspec-bridge--installed--configured--callable)
- [6. Template override stack — proof that Superspec wins](#6-template-override-stack--proof-that-superspec-wins)
- [7. Superpowers skill detection — the load-bearing asymmetry](#7-superpowers-skill-detection--the-load-bearing-asymmetry)
- [8. Existing specs and their completion state](#8-existing-specs-and-their-completion-state)
- [9. Exact command sequence: create → plan → tasks → execute](#9-exact-command-sequence-create--plan--tasks--execute)
- [10. GAPs — blocking vs non-blocking](#10-gaps--blocking-vs-non-blocking)
- [11. What is aspirational, never claim it shipped](#11-what-is-aspirational-never-claim-it-shipped)
- [12. Honest boundary (§11.4.6)](#12-honest-boundary-1146)

## 1. Verdict in one paragraph

The SpecKit pipeline is **wired and operational**, and the Superpowers bridge is **installed, enabled and configured for Claude Code only**. `.specify/` is present and complete (v1.0.7.dev0 matching the installed `specify` CLI), the `superpowers_bridge` extension (`superspec`, v1.0.2, submodule `c20ac6c`) is registered, **Enabled**, and — verified, not assumed — owns the **top layer of all five template override stacks**, so specs/plans/tasks generated today already carry Superspec's brainstorm prompts and `[TDD]`/`[REVIEW]`/`[SUBAGENT]` markers. Exactly **one** spec exists (`specs/001-v74-production-readiness`, T001–T060, **0 done**). Three real gaps bound the execution phase: **(G1)** the integration is installed for `claude` only — `.claude/skills` holds all 15 speckit skills while `.pi/skills` holds **zero**, so from a Pi session the `/speckit.*` command layer is **not callable** (though every underlying script and CLI verb is harness-agnostic and usable); **(G2)** none of the six optional Superpowers skills Superspec looks for exist at its detection paths, so the bridge runs in **built-in fallback mode** (functional but lighter-weight) rather than full Superpowers discipline, and `.specify/superpowers.yml` was never written; **(G3)** the integration carries **6 modified managed files**, so `specify integration upgrade --force` would clobber local customisations. Nothing in the execution phase needs a tool that does not exist — but the command layer must be reached through the right harness, or through the CLI/scripts directly.

## 2. How this was measured (and how to re-measure)

Every claim below came from a live probe on this checkout, not from a document.

| Evidence | Path / command |
| --- | --- |
| Bridge layer report (authoritative) | `bash scripts/extensions/probe_bridge_layers.sh` → `qa-results/hxc159/bridge_layers/20261207T111804Z/report.json` |
| Artifact inventory | `specify artifact list --json` → 38 artifacts |
| Template stack | `specify preset resolve <template>` (all five) |
| Extension registration | `specify extension list` |
| Integration state | `specify integration list` / `specify integration status` |
| Toolchain | `specify --version` → `1.0.7.dev0`; `specify check` → exit 0 |
| Spec inventory | `ls specs/`, task checkboxes in `specs/001-*/tasks.md` |

Re-measure the whole thing in four commands:

```bash
bash scripts/extensions/probe_bridge_layers.sh          # L1–L7, writes a JSON report
specify extension list                                  # superspec enabled?
specify integration status                              # claude-only? managed-file drift?
for t in spec-template plan-template tasks-template checklist-template constitution-template; do specify preset resolve "$t"; done
```

Note one CLI quirk so it is not misread as a failure: **`specify artifact list` exits 2 without `--json`** — the message is `specify artifact requires --json for now; text output is not yet implemented.` The `--json` form exits 0.

## 3. Bridge layer state L1–L7

From the probe report of run `20261207T111804Z`:

| Layer | Verdict | Basis (measured) |
| --- | --- | --- |
| L1 Developer workstation | **PARTIAL** | carrier files **4/5** (`CRUSH.md` absent); `claude` CLI on PATH: true |
| L2 Spec-Kit core | **WIRED** | `.specify` present; `specify` on PATH; speckit skills in `.claude/skills`: **15** (`.kimi-code/skills`: 0) |
| L3 SuperSpec (orchestration) | **WIRED** | submodule checked out; `extension.yml` present; `specify extension list` shows **Enabled**; listed in `.specify/extensions.yml` |
| L4 SuperB (discipline) | **DESIGNED-ONLY** | no local `superb` directory; not installed; found only in the discovery-only community catalog |
| L5 SuperBridge MCP (execution) | **NONEXISTENT** | no MCP config references it; no such path in the tree |
| L6 Helix LLM (inference) | **PARTIAL** | 0 system-scope units, 9 user-scope; `helixllm-gateway.service` inactive |
| L7 llama.cpp RPC cluster | **NONEXISTENT** | `dependencies/LLama_CPP` absent; no `-DGGML_RPC=ON`; no `rpc-server` built |

**Reading this correctly matters.** L3 **WIRED** is the *orchestration* layer — the Superspec extension that drives the SpecKit phases. It is not an execution engine. **There is no L4/L5 software to install**: the L4 installer path is refused unconditionally by the supply-chain check absent an operator vetting record, and L5 does not exist as software at all. So "execute tasks" in this project is the **agent following `speckit.superspec.execute`**, not a bridge daemon.

## 4. SpecKit core — what exists

`.specify/` is fully initialised, and its recorded version matches the installed CLI exactly (`1.0.7.dev0`), so the scripts and the CLI cannot silently disagree.

**`.specify/init-options.json`**

```json
{ "ai": "claude", "ai_skills": true, "feature_numbering": "sequential",
  "here": true, "integration": "claude", "script": "sh",
  "speckit_version": "1.0.7.dev0" }
```

`feature_numbering: "sequential"` means new specs are `NNN-<short-name>` with `NNN` = next free number ⇒ **the next spec is `002`** (confirmed by a `--dry-run` below). `script: "sh"` means the bash scripts, not PowerShell.

**`.specify/integration.json`** — `installed_integrations: ["claude"]`, `default_integration: "claude"`, `invoke_separator: "-"`.

**Scripts** — `.specify/scripts/bash/` (6, all harness-agnostic):

| Script | Purpose |
| --- | --- |
| `create-new-feature.sh` | `[--json] [--dry-run] [--allow-existing-branch] [--short-name <name>] [--number N] [--timestamp] <description>` → branch + `SPEC_FILE` + `FEATURE_NUM` |
| `setup-plan.sh` | `[--json]` → `FEATURE_SPEC`, `IMPL_PLAN`, `FEATURE_DIR`, `BRANCH` |
| `setup-tasks.sh` | `[--json]` → `FEATURE_DIR`, `TASKS_TEMPLATE_CONTENT`, `TASKS_TEMPLATE`, `AVAILABLE_DOCS` |
| `check-prerequisites.sh` | `[--json] [--require-tasks] [--include-tasks]` — the implement-phase gate |
| `resolve-template.sh` | `<template-name> [--json]` — prints the resolved template body |
| `common.sh` | shared library (repo root, template override stack, jq fallbacks) |

**Templates** — `.specify/templates/` holds the 5 core templates (`spec`, `plan`, `tasks`, `checklist`, `constitution`). **They are not the ones in effect** — see §6.

**Memory** — `.specify/memory/constitution.md` + `.constitution-template.json` present.

**Skills** — 15 registered in `.claude/skills`: 10 core (`speckit-specify`, `-plan`, `-tasks`, `-implement`, `-clarify`, `-analyze`, `-checklist`, `-constitution`, `-converge`, `-taskstoissues`) + 5 Superspec (`speckit-superspec-status`, `-brainstorm`, `-tasks`, `-execute`, `-review`).

**Workflow** — one registered workflow, `speckit` "Full SDD Cycle" v1.0.1, in `.specify/workflows/workflow-registry.json` + `.specify/workflows/speckit/workflow.yml` (steps: specify → gate → plan → gate → tasks → implement). Runnable via `specify workflow run speckit`.

**Prerequisites** — `specify check` exits **0**; "Pi Coding Agent (available)" is among the detected agents.

## 5. Superspec bridge — installed / configured / callable

Three separate questions, answered separately.

**INSTALLED — yes.**

- Submodule `submodules/superspec`, HEAD `c20ac6c1ba069cc9a72dacb8044b7b193d3dde81` (`v1.0.1-7-gc20ac6c`), branch `main`, **working tree clean**.
- Surfaced to SpecKit through the symlink `.specify/extensions/superspec → ../../submodules/superspec` (resolves).
- `.specify/extensions/.registry`: `version 1.0.2`, `source: local`, `enabled: true`, `priority: 10`, 5 commands registered for `claude`, `installed_at 2026-12-05T22:06:04Z`.
- `specify extension list` → `✓ Superpowers Bridge (v1.0.2) … Commands: 5 | Hooks: 3 | Priority: 10 | Status: Enabled`.

**CONFIGURED — yes.** `.specify/extensions.yml`:

```yaml
installed: [superspec]
settings: { auto_execute_hooks: true }
hooks:
  after_tasks:      superspec.tasks      (enabled, optional, priority 10)
  before_implement: superspec.execute    (enabled, optional, priority 10)
  after_implement:  superspec.review     (enabled, optional, priority 10)
```

All three hooks appear in the artifact inventory (`hook:after_tasks:speckit.superspec.tasks`, `hook:before_implement:speckit.superspec.execute`, `hook:after_implement:speckit.superspec.review`), and dispatch is available through `specify event run`. Note the hooks are `optional: true` — they are offered, and with `auto_execute_hooks: true` they are dispatched automatically.

**CALLABLE — yes for Claude Code, NO for Pi.** `.claude/skills` contains all five `speckit-superspec-*` skills. `.pi/skills` contains **0** speckit skills of any kind. See G1 in §10.

**Coupling note:** the extension is wired by symlink into `submodules/superspec`, so any Submodule pointer bump moves the extension too — the two can never drift apart.

## 6. Template override stack — proof that Superspec wins

This is the difference between "the extension is enabled" and "the extension actually changes output". Measured for all five templates:

| Template | Top layer of the override stack |
| --- | --- |
| `spec-template` | `extension:superspec v1.0.2` |
| `plan-template` | `extension:superspec v1.0.2` |
| `tasks-template` | `extension:superspec v1.0.2` |
| `checklist-template` | `extension:superspec v1.0.2` |
| `constitution-template` | `extension:superspec v1.0.2` |

The enhanced content is present, not nominal: Superspec's `tasks-template.md` carries **22** marker-bearing lines — `[P]` ×14, `[REVIEW]` ×8, `[SUBAGENT]` ×6, `[TDD]` ×8 — and its `spec-template.md` carries **9** brainstorm references. So a task list generated today already arrives with TDD/review/subagent markers and a brainstorm section, without anyone remembering to add them.

## 7. Superpowers skill detection — the load-bearing asymmetry

Superspec declares six optional skills from `obra/superpowers` — `brainstorming`, `writing-plans`, `executing-plans`, `subagent-driven-development`, `test-driven-development`, `requesting-code-review` — and detects them at, in order, `.agents/skills/<name>/SKILL.md` then `~/.agents/skills/<name>/SKILL.md`.

**Measured result: all six MISSING.**

- Project `.agents/` — **does not exist at all**.
- `~/.agents/skills/` — exists, holds **956** skill directories, and contains **none** of the six (nor `using-superpowers`, `systematic-debugging`, `verification-before-completion`).
- `.specify/superpowers.yml` — **does not exist**, i.e. the detection was never persisted (consistent with `specify.superspec.status` never having been run, or having found nothing).

Consequence, from the extension's own `references/superpowers-bridge.md` §"Graceful Degradation": when a skill is not found the bridge logs `Superpowers {skill-name} not detected, using built-in fallback` and proceeds. The fallbacks are documented as **"functional but lighter-weight"** — e.g. brainstorming "covers the same 5 categories but with simpler questioning", execution "walks tasks sequentially with manual checkpoints" instead of subagent dispatch, review "uses a static checklist" instead of multi-agent review.

**The asymmetry to hold on to, because it is easy to get wrong in both directions:** the *Pi harness* does provide Superpowers to the agent (this very session bootstrapped with `using-superpowers`), but it does so at a path Superspec never inspects. "The agent has Superpowers" and "Superspec detected Superpowers" are **different facts**, and only the second one changes what `/speckit.superspec.execute` does. Do not claim the execution phase will get subagent-driven TDD discipline from the bridge until the six skills exist at `.agents/skills/`.

## 8. Existing specs and their completion state

Exactly one spec exists.

`specs/001-v74-production-readiness/`

| File | Role | Present |
| --- | --- | --- |
| `spec.md` | specification, 10 user stories (US1–US3 P1, US4–US7 P2, US8–US10 P3), FRs, success criteria, deferrals | yes |
| `plan.md` | implementation plan, Phase 0 + Phases A–J, constitution check | yes |
| `tasks.md` | task list | yes |
| `research.md` | Phase 0 research | yes |
| `checklists/` | checklists | **absent** |
| `contracts/`, `data-model.md` | optional design docs | **absent** |
| `progress.yml` | Superspec progress record | **absent** |

**Task counts (measured from the checkboxes):**

- Total task lines: **60** — ids `T001`…`T060`, 60 unique, no gaps.
- Done `[x]`: **0**.
- Open `[ ]`: **60**.
- Phases: **13** (`## Phase 1` … `## Phase 13: Release & Delivery`), mapped in `plan.md` to Phase 0 (research, complete) + Phases A–J.

**State: spec, plan and tasks complete; execution NOT STARTED.** Because `progress.yml` is absent, `/speckit.superspec.status` falls back to file inference, which for this spec yields `tasks` done (file exists) and `execute` at 0/60.

## 9. Exact command sequence: create → plan → tasks → execute

There are two routes. Both produce identical artifacts because both resolve the same template stack.

### Route A — Claude Code skills (the documented path)

```text
/speckit.specify <feature description>     # create spec.md  (+ optional before_specify hook)
/speckit.superspec.brainstorm <n>          # OPTIONAL, recommended: sharpen edge cases first
/speckit.plan                              # create plan.md
/speckit.tasks                             # create tasks.md
/speckit.superspec.tasks                   # fires automatically via after_tasks hook; validates coverage
/speckit.superspec.execute                 # fires via before_implement hook; TDD + checkpoints
/speckit.implement                         # execute the tasks
/speckit.superspec.review                  # fires via after_implement hook
/speckit.superspec.status                  # progress + Superpowers detection (writes superpowers.yml)
/speckit.analyze                           # OPTIONAL cross-artifact consistency check
/speckit.converge                          # OPTIONAL converge artefacts to requirements
```

Gate order matters only in that `specify` precedes `plan` precedes `tasks` precedes `implement`; `checklists/` and `clarify` are optional insertions.

### Route B — harness-agnostic CLI + scripts (works from Pi, CI, or any shell)

This is the route for the execution phase if it runs outside Claude Code. Verified end to end except for the steps that legitimately write files.

```bash
cd /home/milosvasic/Projects/constitution

# 0 — prove the toolchain before touching anything
specify check                      # exit 0 = ready
specify integration status         # expect WARNING: 6 modified managed files (see G3)
specify extension list             # expect: superspec v1.0.2 Enabled

# 1 — CREATE THE SPEC
#   preview first (safe, no writes) — verified: FEATURE_NUM 002, specs/002-<name>/spec.md
bash .specify/scripts/bash/create-new-feature.sh --dry-run --json --short-name "<slug>" "<description>"
#   then the real thing
bash .specify/scripts/bash/create-new-feature.sh --json --short-name "<slug>" "<description>"
#   the resolved (Superspec-enhanced) spec template:
specify preset resolve spec-template > "$SPEC_FILE"
#   (or, when driving it manually) resolve-template.sh <template-name> prints the same body

# 2 — CREATE THE PLAN
bash .specify/scripts/bash/setup-plan.sh --json      # → FEATURE_SPEC, IMPL_PLAN, FEATURE_DIR, BRANCH
specify preset resolve plan-template > "$IMPL_PLAN"

# 3 — CREATE THE TASKS
bash .specify/scripts/bash/setup-tasks.sh --json     # → FEATURE_DIR, TASKS_TEMPLATE_CONTENT, TASKS_TEMPLATE, AVAILABLE_DOCS
specify preset resolve tasks-template > "$FEATURE_DIR/tasks.md"

# 4 — EXECUTE
bash .specify/scripts/bash/check-prerequisites.sh --json --require-tasks --include-tasks
#   then work tasks.md top-down; done = flip [ ] → [x] and leave captured evidence

# 5 — optional one-shot orchestration of the whole cycle
specify workflow run speckit --spec "<description>"
specify workflow status / resume            # pause, fail, resume
specify event run after_tasks               # dispatch a hook manually (stdin payload)
```

**Numbering caution:** `--dry-run` reported `FEATURE_NUM 002` and `BRANCH_NAME 002-probe-dry-run`, i.e. the branch name mirrors the feature directory under SpecKit's default scheme. This project's §11.4.288 requires all work on `main`, so the question "does step 1 create a branch?" matters. **Answer: it does not** — verified by inspection, `create-new-feature.sh` contains no `git checkout`, `git switch`, `git branch` or `checkout -b`; it only *computes* `BRANCH_NAME` for reference. No `before_specify` hook is installed here either (only `after_tasks`/`before_implement`/`after_implement`). So the default is §11.4.288-safe: work stays on `main` and only the `specs/002-*` directory appears. Do not add a `before_specify` hook without reconciling it with §11.4.288.

## 10. GAPs — blocking vs non-blocking

### G1 — BLOCKING for a Pi-driven execution phase: the integration is `claude`-only

`specify integration list` reports `pi` ("Pi Coding") as **supported**, with `CLI Required: yes` and `Multi-install Safe: yes`. But `Default integration: claude` / `Installed integrations: claude`, and the skill surface proves the consequence:

| Surface | speckit skills | total entries |
| --- | --- | --- |
| `.claude/skills` | **15** | 27 |
| `.pi/skills` | **0** | 11 |
| `.opencode/skills` | **0** | 12 |
| `.agents/skills` | absent | — |

A Pi session therefore **cannot invoke `/speckit.*` or `/speckit.superspec.*` as skills**. This does **not** block the pipeline — Route B in §9 drives every phase through `specify` + `.specify/scripts/bash/*`, and both were exercised successfully from this shell. What is lost is the *prompt layer*: the quality discipline encoded in the SKILL.md bodies (mandatory section checklists, post-execution hook rules, the "must be measurable" criteria) is not injected automatically and must be read directly from `.claude/skills/speckit-<phase>/SKILL.md`.

**Remediation (either is sufficient):** run `specify integration install pi` (multi-install safe, so `claude` survives), or have the Pi execution phase read the relevant `SKILL.md` per phase and drive Route B. The first is cleaner and one command; it does write files, so it needs the operator's go-ahead.

### G2 — NON-BLOCKING but materially degrades discipline: Superpowers skills absent

No project `.agents/`, none of the six skills in the 956-entry `~/.agents/skills/`, no `.specify/superpowers.yml`. The bridge runs in documented **fallback** mode. The execution phase will get sequential execution with manual checkpoints and a static review checklist, **not** subagent dispatch and multi-agent review. If the mission's plan assumes subagent-driven TDD from the bridge, that assumption is false today — the plan must either supply subagents itself or the six skills must be installed at `.agents/skills/`.

### G3 — NON-BLOCKING, but a live hazard: 6 modified managed files

`specify integration status` → `Integration status: WARNING`, `Modified managed files: 6`, `Missing managed files: 0`. The CLI's own suggestion is to review them **before** `specify integration upgrade --force`. Those 6 are this project's deliberate shared-infrastructure customisations; a forced upgrade would overwrite them. **Rule for the execution phase: do not run `specify integration upgrade` (with or without `--force`) as part of the mission** unless the diff is reviewed and the customisations are preserved.

### G4 — NON-BLOCKING: no `progress.yml`, no `feature.json`

`.specify/feature.json` is absent and `specs/001-*/progress.yml` is absent, so Superspec infers state from file presence and checkbox counts. That inference gave the correct answer here (§8) but it is inference. Writing a `progress.yml` per spec makes `/speckit.superspec.status` authoritative; not required for execution.

### G5 — NON-BLOCKING: L4/L5 do not exist

`superb` (discipline) is DESIGNED-ONLY and its installer refuses without an operator vetting record; the SuperBridge MCP (execution) is NONEXISTENT. No execution-phase task may assume either. "Execute" means the agent runs the tasks.

### G6 — COSMETIC: `specify artifact list` needs `--json`

Exits 2 with `specify artifact requires --json for now; text output is not yet implemented.` Not a failure — any script that wraps it must pass `--json`.

### G7 — COSMETIC: L1 carriers 4/5

`CRUSH.md` absent (CLAUDE/AGENTS/QWEN/GEMINI present). Irrelevant to SpecKit; recorded for completeness.

## 11. What is aspirational, never claim it shipped

State these as **not true today**, so no phase report accidentally claims them:

- **"Superpowers-driven TDD execution is active."** False — the bridge is in fallback mode (G2).
- **"The bridge is callable from Pi."** False — `claude`-only integration (G1).
- **"SuperB / SuperBridge add a discipline and execution engine."** False — DESIGNED-ONLY / NONEXISTENT (G5, §3).
- **"The superspec extension is a separate copy that could drift."** False — it is a symlink into the submodule.
- **"`specify artifact list` is broken."** False — it is JSON-only by design (G6).
- **"Spec 001 is in progress."** False — 0/60 tasks (§8).

## 12. Honest boundary (§11.4.6)

This document surveys **machinery state**, not mission progress: it proves what is installed, registered, enabled and reachable, and it proves the template stack resolves to Superspec. It does **not** prove that any generated spec is any good, that the fallback-mode bridge produces equivalent output to full Superpowers, or that SpecKit's own gates catch a bad spec — those stay with the artefacts and with review (§11.4.108 / §11.4.185 / §11.4.262).

Every verdict here is a point measurement taken 2026-12-07T11:17–11:21Z on this checkout. Two measured facts will change **without any code change** and must be re-probed rather than assumed: the managed-modified-file count (G3, changes whenever the integration files are edited) and the Superpowers detection result (G2, changes the moment skills are installed at `.agents/skills/`). The bridge layer report is timestamped and reproducible: `bash scripts/extensions/probe_bridge_layers.sh`.

One environment note: while this survey ran, another track was concurrently writing under `docs/mission/v76/` (`PROMPT_RECOVERY.md` appeared and changed), and one file outside this survey's scope was already modified in the working tree (`scripts/gates/gate_mutation_class_artefact_vocab.txt`). Neither was touched by this survey; the probe's own evidence landed in `qa-results/`, which is git-ignored.
