# cm_procedures_docs_present — operator guide (§11.4.18)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T22:40:00Z |
| Status | active |
| Anchor | §11.4.19 |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)


## Overview

Asserts the tracked-item procedure document SET before anything asserts its column alignment: `docs/Issues.md`, `docs/Issues_Summary.md`, `docs/Fixed.md`, `docs/Fixed_Summary.md` and `docs/CONTINUATION.md` all exist, are non-empty, carry an H1 title, the two summaries carry BOTH a Status and a Type column, and no document consists only of a TODO/TBD/FIXME placeholder body.

The verdict contract is the same in every branch: **0** PASS, **1** FAIL, **2**
BLIND (an input the instrument cannot read — never PASS, §11.4.201(4)), **3**
SKIP (the subject is genuinely absent — latent binding per §11.4.96, never PASS).
A control needle is consulted before any PASS or any empty-derived verdict, so a
blind instrument reports blindness rather than a clean zero (§11.4.201(7)(b),
§11.4.273).

## Prerequisites

- `bash` 4+ with `grep`, `sed`, `awk`.
- Read-only: the gate writes nothing and executes none of the commands it
  inspects.
- No network, no credentials, no database.

## Usage examples

```bash
# the default: judge the gate's own repository
bash scripts/gates/cm_procedures_docs_present.sh

# judge another checkout
bash scripts/gates/cm_procedures_docs_present.sh --root /path/to/project

# the paired §1.1 mutation test (proves the gate can FAIL)
bash scripts/gates/cm_procedures_docs_present_mutation_test.sh
```

The gate judges presence and shape, never the correctness of any row: per-item accuracy stays with the sibling gates (`CM-ITEM-TYPE-TRACKING`, `CM-CLOSURE-VOCAB-TYPE-AWARE`, `CM-FIXED-SUMMARY-SYNC`).

## Edge cases

- Additional columns are compliant (a summary that adds ATM ID or Reopens columns PASSES) — the §11.4.201(1) false-positive guard.
- An EMPTY document FAILs on its own condition rather than blinding the instrument; the control needle is taken from the first present non-empty document.
- A project with none of the five documents SKIPs (exit 3).

## Internal behaviour

Presence is counted first, then the needle, then per-document emptiness/title, then the two summary header rows (a single `grep -m1 "^|"` per summary), then the placeholder-body check, which only applies when a document has no prose body at all.

## Related scripts

- `docs/Issues_Summary.md` / `docs/Fixed_Summary.md` — the summaries whose Status+Type columns the §11.4.19 alignment clause needs.
- `docs/CONTINUATION.md` — the §12.10 resumption document.

- `scripts/gates/cm_procedures_docs_present_mutation_test.sh` — the paired §1.1 mutation test.
- `config/constitution_rules_sweep.tsv` — the §11.4.32 sweep row that runs the
  gate together with its pair.

## Last verified

2026-12-07 — gate PASS against `main` of this repository; the paired mutation
test reports every sub-case GREEN.
