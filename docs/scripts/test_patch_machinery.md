# test_patch_machinery — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T11:36:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/test_patch_machinery.py` (328 lines).
Tests under test: the runner-patch **machinery** of `fk_index_patch.py` — anchor uniqueness, reuse
validation, and the default patch set.

## Overview

RED/GREEN cases for the machinery that applies runner patches, as opposed to the patches themselves.
Three concerns:

| Concern | Why it needs its own cases |
| --- | --- |
| **anchor uniqueness** | an anchor that matches twice applies to an ambiguous place; an anchor that matches zero times silently applies nothing |
| **reuse validation** | a patch applied twice, or applied to an already-patched tree, must be detected rather than duplicated |
| **default patch set** | which patches are applied by default is a policy that must be pinned — a new patch silently joining the default set changes what every project indexes |

## Prerequisites

- `python3`, `node` for the build paths; fixture patch sets.

## Usage

```sh
python3 test_patch_machinery.py
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every case matched |
| non-zero | at least one disagreed |

## Edge cases

- **Zero-match is not "already applied"**. Conflating them lets a patch report success after an
  upstream rename made it inert — the most dangerous state, because the tree then builds without the
  guarantee and reports a clean run.
- The **default patch set is asserted explicitly**. A default set that grows by accident is how a
  project ends up running a patch nobody reviewed.
- Reuse validation must be idempotent in the safe direction: applying the same patch twice is either
  refused or a byte-identical no-op, and the case pins which.
- Fixtures are synthetic patch sets, so the cases run without a real codegraph installation.

## Related scripts

- [`test_patch_machinery_mutations`](test_patch_machinery_mutations.md) — the paired mutation proof
  for the reuse-manifest and skip-contract cases.
- [`test_mcpro1_shape`](test_mcpro1_shape.md), [`test_datafrag1_shape`](test_datafrag1_shape.md) —
  the shape contracts for two real patches.
- `fk_index_patch.py` — the machinery under test.

## Last verified date

2026-12-05 — the whole file's header concerns read at this revision. Not executed.
