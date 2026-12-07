# cm_issues_sync_pipeline_proof_mutation_test.sh — the §1.1 proof that the sync facade and its inbound path cannot leak, overwrite or bypass dry-run

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:29:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [The P8 honest boundary](#the-p8-honest-boundary)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_issues_sync_pipeline_proof.sh`
(`CM-ISSUES-SYNC-PIPELINE-PROOF`, the §11.4.300 facade plus the inbound clause C7). The clean copy must
pass; eight planted defects must each make the gate fail:

| Id | Planted defect |
| --- | --- |
| `P1` | the apply conflict guard removed |
| `P2` | tracker text rendered **outside** a fence (so remote text can inject markdown/HTML) |
| `P3` | the secret scan removed from inbound text |
| `P4` | `pull` ignoring dry-run |
| `P5` | a **footer-keyed** (engine-owned) issue re-imported — the §11.4.300(B) loop |
| `P6` | proposals overwritten |
| `P7` | the facade printing the token **value** |
| `P8` | the template edited into an invalid Docs Chain context — *only when `docs_chain` is available* |

`P5` is the loop-prevention case: an issue created by the mirror carries a hidden footer, and the
inbound path must recognise it and never re-import it. Without that, §11.4.300(B)'s "one-way mirror"
becomes a feedback loop between the database and a remote tracker.

`P7` is the §11.4.10 credential case: a facade that echoes the token value is a leak in the one place
operators look when debugging.

### The P8 honest boundary

`P8` needs a `docs_chain` the **gate** will actually honour, and the gate reads `DOCS_CHAIN_BIN` only
through `cm_gate_env_set` (`kind=path`), so an ambient value is ignored outside `HELIX_TEST_MODE=1`.
When no such binary exists the case prints `META NOTE: P8 skipped (no docs_chain binary the gate would
honour)` rather than passing silently. That is the right shape: a skipped case is announced, never
counted as a kill.

## Prerequisites

`bash`, `python3`, `sed`, `mktemp -d`, the pipeline module, the payload builder and the template. Temp
dir only. `docs_chain` on `PATH` (or a test-mode install via `DOCS_CHAIN_BIN` with
`HELIX_TEST_MODE=1`) for `P8`.

## Usage examples

```bash
bash scripts/gates/cm_issues_sync_pipeline_proof_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `META PASS` — every mutation made the gate fail and the clean copy passed |
| `1` | `META FAIL` — a survivor |
| `-` | **no environment/BLIND code** |

Note the `P8` skip is recorded as a NOTE inside an overall `0`, never as a pass of that case.

## What a FAIL means, and the top three causes

1. **`P5` survived** — an engine-owned issue is re-imported. The mirror now feeds itself, and workable
   items can duplicate indefinitely.
2. **`P7` survived** — the token value is printed. Treat this as a live credential exposure and rotate
   (§11.4.10), not as a lint issue.
3. **`P2`/`P3` survived** — remote text reaches the local render path unfenced, or unscanned. That is
   an injection surface into every document the pipeline generates.

## Related scripts

- `scripts/gates/cm_issues_sync_pipeline_proof.sh` — the gate.
- `scripts/issue_sync/` — the facade, pipeline, payload builder and template.
- `scripts/gates/cm_issue_sync_verifier_proof_mutation_test.sh`, `cm_issue_sync_template_default_off_mutation_test.sh` — the other two §11.4.300 pairs.
- `Constitution.md` §1.1, §11.4.300, §11.4.10, §11.4.106.

## Last verified

2026-12-05T04:29:00Z — read directly from
`scripts/gates/cm_issues_sync_pipeline_proof_mutation_test.sh` (lines 1–9 and the tail). Not executed here.
