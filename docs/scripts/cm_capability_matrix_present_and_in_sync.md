# cm_capability_matrix_present_and_in_sync.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Honest boundary](#honest-boundary)
- [Related](#related)
- [Last verified](#last-verified)


## Overview

`CM-CAPABILITY-MATRIX-PRESENT-AND-IN-SYNC` — §11.4.254(B)/(C). §11.4.254(C) requires one capability matrix declaring, per component, boot-time invariants, capabilities OFFERED and capabilities REQUIRED from others. A matrix that drops a boot-invariant class, or names an upstream the repository does not declare, is out of sync — an undeclared upstream is invisible to contract testing (§11.4.244) and to the dependency preflight (§11.4.233(G)).

## Prerequisites

`bash` 4+, `git` (the tracked check), `python3` (cell parsing).

## Usage examples

```bash
bash scripts/gates/cm_capability_matrix_present_and_in_sync.sh [--root DIR] [--matrix FILE] [--quiet]
```

Exit codes: `0` PASS · `1` FAIL · `2` BLIND · `3` SKIP · `64` usage.

## Edge cases

- No matrix ⇒ exit 3 SKIP (latent binding), never a PASS.
- A matrix present but not git-tracked ⇒ FAIL (§11.4.215: untracked is not binding).
- Cell splitting honours ESCAPED pipes: an entry-point cell carries a backslash-pipe and a naive split shifts every later column (measured on the scheduled-work row).
- Component numbers must be unique and sequential; a zero-row matrix is a FAIL, not a vacuous PASS.

## Internal behaviour

A needle proves the extractor counts component rows and reads their Offers cell; the gate then checks the §11.4.44 header, the table shape, one §11.4.254(A) class cited per row, the upstream section, and joins every `submodules/<name>` against .gitmodules.

## Honest boundary

proves the matrix is complete in the anchor's four parts and that its declared upstream set matches .gitmodules; it does not prove any cell's claim is true, does not discover an upstream used but omitted, and does not date-check the measured-state section.

## Related

cm_capability_matrix_present_and_in_sync_mutation_test.sh, CM-BOOT-TIME-INVARIANT-ASSERTED, CM-DEPENDENCY-POINTER-PREFLIGHT-FAIL-CLOSED, docs/services/CAPABILITY_MATRIX.md

## Last verified

2026-12-06T00:00:00Z — the gate and its paired mutation test both run green on this tree.
