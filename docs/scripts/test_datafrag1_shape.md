# test_datafrag1_shape — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T11:34:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/test_datafrag1_shape.sh` (337 lines).
Tests under test: patch `datafrag1` and its application by `fk_index_patch.py`.

## Overview

Three claims, all about the **built artifact** rather than the patch's source:

1. `datafrag1` must **BUILD against the INSTALLED codegraph**;
2. its **classifier must be IN the built artifact**;
3. the **skip behaviour must be OBSERVED at RUNTIME on BOTH extraction paths**.

Claim (2) is the interesting one. A patch can add a classifier to a source file that the bundler then
does not include — the tree looks right, the build succeeds, and the classifier is simply absent from
what runs. Only an assertion on the artifact catches that. It is the §11.4.108 SOURCE → ARTIFACT →
RUNTIME ladder applied to a runner patch.

## Prerequisites

- `bash`, `git`, `node`, a buildable installed codegraph.

## Usage

```sh
bash scripts/codegraph/tests/test_datafrag1_shape.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | patch applies, artifact builds, classifier present, skip behaviour observed on both paths |
| non-zero | a shape break or an unobserved behaviour |

"The skip behaviour must be OBSERVED at RUNTIME on **BOTH** extraction paths" is a deliberate
redundancy: an artifact-level grep for the classifier proves presence, not effect; a runtime check on
one path proves one path. Both paths plus presence is the smallest set that cannot be satisfied by an
absent or inert patch.

## Edge cases

- An unbuildable tree is a shape break with the build log; never a skip.
- A codegraph upgrade is the trigger: run this **before** adopting the new version.
- The classifier check must read the built bundle, not the patched source file — reading the source
  restates the patch and proves nothing.
- Fixture indexes stay under `$TMPDIR`; a real project index must not be touched by a shape test.

## Related scripts

- [`test_mcpro1_shape`](test_mcpro1_shape.md) — the sibling shape contract.
- [`test_patch_machinery`](test_patch_machinery.md) — anchor uniqueness, reuse and the default patch
  set.
- `fk_index_patch.py` — applies both patches.

## Last verified date

2026-12-05 — the whole file's header claims read at this revision. Not executed.
