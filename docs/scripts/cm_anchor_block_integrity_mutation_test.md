# cm_anchor_block_integrity_mutation_test — paired mutation test for `cm_anchor_block_integrity`

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-06 |
| Last modified | 2026-12-23T18:15:21Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [What is asserted](#what-is-asserted)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Cross-references](#cross-references)
- [Last verified](#last-verified)


## Overview

The §1.1 paired mutation test for `scripts/gates/cm_anchor_block_integrity.sh` (§11.4.227). It proves
the gate can FAIL: each case mutates the condition the gate asserts and requires
the gate to reject it, then restores and requires it to pass again. A gate that
cannot fail is decoration, so this test is what makes `cm_anchor_block_integrity` an assertion
rather than a comment.

## Prerequisites

- `bash` 4+, `mktemp`
- Read access to the repository tree (cases build scratch fixtures, not in-place edits)

## Usage

```bash
bash tests/…/$(basename cm_anchor_block_integrity_mutation_test).sh     # or directly:
bash scripts/gates/cm_anchor_block_integrity_mutation_test.sh
```

Exit `0` iff every mutation is caught and every restore passes.

## What is asserted

- **golden-good**: an unmutated, correct input PASSES the gate.
- **mutations**: each targeted condition change makes the gate FAIL, for the
  reason the case names (not merely a non-zero exit).
- **golden-FALSE / negative controls** where present: inputs that are correct
  but look suspicious MUST NOT trip the gate (§11.4.201(1) — a guard firing on
  correct code is itself the defect).

## Edge cases

- A mutation that produces no FAIL is the failure mode this file exists to
  catch: it means the gate's assertion is not load-bearing.
- Cases that mutate an ARTEFACT the gate reads rather than the CONDITION it
  asserts are classified `artefact` by
  `scripts/gates/cm_gate_mutation_class.sh` and are counted as debt — they
  look rigorous while proving nothing.

## Internal behaviour

Fixtures are built under `mktemp -d`; no case edits the live tree. The summary
line reports pass/fail counts.

## Related scripts

- `scripts/gates/cm_anchor_block_integrity.sh` — the gate under test
- `scripts/gates/cm_gate_mutation_class.sh` — classifies the mutation as
  `condition` / `artefact` / `none` / `unknown`
- `docs/scripts/cm_anchor_block_integrity.md` — the gate's own guide

## Cross-references

§1.1 (mutation-paired gates), §11.4.201 (a guard must assert the real
condition), §11.4.227.

## Last verified

2026-12-06 — added in the §11.4.18 documentation-debt remediation; the test
itself was executed and reported green by the agent that authored the gate.

## Revision note (2026-12-23)

Mutants now run from a scratch layout (`gates/` plus `lib/`) holding byte-identical copies of the guard library and the extractor, so the gate's self-relative lookups resolve; before, the identity control exited 2 with `guard lib missing: fail closed`.
