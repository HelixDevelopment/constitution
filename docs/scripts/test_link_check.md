# `test_link_check.py` — the citation-resolution tests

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
- [BLIND vs PASS](#blind-vs-pass)
- [Related documents](#related-documents)

## Overview

`scripts/anchors/tests/test_link_check.py` pins the answers of `constitution_link_check.py`, including the two
ways its own history got them wrong.

## Caller contract

```
python3 scripts/anchors/tests/test_link_check.py      # no arguments, no options
```

## What it pins

- A resolvable citation produces exit 0 and `all citations resolved`.
- An unresolved citation fails with `file:line`, not merely with a file name.
- A parenthesised sub-anchor citation (`§11.4.184(I)`) resolves to the FULL id instead of being truncated to
  `§11.4.184` — two genuinely different anchors here, so the truncation silently resolved the wrong one.
- A citation to another numbering family (§1.1, §2.1, §9.2) is NOT flagged, because the tool's scope is the
  §11.4.M family.

## Inputs

The real generator (used to build a throwaway index) and small temporary corpora.

## Side-effects

Temporary directories only.

## Exit codes

`0` all cases passed, `1` one failed.

## BLIND vs PASS

The scope case is a control: without it, an over-broad regex would fail the suite, and an over-narrow one
would pass while resolving nothing. The pair is what pins the boundary.

## Related documents

`docs/scripts/constitution_link_check.md`, `docs/scripts/anchor_lib.md`,
`docs/scripts/test_translation_anchor_citations.md`.
