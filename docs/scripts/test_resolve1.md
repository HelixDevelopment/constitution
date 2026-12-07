# test_resolve1 — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T12:00:00Z |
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

Source: `constitution/scripts/codegraph/tests/test_resolve1.sh` (164 lines).
Tests under test: runner patch `resolve1` (`runner_patches/resolve1.py`).

## Overview

The **RED/GREEN oracle** for runner patch `resolve1`. Its purpose, from the header: prove that the
resolver's per-reference `O(#files)` file-list query no longer [dominates the resolve step].

The measured defect behind it: one **uncached full-table file-list query** accounted for 93.4 % of
resolve time. The patch removes that per-reference scan, and this suite is the oracle that fails
before the patch and passes after it.

## Prerequisites

- `bash`, `python3`, `sqlite3`, `node`; a patched runner built by `fk_index_patch.py --patches
  resolve1`; the deterministic fixture from [`test_resolve1_fixture`](test_resolve1_fixture.md).

## Usage

```sh
bash scripts/codegraph/tests/test_resolve1.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | the patched runner resolves correctly **and** the query pattern is corrected |
| `1` | either the resolution results differ, or the defect is still present |

Both halves matter. A patch that removes the slow query but changes which references resolve is a
regression dressed as an optimisation; the oracle therefore compares **resolution results** as well as
the query shape.

## Edge cases

- The comparison is against a **canonical sorted dump**
  ([`test_resolve1_dump`](test_resolve1_dump.md)) so two runs are comparable by hash: ordering from a
  SQL query without `ORDER BY` is not stable, and an unsorted comparison reports phantom differences.
- The fixture is generated with a **controlled** number of filler and probe files
  ([`test_resolve1_fixture`](test_resolve1_fixture.md)); filler files use lowercase calls only, so they
  can never reach the resolver path being measured. Without that property the fixture's "probe"
  references would be indistinguishable from noise.
- `O(#files)` per reference is only visible with a non-trivial file count: a three-file fixture passes
  before and after the patch and proves nothing.
- The suite runs on fixtures only, never a real project database.

## Internal behaviour

Generate the fixture → build the patched runner → resolve every probe reference → dump results
canonically → assert results equal the expected set and that the per-reference file-list query is gone →
report.

## Related scripts

- [`test_resolve1_fixture`](test_resolve1_fixture.md) — the deterministic fixture.
- [`test_resolve1_dump`](test_resolve1_dump.md) — the canonical dump used for comparison.
- [`test_resolve1_mutations`](test_resolve1_mutations.md),
  [`test_resolve1_mutate`](test_resolve1_mutate.md) — the falsifiability proof.
- [`test_resolve2`](test_resolve2.md) — the sibling patch oracle.

## Last verified date

2026-12-05 — the whole file's header purpose and the 93.4 % measurement read at this revision. Not
executed.
