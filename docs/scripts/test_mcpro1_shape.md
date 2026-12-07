# test_mcpro1_shape — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T11:32:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Why a shape test exists at all](#why-a-shape-test-exists-at-all)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/test_mcpro1_shape.sh` (203 lines).
Tests under test: patch `mcpro1` and its application by `fk_index_patch.py`.

## Overview

Guard the runner-patch **SHAPE contract** (CON-637): `mcpro1` must **BUILD against the INSTALLED**
codegraph, and its read-only guarantees must be present **in the built runner**.

That is a different question from [`test_mcp_readonly`](test_mcp_readonly.md), which asks what the
built runner *does*. This suite asks whether the patch still **applies** — the failure mode after a
codegraph upgrade.

## Prerequisites

- `bash`, `git`, `node`, a buildable installed codegraph.

## Usage

```sh
bash scripts/codegraph/tests/test_mcpro1_shape.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | the patch applies, the artifact builds, and the guarantees are present in it |
| non-zero | the shape contract broke — **treat as a codegraph-upgrade incompatibility**, not a test failure to ignore |

## Why a shape test exists at all

The patch is a set of textual/structural edits against an upstream package. When upstream changes a
function's shape, the patch can:

- apply cleanly and **silently miss** its target (the anchor still matches something else);
- fail to apply (loud, and easy); or
- apply and compile while the guarantee is no longer in the built output.

Only the third is dangerous, and only an assertion on the **built artifact** catches it. That is why
this suite inspects the built runner rather than the patch's source.

## Edge cases

- A codegraph upgrade must run this suite **before** the new version is adopted. A green
  `test_mcp_readonly` on a stale build tells you nothing about the new one.
- The check is on the artifact, not on `--print` output of the patch tool: a patch tool that reports
  success while the guarantee is absent is exactly the state the shape contract catches.
- "Buildable" means the actual build path, not a syntax check: several upstream shapes typecheck and
  fail at bundle time.
- An unbuildable tree is reported as a shape break with the build output, never as a skip.

## Related scripts

- [`test_datafrag1_shape`](test_datafrag1_shape.md) — the sibling shape contract for `datafrag1`,
  which additionally asserts the classifier is **in** the artifact and the skip behaviour is observed
  at runtime on both extraction paths.
- [`test_patch_machinery`](test_patch_machinery.md) — the patch machinery's own cases.
- [`test_mcp_readonly`](test_mcp_readonly.md) — the behavioural counterpart.

## Last verified date

2026-12-05 — the whole file's header purpose read at this revision. Not executed.
