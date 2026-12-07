# test_patch_machinery_mutations — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T11:38:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Why the skip contract needs a mutation](#why-the-skip-contract-needs-a-mutation)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/test_patch_machinery_mutations.sh` (79 lines).
Tests under test: the reuse-manifest and skip-contract cases of
[`test_patch_machinery`](test_patch_machinery.md).

## Overview

The paired §1.1 mutation proof for those cases (review round 2 I1-5 / I1-6 of the full-suite fix
vehicle, reviewer mutants N1a, …). It exists because the reuse manifest and the skip contract are
exactly the kind of bookkeeping that a suite asserts "happens" without ever proving a broken version
would be caught.

## Prerequisites

- `bash`, `python3`; the machinery and its suite.

## Usage

```sh
bash scripts/codegraph/tests/test_patch_machinery_mutations.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every mutant killed |
| non-zero | a survivor |

## Why the skip contract needs a mutation

A skip ("this patch is already applied") is the comfortable answer: it ends the run green. A mutant
that makes every tree look already-patched is only detectable if some case requires the patch to
actually apply when it is not present — which is what a mutation proves.

The mirror case matters too: a mutant that makes nothing ever skip means re-running the machinery
re-applies patches and can corrupt a tree on the second run.

## Edge cases

- Reviewer mutants are named in the header (N1a, …); a survivor from an **independent** reviewer is
  the most valuable kind of finding, so those ids belong in the record, not just the author's own.
- Mutations are applied to a copy of the machinery, never the tracked file.
- A mutant that breaks the Python syntax is not a kill: the case must fail because the behaviour
  changed, not because the module cannot be imported.

## Internal behaviour

Per mutant: copy the machinery, apply the single edit, run the named cases, require FAIL, record →
summary.

## Related scripts

- [`test_patch_machinery`](test_patch_machinery.md) — the oracle.
- [`test_mcpro1_shape`](test_mcpro1_shape.md) — the shape contract for a real patch applied by this
  machinery.
- `fk_index_patch.py` — the machinery.

## Last verified date

2026-12-05 — the whole file (79 lines) header and review-round provenance read at this revision. Not
executed.
