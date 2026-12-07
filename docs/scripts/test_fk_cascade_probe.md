# test_fk_cascade_probe — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T11:40:00Z |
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

Source: `constitution/scripts/codegraph/tests/test_fk_cascade_probe.py` (669 lines).
Tests under test: [`fk_cascade_probe`](../fk_cascade_probe.md).

## Overview

Executing tests for the CodeGraph bulk-window FK-cascade hazard probe (§11.4.224 test-first;
§11.4.115 RED-capable), on **observable behaviour only**: exit code, the JSON document on stdout, the
`--json-out` file, and scratch files/dirs — against **synthetic "dist" trees** built in a temp dir.

The probe decides, for one installed CodeGraph build, whether a bulk-index window can drop the only
index the resolver depends on.

## Prerequisites

- `python3`, plus `sqlite3` for the synthetic dists.

## Usage

```sh
python3 test_fk_cascade_probe.py
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every case matched |
| non-zero | at least one disagreed |

The probe's own contract has three verdicts — `SAFE`, `HAZARD`, `CANNOT_EVALUATE` — and the suite pins
all three. A two-valued suite would let `CANNOT_EVALUATE` be silently treated as `SAFE` by the caller,
which is the exact failure the probe exists to prevent.

## Edge cases

- **Synthetic dists, not a real installation.** A case must be able to construct the hazard and the
  safe shape deterministically; a real install gives one shape per host and cannot be mutated.
- `CANNOT_EVALUATE` is a **pass for the probe and a block for the caller**: the suite asserts the
  verdict is reported, and the launcher's handling of it lives in
  [`test_unit_safe`](test_unit_safe.md).
- The `--json-out` file must match the stdout document byte-for-byte where both are produced; two
  renderings that can disagree is how a stored verdict and a printed verdict diverge.
- Scratch trees live under `$TMPDIR`; the probe must not touch a real `.codegraph`.

## Internal behaviour

Build a synthetic dist per case → run the probe with the documented flags → capture exit code, stdout
JSON and the `--json-out` file → compare against the expected verdict and shape → report.

## Related scripts

- [`test_fk_cascade_probe_mutations`](test_fk_cascade_probe_mutations.md) — the paired mutation
  harness proving this suite is load-bearing.
- [`test_unit_safe`](test_unit_safe.md) — the launcher branch that consumes the verdict.
- [`stub_probe_tool`](stub_probe_tool.md) — the unit-level stub for those branches.

## Last verified date

2026-12-05 — the whole file's docstring purpose and the three-verdict contract read at this revision.
Not executed.
