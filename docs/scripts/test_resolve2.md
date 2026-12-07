# test_resolve2 — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T12:10:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/test_resolve2.sh` (83 lines).
Tests under test: runner patch `resolve2` (`runner_patches/resolve2.py`), ATM-1030.

## Overview

The RED/GREEN oracle for runner patch `resolve2`. From the header: prove the **Swift→ObjC bridge** no
longer materializes — and pins — the [full bridge set on every resolve].

The measured defect: resolving a Swift call site that can only be satisfied through the
`swift-objc-bridge` framework resolver caused the bridge to be materialized and pinned, so a query that
should have been a lookup became a write-shaped expansion.

## Prerequisites

- `bash`, `python3`, a patched runner (`--patches resolve2`), and the fixture from
  [`test_resolve2_fixture`](test_resolve2_fixture.md).

## Usage

```sh
bash scripts/codegraph/tests/test_resolve2.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | the bridge is not materialized and resolution results are correct |
| `1` | the bridge is still materialized, or results changed |

## Edge cases

- The fixture must make bridge resolution **unavoidable**: the call sites have no Swift definitions of
  the callee, so the only path is the framework resolver. A fixture with a local definition would
  resolve without the bridge and prove nothing.
- Correctness is asserted as well: fewer bridge rows with different resolutions is a regression.
- The suite runs on fixtures; a real project index must not be touched (`$TMPDIR` only).
- Because the defect is about what the resolver *creates*, the assertion is on the resulting store, not
  only on timing — a faster wrong answer is still wrong.

## Internal behaviour

Generate the fixture → build the patched runner → resolve the bridge-only call sites → assert the
resolution results and that no bridge materialization occurred → report.

## Related scripts

- [`test_resolve2_fixture`](test_resolve2_fixture.md) — the Swift→ObjC fixture.
- [`test_resolve2_mutations`](test_resolve2_mutations.md),
  [`test_resolve2_mutate`](test_resolve2_mutate.md) — the falsifiability proof.
- [`test_resolve1`](test_resolve1.md) — the sibling patch oracle.

## Last verified date

2026-12-05 — the whole file's header purpose read at this revision. Not executed.
