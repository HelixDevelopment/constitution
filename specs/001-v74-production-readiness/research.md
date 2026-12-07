# Research: v74 Production-Readiness — the gathered knowledge this feature consumes

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T01:20:11Z |
| Status | active |

## Table of contents

- [1. Source corpus (the gathered knowledge, all in-tree)](#1-source-corpus-the-gathered-knowledge-all-in-tree)
- [2. Bridge state re-measured for this phase (not copied)](#2-bridge-state-re-measured-for-this-phase-not-copied)
- [3. Facts re-measured on `44d49e65` that change the archaeology's framing](#3-facts-re-measured-on-44d49e65-that-change-the-archaeologys-framing)
- [4. What this phase deliberately did NOT decide](#4-what-this-phase-deliberately-did-not-decide)
- [5. Anti-bluff notes on this file (§11.4.6 / §11.4.262 / §11.4.273)](#5-anti-bluff-notes-on-this-file-1146-114262-114273)

**Feature**: `specs/001-v74-production-readiness/` (spec.md, plan.md, tasks.md)
**Mission**: `docs/mission/v74/MISSION.md`
**Measured at**: `main` = `44d49e65`, 2026-12-06T01:20:11Z

This is the SpecKit Phase-0 artefact. It exists so that no requirement in this
feature has to be re-derived at execution time: every functional requirement in
`spec.md` cites one of the measured sources indexed below, and every task in
`tasks.md` cites the FR it closes.

**This file coins nothing.** It records what other phases measured, with the
path so a reviewer can re-run it.

## 1. Source corpus (the gathered knowledge, all in-tree)

| Source | What it establishes | Headline measurement |
| --- | --- | --- |
| `docs/mission/v74/P1_prompt_archaeology.md` | 82 recovered operator requirements, each with `path:line` citation, date and evidence-based status | 24 `done` / 17 `partial` / **40 `unfinished`** / 1 `unknown` |
| `docs/mission/v74/P1_items_census.md` | Census of the workable-items registry, produced by the project's own Go engine over `docs/workable_items.db` (sha256 `007921a1…`) | 616 items, **564 not terminal** (Queued 503, In progress 41, Ready for testing 16, Reopened 2, Operator-blocked 2); **65/65 done-claiming items had no registered guard**; only 2 of 616 items carry a reopen event |
| `docs/mission/v74/P2_anchor_enforcement_gap.md` | Anchor-to-enforcement classification of all 272 anchors | 45 ENFORCED (mention reading) / 39 (declaration reading), 72 TEXT-INTEGRITY-ONLY, 128 DEFERRED, 8 CITED-ONLY, **19 SILENT-DEBT** |
| `docs/mission/v74/P2_danger_zones.md` | Severity-ranked danger zones | 6 ranked findings; 40 dangerous sites later fixed by `P4_danger_zones_remediation.md` (170 allowlisted benign-by-construction) |
| `docs/mission/v74/P2_test_type_coverage.md` | Which of the 15 required test types exist *and actually run* | per-type table; zero-coverage types each carrying a §11.4.3 reason or a finding |
| `docs/mission/v74/P4_guard_custody.md` | The custody chain (§11.4.146(D3)/§11.4.226) **built**: schema, sweep, gate wrapper, §1.1 pair, ratchet | L1–L5 chain live; 65-id ratchet baseline admitted; `scripts/custody/` + `docs/custody.db` |
| `docs/mission/v74/P4_silent_debt_anchors.md` | The 19 silent-debt anchors **closed**: 8 mapped to existing enforcement, 1 implemented, 10 deferred with their own tracked ids | plus two cross-cutting instruments (`cm_anchor_seam_coverage.sh`, `cm_qa_evidence_present_nonempty.sh`) |
| `docs/mission/v74/P4_doc_obligations.md` | §11.4.44 revision headers repaired (5 missing → 0) and the five missing §11.4.18 guides authored | `total=1845 compliant=1813 missing=0` |
| `docs/mission/v74/P4_danger_zones_remediation.md` | 40 dangerous sites fixed; allowlist documented | residual risk stated in its §6 |
| `docs/mission/v74/P4_helixqa_gap.md` | HelixQA reachability measured; remaining blocker stated | §7 owed-work list |
| `docs/mission/v74/P4_jev_calibration.md` | Jev calibration cannot reach enforce mode; root-cause chain | 0 calibratable types |
| `docs/mission/v74/P4_codegraph_lumen_efficiency.md` | CodeGraph/Lumen efficiency state + measured blockers | follow-up list |
| `docs/mission/v74/P4_e2e_false_failure.md` | The `curl`-to-`bash` update false-failure root cause, fixed and LIVE-verified | — |
| `docs/mission/v74/P5_doc_materials_audit.md` | 19 documentation obligations with machine verdicts | **PASS 7 / PASS-VACUOUS 3 / FAIL 2 / NOT-RUN 7** |
| `docs/mission/v74/P3_bridge_repair.md` | SpecKit↔Superpowers bridge state and repair | `0/7 → 4/7` evaluable, 3 external blockers |
| `docs/mission/v74/P7_llm_catalog_integration_plan.md` | LLM Catalog integration plan (mission P7) | pin stale by 563 commits when measured in P0 |

## 2. Bridge state re-measured for this phase (not copied)

Command: `bash scripts/extensions/validate_bridge.sh`
Run: `20261206T011737Z`, report `qa-results/hxc159/bridge_layers/20261206T011737Z/report.json`

| Check | Verdict | Real cause |
| --- | --- | --- |
| 1 SuperBridge MCP health | DROPPED | L5 does not exist as software (T-B1.01, T-B3.01) — a check that can never pass is dropped, not permanently failed |
| 2–4 speckit-specify / -plan / -tasks extensions | PASS | `SKILL.md` present and well-formed in `.claude/skills` |
| 5 superspec status | PASS | command present, `specify extension list --json` shows `superspec enabled=true` |
| 6 `superb check` | **FAIL — external** | `superb` not installed; HIGH-risk supply chain needing an explicit §11.4.66 operator-vetted install |
| 7 Helix LLM Gateway | **FAIL — external** | nothing serves `https://localhost:8443/` (rc=7) |
| 8 llama.cpp RPC backend | **FAIL — external** | `rpc-server` not built on this host (vendored at `submodules/llmctl/submodules/llama.cpp`) |

**Score: 4/7 — unchanged from the P3 repair phase.** The bridge's authoring half
(the three speckit skills, whose templates this feature uses) is live; its
execution-driving half (superb, gateway, rpc) is absent. **Consequence for this
phase, stated before any claim:** the bridge cannot be used to *drive* execution,
so the spec/plan/tasks in this directory are authored by hand **in the installed
`.specify/templates/` format** and are not represented as bridge-generated.

## 3. Facts re-measured on `44d49e65` that change the archaeology's framing

The archaeology measured on `3be2181c`. Three of its rows moved. Re-measured here:

| P1 row | Archaeology said (2026-12-05) | Measured now on `44d49e65` | Consequence |
| --- | --- | --- | --- |
| 031 (CON-615, "§12.9 missing heading") | `unfinished` — `docs/CONTINUATION.md:282` says §12.9 is cited 4× with no heading | **heading exists**: `Constitution.md:10329` `### §12.9 Free-space floor, scratch byte budget, …` | FR-007 becomes *verify and close with the locator*, not *author the rule* |
| 040 (CON-624, "double-claimed §11.4.301") | `unfinished` — both PRs 48/49 still open | body text resolved: `### §11.4.301` (Cost-tier, line 13388) and the sensitive-data anchor landed at `### §11.4.303` (line 13484) with an explicit numbering note at `Constitution.md:13488`; **headings are unique** (`grep -c '^### §11\.4\.30[0-9]'` = 5, one per number) | FR-008 becomes *close the two open PRs and record the resolution*, not *re-number anchors* |
| 045 / 050 (Jev J-02 / J-12) | row state `queued` | unchanged — still open | FR-039 / FR-040 stand |

Also re-measured for the deferral-bucketing requirement (FR-004):

- `scripts/gates/gate_ledger_deferrals.tsv` = **634 rows**
- `OWED-GATE-191` = **137 rows**, `OWED-GATE-192` = **266 rows** → **403 of 634 (64%) on two ids**
- `docs/CONTINUATION.md` carries **2** `REVIEW-OWED` mentions today (the archaeology counted 12 landings via `git log --grep`; the two numbers measure different things and both are recorded, neither is preferred silently)

## 4. What this phase deliberately did NOT decide

| Not decided | Why | Where it is decided |
| --- | --- | --- |
| How many items the ratchet may still absorb per delivery | sizing is planning, not spec | `tasks.md` Phase 3 task order |
| Whether `superb` may be installed on this host | HIGH-risk supply chain; §11.4.66 operator decision | outside this feature (external blocker) |
| The anchor-by-anchor operator rulings (FR-010) | operator-owned under §11.4.21/§11.4.66 | operator, via the packet produced by T019 |
| The Jev D8 decision (FR-017) | operator-owned under §11.4.276(E)(3) | operator, via T029 |

## 5. Anti-bluff notes on this file (§11.4.6 / §11.4.262 / §11.4.273)

- Every number in §1 is quoted from the cited document, not recomputed here. Where
  a number was recomputed (§2, §3) the command is named and its output is shown.
- The bridge score of **4/7** is the live run's own line: `4/7 EVALUABLE CHECKS
  PASSED (1 check DROPPED — see check 1) — bridge NOT fully ready`.
- No requirement in `spec.md` is invented: each carries `Source:` pointing at a P1
  row, a P2/P4/P5 section, or both. The 40 `unfinished` P1 rows are enumerated
  one-for-one in `spec.md` §Requirements and again in the mapping table of
  `docs/mission/v74/P3_speckit_lifecycle.md`.
- Nothing here claims a PASS for work it did not run. The three FAILs and the one
  DROP in §2 are reported as they came out.
