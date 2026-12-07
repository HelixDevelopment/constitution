# cm_codegraph_single_writer_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:50:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

The paired §1.1 mutation test for
[`cm_codegraph_single_writer`](cm_codegraph_single_writer.md). It proves the gate is not decoration:
each mutation removes or violates **one** assertion, and the corresponding named check MUST flip
`PASS` → `FAIL` (or `PASS` → `BLIND` for the control needle).

This matters more than usual for this gate. Its whole purpose is to keep a **second index writer** from
existing — and a previous second writer (`scripts/codegraph_sync.sh` running `${CG} sync .`) survived
for a long time precisely because a literal-only scanner could not see the indirect shape. A mutation
test that only exercises the literal shape would reproduce that blind spot rather than catch it.

## Prerequisites

- `bash` >= 4
- the repo tree as-is (no build step)
- the gate under test and `scripts/codegraph/codegraph_mcp.sh`

## Usage examples

```bash
bash scripts/gates/cm_codegraph_single_writer_mutation_test.sh
```

Exit `0` means every mutation was **KILLED** — that is the pass condition. Non-zero means a mutation
**survived**, which is a defect in the gate, not a flaky test.

## Edge cases

- **A surviving mutation is the finding.** Never relax the mutation to make the test pass; the mutation
  models a real way the invariant breaks.
- **Mutations run on a COPY in a temporary tree.** The tracked gate is never modified, and its sha256 is
  compared before and after — if the digest changes, the test itself is corrupting the tree and that is
  a failure.
- **The indirect and argv shapes are mandatory mutations.** A mutation set that only tests the literal
  `codegraph sync .` form does not prove the scanner sees `CG=codegraph … ${CG} sync .` or
  `["codegraph", "sync"]`. Those are the shapes that historically escaped.
- **A control-needle mutation must produce BLIND, not FAIL.** If removing the needle yields a clean
  PASS, the scan is blind and every other result from it is worthless (§11.4.201(7)).

## Internal behaviour

For each case the test copies the tree, applies exactly one mutation, runs the gate against the copy,
and asserts the gate's verdict for that case: the writer census must see an added indirect writer, must
see an added argv writer, must reject a writer outside the closed allow-list, must accept a line
carrying `codegraph-guard: allow <reason>` and must reject one with an empty reason, and the
registration check must reject stock `serve --mcp` while accepting the `--no-watch` wrapper form. A
final unmutated case asserts the copy still PASSes, so the test cannot pass by making the gate refuse
everything — the §11.4.201(1) false-positive guard.

## Related scripts

- [`cm_codegraph_single_writer`](cm_codegraph_single_writer.md) — the gate under test
- [`repoint_mcp_registrations`](repoint_mcp_registrations.md) — the APPLY step that makes the gate pass
- [`codegraph_mcp`](codegraph_mcp.md) — the read-only wrapper the registration must use

## Last verified date

2026-12-05
