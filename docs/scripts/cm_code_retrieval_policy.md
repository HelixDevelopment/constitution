# cm_code_retrieval_policy.sh — CM-CODE-RETRIEVAL-POLICY gate

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T01:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Checks](#checks)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Asserts that the mandated tiered code-retrieval policy (§11.4.78 CodeGraph, §11.4.275 Lumen) is
**declared for every agent platform this repository supports**, **pointed at the sanctioned
wrappers**, and **actually serving** — proved by a real MCP round trip, not by reading config files.

| Tier | Question shape | Mechanism | Wrapper |
| --- | --- | --- | --- |
| TIER 1 | structural | CodeGraph | `scripts/codegraph/codegraph_mcp.sh` |
| TIER 2 | semantic / intent | Lumen | `scripts/lumen/lumen_mcp.sh` |
| TIER 3 | native read | `read`/`grep` | last resort only |

Policy document: `docs/guides/TIERED_CODE_RETRIEVAL_POLICY.md`. Agent-facing skill:
`skills/tiered-code-retrieval/SKILL.md`.

## Prerequisites

bash, python3, and the project's own wrappers. The live checks spawn each server once (read-only).

## Usage

```bash
scripts/gates/cm_code_retrieval_policy.sh                     # full audit (live round trips included)
scripts/gates/cm_code_retrieval_policy.sh --project DIR       # audit another checkout
scripts/gates/cm_code_retrieval_policy.sh --config-only       # declarations only, no round trips
scripts/gates/cm_code_retrieval_policy.sh --timeout 20        # per-round-trip budget
```

Exit codes: `0` PASS · `1` FAIL · `2` BLIND (a round trip could not even be attempted) ·
`3` SKIP (nothing declared, `--config-only`).

## Checks

* **C1** `.mcp.json` (Claude Code) declares `codegraph` + `lumen` via the sanctioned wrappers.
* **C2** `.pi/mcp.json` (Pi) — same.
* **C3** `opencode.json` (OpenCode) — same, in the `mcp` block with `type: local`.
* **C4** the policy document exists and carries the tier markers (`CodeGraph`, `Lumen`, `native
  read`, `TIER 1`, `TIER 2`).
* **C5** the skill exists and carries the same markers.
* **C6 / C6b** the declared CodeGraph server answers `initialize` → `tools/list` with
  `codegraph_status` **and** `codegraph_explore` — the **unforgeable challenge**: a file-reading
  agent cannot fabricate an MCP tool list, so a PASS proves the server is genuinely reachable.
* **C7** the declared Lumen server answers with `semantic_search`.
* **C8** every wrapper the configs name exists and is executable.

## Edge cases

* A registration pointing at a **stock** `codegraph`/`lumen` instead of the wrapper fails C1–C3: the
  stock CodeGraph server is **not** read-only (it auto-syncs on file changes), which is exactly the
  class of second code path §11.4.28 forbids.
* A **user-scope** registration of the same name can shadow the project one (measured 2026-12-05:
  `claude mcp get codegraph` resolved to the user-scope `codegraph serve --mcp` while the project
  wrapper was ignored). The repository cannot and must not edit `~/.claude` / `~/.pi`; the operator
  action is recorded in `docs/qa/codegraph_lumen_2026-12-05/APPLY.md`.
* `--config-only` does not measure the servers and says so in its PASS line — it exists for the
  paired mutation test, never as a way to claim the servers work.

## Internal behaviour

Static checks run in one `python3` pass over the three configs; live checks feed three JSON-RPC
lines (`initialize`, `notifications/initialized`, `tools/list`) to the wrapper over a held-open
pipe and parse the `tools/list` result. A wrapper that exits without a `tools/list` response is
BLIND, which counts as a failure (an MCP server that answers nothing is not a server).

## Related scripts

* `scripts/gates/cm_codegraph_mcp_health.sh` — deeper CodeGraph health (H1..H9).
* `scripts/gates/cm_code_retrieval_policy_mutation_test.sh` — the paired §1.1 mutation.
* `scripts/bench/retrieval_bench.py` — the measured three-route comparison.

## Last verified

2026-12-05 — gate PASS (8 checks, both live round trips green); paired mutation test 6/6 (control
passes, five planted defects each make the gate refuse).
