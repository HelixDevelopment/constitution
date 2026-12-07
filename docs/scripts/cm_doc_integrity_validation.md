# cm_doc_integrity_validation.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [What the condition is](#what-the-condition-is)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Honest boundary (§11.4.6)](#honest-boundary-1146)
- [Related](#related)
- [Last verified](#last-verified)

## Overview
The `CM-DOC-INTEGRITY-VALIDATION` gate for **§11.4.186**. §11.4.41 step 3 requires **zero conflict markers
committed anywhere** after an integration, and a CRLF shebang does not execute (`bash: ...: /usr/bin/env: bad
interpreter`) — the corruption class that anchor names. This gate is the mechanical reader of both, over the
tracked file set of the repository it runs in.

## What the condition is
For the declared scope (default: the whole repository minus declared excludes):

1. **no** in-scope tracked text file contains a merge-conflict marker line — `<<<<<<<`, a bare `=======`,
   `>>>>>>>`, `|||||||`;
2. **no** in-scope tracked executable source (`*.sh`, `*.py`) carries CRLF line endings.

Scope is **declared consumer data**: `--exclude <prefix>` (repeatable). Defaults:
`submodules/` (third-party trees, §11.4.28), `.pi/` (agent scratch, §11.4.11) and `docs/qa/` (captured
evidence transcripts, §11.4.5/§11.4.11 — a recording of a merge rehearsal legitimately contains the marker
trio it captured; refusing it would be a §11.4.201(1) false-positive refusal of a correct artefact).

The CRLF rule is scoped to executable source on purpose: a captured QA/probe log may carry CRLF because it
records what a remote shell emitted.

## Prerequisites
`bash`, `git`, `mktemp`. Run inside the repository (or pass `--root`).

## Usage examples
```bash
# live tree, default scope
bash scripts/gates/cm_doc_integrity_validation.sh

# widen the scope: measure the evidence captures too
bash scripts/gates/cm_doc_integrity_validation.sh --exclude __nothing__/

# add another exclude (prefixes are cumulative with the defaults only when passed explicitly)
bash scripts/gates/cm_doc_integrity_validation.sh --exclude vendor/
```

## Edge cases
| Case | Result |
| --- | --- |
| committed marker trio in a tracked doc | FAIL `reason=CONFLICT-MARKER-OURS` (and `-SEPARATOR`, `-THEIRS`, `-BASE`) |
| CRLF in a tracked `*.sh` / `*.py` | FAIL `reason=CRLF-LINE-ENDING` |
| marker inside a declared excluded prefix | not measured (the exclusion is data, not a hole — the mutation test lifts it and the marker is found) |
| scope matches zero tracked text files | SKIP (exit 3), never a PASS |
| not a git work-tree | BLIND (exit 2), no verdict line |
| scanner blind to markers or CRLF, or flags a clean file | BLIND (exit 2) via the control needles |

## Internal behaviour
One `awk` scanner per corruption class is used for **both** the real tree and the needles, so the needle proves
the *same* code path sees the defect (§11.4.201(7)(b)). The needles require: marker visible, CRLF visible, and a
known-clean file left alone (a scanner that flags everything is equally blind, and would produce a false FAIL).
Binary/unknown extensions are skipped rather than read as corrupt because their bytes contain `0x0d`.

## Honest boundary (§11.4.6)
Proves the two named corruption classes are absent from the **declared** scope. It does not prove a document is
correct, current or well-formed prose, and a file excluded by the declared prefix list is not measured — the
exclude list is reviewed data, not a discovered set.

## Related
- `Constitution.md` §11.4.186, §11.4.41, §11.4.201, §11.4.273, §11.4.35
- `scripts/gates/cm_doc_integrity_validation_mutation_test.sh` — paired §1.1 mutation test (8 sub-cases)
- `config/constitution_rules_sweep.tsv` — §11.4.32 sweep row

## Last verified
2026-12-07 — live tree `PASS` (5,571 in-scope tracked files, 0 failures); paired mutation test `PASS`
(conflict markers, a bare separator, CRLF in a tracked script, the exclusion honoured then lifted, the honest
SKIP and the BLIND path).
