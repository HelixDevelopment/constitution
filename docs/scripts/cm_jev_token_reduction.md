# cm_jev_token_reduction.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Paired mutation](#paired-mutation)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Asserts **§11.4.283(D)**: the **measured BEFORE/AFTER harness** proves the decision layer actually reduces token cost.
Five clauses:

1. the before/after artifacts exist, parse, and carry provider `usage` fields (the §11.4.141 schema);
2. the two runs' configs differ **only** in the decision-layer arm allowlist (`JEV_GATE`, `JEV_MODE`);
3. `AFTER_total <= floor * BEFORE_total` (floor from `JEV_REDUCTION_FLOOR`, default `1.0`);
4. `decisions.jsonl` shows **≥1 decision per gated tool-call class**;
5. any savings figure in a stats report is labelled **ESTIMATE**.

Anchor context: §11.4.283 — a reduction claim needs a measured harness; `jev-stats.sh` figures are estimates and are
never a substitute for the measured BEFORE/AFTER comparison.

## Prerequisites
- `bash`, `jq`, `awk`.
- Environment (names only): `JEV_BEFORE`, `JEV_AFTER` (jsonl artifacts; default `<evidence>/{before,after}.jsonl` from
  the shared resolver), `JEV_BEFORE_CONFIG`, `JEV_AFTER_CONFIG`, `JEV_DECISIONS` (default `decisions.jsonl`),
  `JEV_STATS_REPORT` (optional stats report checked for ESTIMATE labelling), `JEV_GATED_CLASSES` (default
  `gate,routing,score`), `JEV_REDUCTION_FLOOR` (default `1.0`).
- Flags: `--floor <x>` and `--gated-classes <list>`, **always honoured**. The environment forms of the floor and the
  class list are **guarded** (honoured only under `HELIX_TEST_MODE=1` via `scripts/lib/gate_env_override.sh`), because
  a floor of `99` or a class list naming nothing would turn a FAIL into a PASS.
- `decisions.jsonl` row schema: `ts, question, answer, confidence, state_hash, mode, …`. A row's class is `.class` when
  present, else **`.question`** — the toolkit's `jev-gate.sh` writes the decision type as `.question` (`"gate"`) and no
  `.class`.

## Usage examples
```bash
# a real measured pair
JEV_BEFORE=/tmp/before.jsonl JEV_AFTER=/tmp/after.jsonl \
  bash scripts/gates/cm_jev_token_reduction.sh

# an explicit floor and gated-class list (always honoured, unlike their env forms)
bash scripts/gates/cm_jev_token_reduction.sh --floor 0.9 --gated-classes gate,routing
```
Flags: `--floor`, `--gated-classes`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | PASS — every clause holds. |
| `1` | FAIL — a clause fails (e.g. AFTER above the floor, a class with zero decisions, an unlabelled savings figure). |
| `2` | BLIND — no real BEFORE/AFTER pair configured, or an artifact cannot be read. **Never a pass.** |

## Edge cases
- **No harness pair configured** → BLIND (`2`) with an explicit message. Measured 2026-12-04:
  ```text
  CM-JEV-TOKEN-REDUCTION BLIND: no real BEFORE/AFTER harness pair configured (set JEV_BEFORE and JEV_AFTER, or place before.jsonl/after.jsonl in .../jev/evidence); no verdict is possible (rc 2, never a pass)
  ```
  A blind measurement is the honest outcome; inventing a reduction number is the bluff this gate exists to prevent.
- **Configs differing in more than the arm allowlist** → clause 2 fails: a comparison with a second changed variable
  proves nothing about the decision layer.
- **A floor of `99` via the environment is ignored** unless `HELIX_TEST_MODE=1` — the guarded-override rule exists
  precisely because the floor and class list decide the verdict.
- **Estimates are allowed only when labelled.** Clause 5 permits an ESTIMATE in a stats report; it refuses an
  unlabelled number presented as a measurement.
- **`AFTER_total == BEFORE_total` passes** at the default floor `1.0` (the invariant is `<=`, not `<`).

## Internal behaviour
1. Resolves the artifacts, configs and decisions file; no pair ⇒ BLIND (`2`).
2. Clause 1: parses both artifacts and requires provider `usage` fields.
3. Clause 2: diffs the two run configs, permitting only `JEV_GATE` / `JEV_MODE` differences.
4. Clause 3: compares `AFTER_total` against `floor × BEFORE_total`.
5. Clause 4: counts decisions per gated class (`.class` else `.question`) and requires ≥1 each.
6. Clause 5: scans an optional stats report for unlabelled savings figures.
7. Prints the verdict.

## Paired mutation
`scripts/gates/cm_jev_token_reduction_mutation_test.sh` is the §1.1 paired mutation and the file the release suite
invokes. It supplies a pair whose AFTER exceeds the floor (must FAIL), a pair whose configs differ in a third variable
(must FAIL), and a decisions file missing a gated class (must FAIL) — proving the clauses bind rather than merely
parse.

## Related scripts
- `scripts/gates/cm_jev_detection.sh`, `cm_jev_wiring.sh`, `cm_jev_bootstrap_idempotent.sh` — the sibling Jev gates.
- `scripts/jev/jev-stats.sh` — the estimator whose figures are ESTIMATES, never a substitute for this harness.
- `scripts/lib/gate_env_override.sh` — the guarded-override path for the floor and class list.
- `Constitution.md` §11.4.283, §11.4.141, §11.4.35 — the anchors.

## Last verified
2026-12-04T19:40:00Z — `bash scripts/gates/cm_jev_token_reduction.sh` → exit `2` (BLIND, no harness pair in this
checkout):

```text
CM-JEV-TOKEN-REDUCTION BLIND: no real BEFORE/AFTER harness pair configured (set JEV_BEFORE and JEV_AFTER, or place before.jsonl/after.jsonl in /home/milosvasic/.local/state/jev/evidence); no verdict is possible (rc 2, never a pass)
```
