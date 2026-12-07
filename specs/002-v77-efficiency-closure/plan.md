# Implementation Plan — 002 v77 efficiency & closure

| Field | Value |
| --- | --- |
| **Revision** | 1 |
| **Last modified** | 2026-12-08T00:00:00Z |
| **Spec** | `specs/002-v77-efficiency-closure/spec.md` |
| **Inputs** | 13 discovery artifacts under `docs/mission/v77/`; `docs/mission/v74/SCOPE_DECISION.md` |

## 1. Charter

Turn a 536-item backlog measured by instruments that sometimes invent numbers into a released v74,
without bluff. The plan is ordered so that **measurement honesty comes first** — closing items against a
dishonest instrument produces false closures, which this programme has already paid for repeatedly.

## 2. Inputs and what each establishes

| Artifact | Establishes |
| --- | --- |
| `WORK_INVENTORY.tsv` | 57 items re-verified; premise-false set identified |
| `ISSUES_LEDGER.tsv` | 989 deduplicated findings, 11 cross-document conflicts |
| `REQUIREMENTS.tsv` | 57 operator requirements: 24 done / 24 partial / 4 not-done / 5 superseded / 0 lost |
| `FORGOTTEN.md` | commitments in writing but absent from code |
| `UNBUILT_PROMISES.tsv` | 25 present-tense false claims in our own docs |
| `RISKS_NEW.tsv` | 14 new risks, 2 CRITICAL (R1 fixed, R2 open) |
| `ANCHOR_GAPS.tsv` | 116 of 300 anchors rest on a gate with a paired test |
| `TEST_COVERAGE.tsv` | 13 COVERED / 2 PARTIAL; performance+benchmarking ran in zero default runs |
| `MATERIALS.tsv` | 10 components with no docs; 15 diagrams all draft; divergent SQL DDLs |
| `SPECKIT_STATE.md` | feature.json blocker (now fixed); command sequence |
| `UNFINISHED.tsv` | 36 genuine unfinished surfaces |
| `LLM_CATALOG_STATE.md` | consumer at /mnt/DATA1TB/projects/llm_catalog, pins stale |
| `SPEC002_READY.md` | spec accepted |

## 3. Phases

### P1 — Instrument honesty (before any closure)
Close the measurement defects that would otherwise manufacture false PASSes. R2 (gate-wiring instrument
refuses, nothing consumes the refusal) and R3 (235 of 350 gates outside the §11.4.32 sweep). **No item is
closed until the instrument that judges it is sound.**

### P2 — v74 tag bar (the release)
The 34 tag-falsifying items from `SCOPE_DECISION.md`. Ordered: 4 operator-dependent first (CON-498/574/
624/645), then the 30 agent-fixable by risk. Each closure carries its evidence and lands in one commit.

### P3 — Test-type completeness
Close full-automation (baseline red → sweep cannot conclude) and HelixQA (no real bank run; 6 of 8
go.mod replace targets missing). Both need LIVE evidence, not declarations.

### P4 — Docs and materials sync
10 undocumentented components, 15 draft diagrams, 2 divergent SQL DDLs (the DDL is the only one that
can corrupt data — first), then the eight always-sync export classes.

### P5 — Multi-subscription capability (parallel track)
`pi-msub` identity defect (secret-derived → stable claim), then 5 Claude + 2 Kimi logins with capture,
then a real failover proof under a limit.

### P6 — Release
§11.4.40 full retest on a QUIESCENT tree (the audit found churn, not the recorded blockers, is the real
blocker), then tag, then push to 9 upstreams with read-back.

### P7 — LLM Catalog loop
Run its update script against the released code, exhaustive LIVE testing, gather issues, repeat until
zero.

### P8 — PR merge
Both repositories merged to main through the PR path.

## 4. Constraints that shape the sequence

| Constraint | Consequence |
| --- | --- |
| Agents die at 1800 s | briefs must be one artifact, ≤3 items, 20-min budget (`docs/findings/agent-brief-sizing.md`) |
| Host saturates past ~16 concurrent | cap 10–12; 53 procs produced load 63 and lost a whole wave |
| A tag over a dirty tree is invalid | release requires a quiescent tree |
| Operator-only acts | the 4 items and all logins block their phases |

## 5. Definition of done for v74

1. All 34 tag-bar items closed **with evidence at the defect's layer** (§11.4.226)
2. Every test type LIVE-verified, deterministic, machine-evidenced
3. Docs and materials in sync (§11.4.60 composite)
4. §11.4.40 full retest PASS on a clean target
5. Tag pushed to all 9 upstreams, parity read back
6. LLM Catalog finds no Constitution-related issue

## 6. Honest boundary

This plan does not make 502 deferred items disappear. They are deferred with recorded per-class reasons
in `SCOPE_DECISION.md`, including **47 low-severity defects that would ship**. That is a stated cost of
releasing at 34, not an oversight, and the operator approves or amends it.
