# `test_bare_numbered_heading_form.py` — the `### N.M` anchor form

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

Real-corpus defect this file guards (2026-10-08): `constitution/Constitution.md` defines two genuine anchors
with a bare numbered `###` heading and **no** `§` sign — `### 1.1 False-positive immunity is an invariant`
and `### 2.1 Multi-upstream push is the norm` — and both are cited throughout the corpus. A parser that only
knew the `§` forms ignored them entirely, so citations to them resolved against nothing.

## Caller contract

```
python3 scripts/anchors/tests/test_bare_numbered_heading_form.py      # no arguments, no options
```

## What it pins

- That both bare numbered headings are extracted as real anchors with their own ids.
- That a bare numbered heading is not confused with an ordinary Markdown heading that happens to start with
  a number.
- That citations to those ids resolve, including through the link checker.

## Inputs

The real canon file (via `_paths.SRC`) plus inline fixtures for the near-miss shapes.

## Side-effects

Temporary directories only.

## Exit codes

`0` all checks passed, `1` at least one failed.

## BLIND vs PASS

The near-miss fixtures are the control: without them, "the two anchors are found" would not show that the
matcher is discriminating rather than accepting every numbered heading.

## Related documents

`docs/scripts/anchor_lib.md`, `docs/scripts/test_anchor_lib.md`,
`docs/scripts/constitution_link_check.md`.
