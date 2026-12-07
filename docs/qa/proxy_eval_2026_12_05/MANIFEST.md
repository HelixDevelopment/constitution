# Input provenance — CON-650

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-06T09:52:46Z |
| Status | active |

## Table of contents

- [Checksums](#checksums)
- [Why these six](#why-these-six)
- [Honest gaps in this input set](#honest-gaps-in-this-input-set)

Every payload is a **real artefact from this repository**, not synthetic filler.
Each was chosen to represent one class of content an agent actually pays for.

| # | File | Tokens (cl100k) | Bytes | Where it came from / how to regenerate |
| --- | --- | --- | --- | --- |
| P1 | `P1_gate_run.log` | 2,483 | 8,585 | Real output of eight pre-build gates run from the repo root: `cm_badge_self_validated`, `cm_control_needle_required`, `cm_codegraph_mcp_health`, `cm_constitution_index_fresh`, `cm_core_scripts_project_literal_free`, `cm_anchor_block_integrity`, `cm_helix_deps_manifest_present`, `cm_chain_integrity_detects_alteration`. Reproduce: `commands.sh` step 1. |
| P2 | `P2_red_test_log.txt` | 2,065 | 7,358 | A **captured RED run** already committed at `docs/qa/sync_upstreams_2026_11_13_r4/red_r3_integration.txt`. Verbatim copy. |
| P3 | `P3_gotest_verdicts.txt` | 31,244 | 142,459 | A real `go test` verdict log at `docs/qa/engine_idgrammar_2026_11_17/gotest_r2_run1_verdicts.txt` (961 per-test verdict lines). Verbatim copy. |
| P4 | `P4_findings_ledger.jsonl` | 101,883 | 371,428 | The live zero-shortcomings ledger, `docs/findings/zero_findings_ledger.jsonl` (1,311 records). Verbatim copy. |
| P5 | `P5_codegraph_explore.txt` | 7,181 | 25,226 | Real CodeGraph output: `codegraph explore "how does the reporting directive engine parse actions" --no-color` (621 lines, 136 symbols, 8 files). |
| P6 | `P6_source_read_db.go.txt` | 15,535 | 59,610 | A real source file read, `scripts/workable-items/cmd/workable-items/db.go` (1,310 lines). Verbatim copy. |

## Checksums

```text
74f3589fd9804c36fd8da99c66f8b190510a1a22aa104f84cf5014aa7f3d3017  inputs/P1_gate_run.log
4abecde9836018d6620b2d0c2e10cbdfbdd63a0aeea4b45240aff2b05cd7f872  inputs/P2_red_test_log.txt
8b7803a85d5d4936dd1a13e7b2e41a2e8bd045e303e0d4f85501856e8d85b116  inputs/P3_gotest_verdicts.txt
e3ca90d45b336bdc697ab172d52a31e66cc46b5ba08698eba25143eba76d92eb  inputs/P4_findings_ledger.jsonl
9bc39267df01ff7f2f23ea4204197864b257d6e84dbef5321d8e556843f6d604  inputs/P5_codegraph_explore.txt
1d079d0ac5f770006caca32af0d5e048ba3ba519b69ff1a2d1a644282b5d6045  inputs/P6_source_read_db.go.txt
```

## Why these six

| Class | Payload | Why it is in the set |
| --- | --- | --- |
| noise the tool should compress | P1, P2, P3 | build/test/gate output: high redundancy, low information density per token |
| dense retrieval that must not be mangled | P5 | CodeGraph is already a signal-dense, pre-digested result |
| dense structured data | P4 | a ledger whose value is the complete record set, not its shape |
| content the agent acts on | P6 | a source file it will edit from — any elision is data loss |

## Honest gaps in this input set

* No Lumen payload: `lumen search` returned no results for this project at
  evaluation time (project not indexed for it), so the Lumen dimension rests on
  the CodeGraph measurement plus llmslim's `mcp=False` default, not on a direct
  Lumen capture.
* The CodeGraph symbol extractor in `tools/measure.py` finds 0 symbols in P5, so
  the per-symbol dimension of P5 is reported **INVALID**, not passed.
