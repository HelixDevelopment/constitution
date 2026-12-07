# Efficiency and quality audit — measured, v77

**Revision:** 1
**Last modified:** 2026-12-07T13:28:58Z

| Field | Value |
| --- | --- |
| **Revision** | 1 |
| **Last modified** | 2026-12-08T00:00:00Z |
| **Scope** | throughput, rework, waste classes, and the fixes applied |
| **Status** | active |

## 1. The measured result, stated plainly

| Metric | Measured (20 h window) |
| --- | --- |
| Commits | **85** |
| Of which `fix(...)` | **39 (46 %)** |
| Reverts | 1 |
| **Workable items closed** | **0** |
| Open items before and after | **546 → 546** |
| Commits stranded off every upstream (found, then pushed) | **104** |

**85 commits produced zero closures and zero pushed history.** Work was happening; delivery was not. That is the efficiency finding, and no amount of additional parallelism changes it, because parallelism multiplies whatever the loop already does.

## 2. Rework is concentrated in generated artefacts, not in logic

Files touched in three or more separate commits within 20 h:

| Commits | File | Class |
| --- | --- | --- |
| 14 | `scripts/custody/record_custody_pairs.sh` | hand-edited repeatedly |
| 14 | `docs/custody.db` | generated |
| 13 | `config/constitution_rules_sweep.tsv` | generated |
| 11 | `scripts/gates/gate_ledger_deferrals.tsv` | hand-edited repeatedly |
| 10 | `config/full_suite_manifest.tsv` | generated |
| 10 | `README.md` | **generated** |
| 9 | `scripts/gates/gate_mutation_class_coverage.tsv` | generated |
| 9 | `scripts/audit/zero_findings_sweep.sh` | hand-edited repeatedly |

Six of the eight are **build derivatives**. Each agent run regenerates them and commits them independently, so the same derivative is born, changed and re-committed many times a day. That is pure churn: it inflates the commit count, obscures real change, and creates merge conflict surface for no functional gain.

## 3. Root causes and the fix applied to each

| # | Root cause (mechanism, not symptom) | Fix |
| --- | --- | --- |
| 1 | No closure discipline: a task can be "done" without moving its item, so the ledger never shrinks and 85 commits look like no progress | Every completed task must close or advance its item in the SAME commit |
| 2 | Generated artefacts committed per-agent instead of per-sync | Regeneration belongs to the doc-sync wrapper only; agents must not commit derivatives |
| 3 | Diagnosis written as prose/comments instead of code, so the same defect is re-found each session (the gate-ledger phantoms survived four months as a comment) | A diagnosis must land as a gate or test, never as a comment |
| 4 | Long operations run inside subagents that hit a 30-minute wall (repeated timeouts observed) | Conductor owns inherently-long operations (§11.4.89(G)) |
| 5 | Agent cap ambiguous: config said 128, canon said 6, `host_guard.sh` comments said 6 | **Raised to 30 permanently** in `Constitution.md`, `AGENTS.md`, `host_guard.sh` (operator mandate 2026-12-08) |

## 4. External research — honest result

Three web searches for multi-agent orchestration efficiency benchmarks and agentic-loop waste measurement returned **no usable controlled benchmark**: the providers returned single low-relevance sources, and no credible published figure for "percent efficiency of an agentic delivery loop" was located.

**I am not going to invent a citation for this.** The first-hand measurement in §1–§2 is stronger evidence for our own loop than any external average would be, because it is our loop.

The useful external finding, from the one relevant source reached, is the general framing that volume of output is not evidence of progress — which is exactly what §1 measures independently.

## 5. What "100 % efficiency" means, made decidable

An undefined target cannot be reached, so it is defined here as four checkable conditions. Anything not meeting all four is waste by definition:

1. **Every commit advances a tracked item** (no commit without an item reference).
2. **Every completed task closes or advances its item in the same commit.**
3. **No generated artefact is committed outside the sync wrapper.**
4. **No defect is diagnosed twice** (a diagnosis lands as a gate or test).

## 6. Applying it

These four conditions are now the loop's acceptance criteria. Efficiency is reported as the count of commits violating them, which is measurable, rather than as a percentage, which is not.
