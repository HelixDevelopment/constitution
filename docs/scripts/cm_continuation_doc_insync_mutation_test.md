# cm_continuation_doc_insync_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Sub-cases](#sub-cases)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview
Paired §1.1 mutation test for the `CM-CONTINUATION-DOC-INSYNC` gate (§12.10). It proves the gate is genuinely
load-bearing rather than decoration: a golden-good fixture must PASS, and every distinct DEFECT CLASS the gate
claims to detect must make it FAIL citing that class's own reason, while an absence-style input must SKIP
rather than PASS.

## Prerequisites
- `bash` and `git`; every sub-case runs in its own disposable `mktemp -d` scratch repository, so the real
  working tree is never touched (§11.4.84, §11.4.287).

## Usage examples
```bash
scripts/gates/cm_continuation_doc_insync_mutation_test.sh.sh
```

## Sub-cases
- T1 golden-good document → PASS
- T2 revision header row removed → `NO_REVISION_HEADER`
- T3 unparseable Last modified → `BAD_TIMESTAMP`
- T4 Last modified in the future → `FUTURE_TIMESTAMP`
- T5 placeholder body → `TOO_THIN`
- T6 committed conflict markers → `CONFLICT_MARKERS`
- T7 present but untracked → `UNTRACKED`
- T8 no document at all → SKIP
- T9 restore → PASS

## Exit codes
| Code | Meaning |
| --- | --- |
| 0 | every sub-case behaved as required |
| 1 | at least one sub-case did not — the gate is not proven load-bearing |

## Edge cases
- Each expected FAIL is matched on the gate's own reason code, never on an exit status alone, so a gate that
  failed for the WRONG reason is caught.
- The final sub-case restores the good fixture and requires PASS again: a gate that can never return to green
  is as unusable as one that never reddens.
- Mutations change the CONDITION under test (the file, header, registry row, invocation or config), never the
  gate script or an artefact of it.

## Related scripts
- `scripts/gates/cm_continuation_doc_insync.sh` — the gate under test.
- `docs/scripts/cm_continuation_doc_insync.md` — the gate's own guide.

## Last verified date
2026-12-07 — all sub-cases behaved as required.
