# `test_generate_us1.py` — the sample-anchor round-trip

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Caller contract](#caller-contract)
- [Inputs](#inputs)
- [Outputs](#outputs)
- [Why a sample, and what that costs](#why-a-sample-and-what-that-costs)
- [Side-effects](#side-effects)
- [Exit codes](#exit-codes)
- [BLIND vs PASS](#blind-vs-pass)
- [Related documents](#related-documents)

## Overview

`scripts/anchors/tests/test_generate_us1.py` is the story-level acceptance check for "the generator does not
corrupt the text it moves". It generates the index into a temporary directory and asserts that a SAMPLE of
anchors — the first ten — round-trips byte-identically: same id, same group, same body.

## Caller contract

```
python3 scripts/anchors/tests/test_generate_us1.py      # no arguments, no options
```

## Inputs

The canonical `Constitution.md` (via `_paths.SRC`), the real generator, and `anchor_lib` to read the source
anchor set.

## Outputs

PASS/FAIL lines naming the anchor ids that were compared.

## Why a sample, and what that costs

Ten anchors keep the check fast enough to run on every change. The cost is stated plainly: a defect that
affects only anchors outside the sample is not caught here — that is what
`test_generate_us1_full.py` exists for, and it is the one to run before a release.

## Side-effects

Temporary directories only.

## Exit codes

`0` passed, `1` failed.

## BLIND vs PASS

A byte-identical comparison is a real oracle (INVARIANT), not a self-agreement: the expectation comes from
the source text, not from a previous run of the generator.

## Related documents

`docs/scripts/test_generate_us1_full.md`, `docs/scripts/constitution_generate.md`,
`docs/scripts/anchor_lib.md`.
