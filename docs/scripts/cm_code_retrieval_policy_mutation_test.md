# cm_code_retrieval_policy_mutation_test.sh — paired §1.1 mutation

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T02:15:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Proves `scripts/gates/cm_code_retrieval_policy.sh` is not decoration. It builds a throwaway copy of
the audited surface, plants **one** defect at a time, and requires the gate to refuse. A gate that
stays green while a platform registration, the sanctioned-wrapper pointer, a policy marker or a live
server is broken is a §11.4 PASS-bluff.

| Case | Planted defect | Expected |
| --- | --- | --- |
| `M0` | none (control) | gate **PASSes** — a gate that fails everything proves nothing |
| `M1` | `lumen` removed from `.pi/mcp.json` | FAIL (C1-C3-C8) |
| `M2` | Claude's `codegraph` pointed at the stock `codegraph serve --mcp` | FAIL (C1-C3-C8) — the stock server is not read-only |
| `M3` | `TIER 2` marker removed from the policy document | FAIL (C4) |
| `M4` | `TIER 1` marker removed from the skill | FAIL (C5) |
| `M5` | codegraph wrapper replaced by `exit 0` (a server that answers nothing) | FAIL (C6/C6b) — BLIND counts as failure |

## Prerequisites

bash, python3, and the repository's own configs/doc/skill/wrappers (they are copied, never modified).

## Usage

```bash
scripts/gates/cm_code_retrieval_policy_mutation_test.sh            # exit 0 iff control passes and all mutants fail
scripts/gates/cm_code_retrieval_policy_mutation_test.sh --keep     # keep the scratch tree for inspection
scripts/gates/cm_code_retrieval_policy_mutation_test.sh --project DIR
```

Output: one `MUTATION <case> OK|BROKEN …` line per case, then `TOTAL mutations=N broken=M`. Exit `0`
only when every planted defect was caught.

## Edge cases

* `M5` runs the **live** checks (no `--config-only`), so it also proves the gate distinguishes "a
  script exists" from "a server answers" — the distinction that let a dead MCP registration look
  healthy in the incident this gate was written for.
* All work happens under `mktemp -d`; the real configs are only read.
* A missing wrapper in the copy makes `M0` fail first, which is reported as `BROKEN` rather than
  silently shifting blame to a mutant.

## Related scripts

* `scripts/gates/cm_code_retrieval_policy.sh` — the gate under test.
* `docs/scripts/cm_code_retrieval_policy.md` — the gate's checks and exit codes.

## Last verified

2026-12-05 — `TOTAL mutations=6 broken=0`: the control PASSed and all five planted defects were caught.
