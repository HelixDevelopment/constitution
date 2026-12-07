# `test_regeneration_matches_committed.py` — committed outputs vs a fresh regeneration

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Caller contract](#caller-contract)
- [What it pins](#what-it-pins)
- [Inputs](#inputs)
- [Side-effects](#side-effects)
- [Exit codes](#exit-codes)
- [Why this one is load-bearing](#why-this-one-is-load-bearing)
- [BLIND vs PASS](#blind-vs-pass)
- [Related documents](#related-documents)

## Overview

`scripts/anchors/tests/test_regeneration_matches_committed.py` closes a review finding (R3-08, 2026-10-08): no
test compared the generator's output with the COMMITTED `constitution_index.yaml` and `groups/*.md`, so a
generator change that moved an anchor to a different group still passed the whole suite. It runs the real
generator and compares its output with what is committed.

## Caller contract

```
python3 scripts/anchors/tests/test_regeneration_matches_committed.py      # no arguments, no options
```

## What it pins

- A fresh regeneration is byte-identical to the committed index and group files.
- An anchor-body boundary case is recorded as a KNOWN LIMITATION rather than silently ignored — the limit is
  written down where the next reader will find it, instead of being discovered as a mystery diff.

## Inputs

The canonical `Constitution.md`, the real generator, and the committed artefacts.

## Side-effects

Regenerates into a temporary directory; never writes the committed paths.

## Exit codes

`0` the committed artefacts match a fresh run; `1` they do not, and the differing field or file is named.

## Why this one is load-bearing

It is the check that a reviewer's group-assignment mutation has to survive. Without it, "the index is
current" is an assumption; with it, staleness is a failing test.

## BLIND vs PASS

A missing committed artefact fails rather than being treated as "nothing to compare".

## Related documents

`docs/scripts/constitution_generate.md`, `docs/scripts/test_generate_us3.md`,
`docs/scripts/test_generate_us1_full.md`.
