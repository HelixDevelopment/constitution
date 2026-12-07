# test_resolve1_mutate — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T12:06:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Why the table is a Python file, not shell](#why-the-table-is-a-python-file-not-shell)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/test_resolve1_mutate.py` (60 lines).
Used by: [`test_resolve1_mutations`](test_resolve1_mutations.md).

## Overview

"the single-edit mutants of `runner_patches/resolve1.py`". Its purpose is explicitly to "give
`test_resolve1_mutations.sh` a data table it can list and apply **without shell escaping**". Each mutant
edits **EXACTLY ONE** place of a **COPY** of `resolve1.py`.

## Prerequisites

- `python3`; a copy of the patch.

## Usage

```sh
python3 test_resolve1_mutate.py <id> <copy-dir>
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | mutation applied |
| `2` | unknown id, or the anchor is not exactly once |

## Why the table is a Python file, not shell

A patch file is Python source containing quotes, f-strings and indentation. Encoding a (OLD, NEW) pair
inside a shell heredoc requires a quoting layer, and the quoting layer is where mutation harnesses rot:
the mutant applied differs from the mutant intended, and the kill proves the wrong thing. Keeping the
pairs as Python strings removes that layer entirely.

## Edge cases

- Exactly-once anchors: `resolve1.py` is small but repetitive; an anchor that matches twice must be
  refused rather than applied to the first occurrence.
- A mutant that breaks Python syntax is a false kill: the suite must fail because the resolver's
  behaviour changed, not because the module cannot be imported.
- At least one mutant must restore the **per-reference file-list scan** — the defect the patch removes.
  Mutating only the surrounding code proves the patch is present, not that its absence would be caught.

## Related scripts

- [`test_resolve1_mutations`](test_resolve1_mutations.md) — the harness.
- [`test_resolve1`](test_resolve1.md) — the oracle.
- [`test_resolve2_mutate`](test_resolve2_mutate.md) — the sibling table.

## Last verified date

2026-12-05 — the whole file (60 lines) docstring read at this revision. Not executed.
