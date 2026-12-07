# doc_integrity_gate.sh — pre-export / pre-commit hard gate hook for the doc-integrity validator

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:44:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The mandatory-before-export seam for the doc-integrity validator. It is called from
`scripts/testing/sync_all_markdown_exports.sh`, the Docs Chain `verify` step and `scripts/commit_all.sh`
so that **export or commit is REFUSED** on any integrity FAIL.

The ordering matters and is the reason this is a separate script rather than a flag on the validator:
rendering a divergent source into four formats multiplies the defect across HTML/PDF/DOCX, so the
integrity check runs **first**, before any render.

## Prerequisites

`bash`, `go` (the validator is built on demand unless `$DOC_INTEGRITY_BIN` points at a prebuilt
binary), and a consumer-owned checkset (for example `.atmosphere/doc_integrity/checkset.yaml`).

## Usage examples

```bash
bash scripts/doc_integrity/wire/doc_integrity_gate.sh .atmosphere/doc_integrity/checkset.yaml
bash scripts/doc_integrity/wire/doc_integrity_gate.sh checkset.yaml . --divergence-class-only
DOC_INTEGRITY_BIN=/usr/local/bin/doc-integrity bash scripts/doc_integrity/wire/doc_integrity_gate.sh checkset.yaml
```

Exit codes, which the caller **must** honour: `0` PASS — no findings, proceed; `1` FAIL — findings
present, export/commit must be refused; `3` SKIP — a source or the Go toolchain is unavailable.

## Edge cases

**`--divergence-class-only` narrows the refusal set, on purpose.** The integrity findings split into
two families: the cross-document **divergence** classes (`DEDUP`, `TIMELINE`, `CROSS-DOC`,
`STRUCTURAL`) and the plan-data **INTEGRITY** classes (orphan references, `Status`↔`Type` mismatches,
location↔status data defects). Under this flag only the divergence classes refuse; the integrity
classes are surfaced but not enforced, because plan-data correctness is an operator decision the gate
reports rather than makes. The flag is a ratchet step to be dropped once the plan's orphan-dependency
rows are corrected — not a permanent setting.

**SKIP is a distinct code, not a quiet PASS.** `3` means a source or the toolchain is missing, so the
caller can decide per-seam whether that is acceptable. A wrapper that treats non-zero as "bad" without
reading `3` will refuse commits on hosts that simply lack `go`.

**The checkset is consumer-owned.** This gate never ships a default checkset: the set of documents and
the invariants applied to them are the consumer's declaration, and an absent checkset is a usage error
rather than an empty, always-passing run.

## Internal behaviour

The script resolves its module directory, uses `$DOC_INTEGRITY_BIN` when set and otherwise builds the
validator once, then runs `doc-integrity verify` against the checkset with the repository root as the
base the source paths resolve against. Findings are printed verbatim before the exit code, so the
refusal names what must be fixed. Under `--divergence-class-only` the finding list is partitioned by
class before the refusal decision.

## Related scripts

`CM-DOC-INTEGRITY-VALIDATION.gate.sh` (the pre-build gate that asserts this seam is wired) ·
`scripts/testing/sync_all_markdown_exports.sh` (the export seam that calls this hook) ·
`scripts/commit_all.sh` (the commit path that calls it too).

## Last verified

2026-11-02.
