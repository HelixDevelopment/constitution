# `test_generate_us1_full.py` — the same round-trip, over ALL anchors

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
- [When to run it](#when-to-run-it)
- [Side-effects](#side-effects)
- [Exit codes](#exit-codes)
- [BLIND vs PASS](#blind-vs-pass)
- [Related documents](#related-documents)

## Overview

`scripts/anchors/tests/test_generate_us1_full.py` is US1's own Independent Test **at full scale**: the same
byte-identical round-trip as `test_generate_us1.py`, but over every live anchor instead of the first ten. It
is the story's closing acceptance run.

## Caller contract

```
python3 scripts/anchors/tests/test_generate_us1_full.py      # no arguments, no options
```

## Inputs

The canonical `Constitution.md`, the real generator, `anchor_lib`.

## Outputs

A PASS/FAIL result for the whole set rather than per sampled id.

## When to run it

It is slower than the sample, so it is the pre-release / pre-landing run rather than the inner-loop one. It
is part of `run_all.sh`, so a full suite run includes it.

## Side-effects

Temporary directories only.

## Exit codes

`0` every anchor round-tripped, `1` at least one did not (the offending id is named).

## BLIND vs PASS

Because it compares against the SOURCE anchor set — not against a stored snapshot — it cannot drift into
agreeing with the generator's own output.

## Related documents

`docs/scripts/test_generate_us1.md`, `docs/scripts/constitution_generate.md`,
`docs/scripts/test_regeneration_matches_committed.md`.
