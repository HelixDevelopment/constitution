# `test_query_us2.py` — the queryable-metadata tests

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
- [Honest limit](#honest-limit)
- [Related documents](#related-documents)

## Overview

`scripts/anchors/tests/test_query_us2.py` asserts that the generated index is genuinely QUERYABLE: an agent
or a gate can ask an anchor for its classification, its propagation gate and its cross-references and get a
usable answer.

## Caller contract

```
python3 scripts/anchors/tests/test_query_us2.py      # no arguments, no options
```

## What it pins

- Every anchor record carries its classification, its propagation gate and its cross-references.
- The classification value comes from the closed set `universal` / `project-specific` / `mixed`.
- A bold-markdown `**Classification:**` line whose enum value does not follow the label immediately — the real
  `mixed` anchors read exactly that way — still resolves to `mixed`.
- A gate token is captured only in its documented `propagation gate \`CM-...\`` shape.

## Inputs

The canonical `Constitution.md`, the real generator, PyYAML.

## Side-effects

Temporary directories only.

## Exit codes

`0` all assertions held, `1` one failed.

## Honest limit

It pins the shape of the metadata, not its editorial correctness: whether an anchor's declared classification
is the RIGHT one is a review question, not something this test can settle.

## Related documents

`docs/scripts/constitution_generate.md`, `docs/scripts/anchor_lib.md`,
`Constitution.md` §11.4.17.
