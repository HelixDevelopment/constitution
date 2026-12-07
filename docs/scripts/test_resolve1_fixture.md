# test_resolve1_fixture — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T12:04:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Why the filler must be inert](#why-the-filler-must-be-inert)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/test_resolve1_fixture.py` (83 lines).
Used by: [`test_resolve1`](test_resolve1.md).

## Overview

"Deterministic fixture generator for the resolve1 study. `usage: gen_fixture.py <outdir> <n_filler>
<n_probe> [--mixed]`".

Two populations with deliberately different properties:

| Population | Property |
| --- | --- |
| **filler** | `n_filler` tiny C files with **lowercase calls only**, which never reach the resolver path under study |
| **probe** | `n_probe` files whose references do reach it |

The header's comment on the filler is the design: "lowercase calls only -> never reach vue's [resolver]".

## Prerequisites

- `python3`.

## Usage

```sh
python3 test_resolve1_fixture.py <outdir> <n_filler> <n_probe> [--mixed]
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | fixture generated |
| non-zero | could not write — the dependent suite must fail, not skip |

## Why the filler must be inert

The patch's claim is about a **per-reference** `O(#files)` query. To make that visible, the fixture needs
many files that cost the resolver nothing, plus a few references that each pay the full scan. If filler
files also reached the resolver path, the measurement would conflate "many references" with "many
files", and both the before and after numbers would be uninterpretable.

## Edge cases

- **Determinism**: the same `<n_filler> <n_probe>` must produce byte-identical content, or two runs
  disagree for reasons unrelated to the patch (§11.4.50).
- Character names must be generated, not random: a randomised name set makes a dump comparison
  meaningless between runs.
- `--mixed` exists to build a fixture where the two populations interleave; a mixed fixture is what
  catches a patch that special-cases ordering rather than removing the scan.
- Small counts prove nothing: the scan only dominates when `n_filler` is large enough to make
  `O(#files)` visible.

## Related scripts

- [`test_resolve1`](test_resolve1.md) — the oracle.
- [`test_resolve1_dump`](test_resolve1_dump.md) — the canonical comparison.
- [`test_resolve2_fixture`](test_resolve2_fixture.md) — the sibling fixture for the Swift→ObjC case.

## Last verified date

2026-12-05 — the whole file (83 lines) docstring and the filler property read at this revision. Not
executed.
