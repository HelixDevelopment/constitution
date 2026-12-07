# `test_anchor_lib.py` — the anchor parser and metadata tests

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
- [Inputs and fixtures](#inputs-and-fixtures)
- [Side-effects](#side-effects)
- [Exit codes](#exit-codes)
- [BLIND vs PASS](#blind-vs-pass)
- [Related documents](#related-documents)

## Overview

`scripts/anchors/tests/test_anchor_lib.py` pins `anchor_lib` against the REAL canon file, not a toy corpus.
Twenty-one checks cover the opener forms, the id extraction, the group classification and the derived
metadata.

## Caller contract

```
python3 scripts/anchors/tests/test_anchor_lib.py      # no arguments, no options
```

## What it pins

- Every opener form recognised by `anchor_lib`, including the canonical `### §` heading, the `- §` and `**§`
  citation forms, and the bare numbered `### N.M` heading.
- That a citation appearing BEFORE its definition is still recognised as a citation and not counted as a
  second definition — the failure that once over-counted the real corpus 344 instead of 243.
- `MalformedHeadingError` on an opener that does not conform.
- The metadata fields: `Classification:` (plain and bold-markdown, with the enum value anywhere on the line)
  and the propagation-gate token, whose first regexes failed on 51% and 98.8% of real anchors respectively.

## Inputs and fixtures

The real `Constitution.md` via `_paths.SRC`, plus inline strings for the malformed cases.

## Side-effects

None beyond temporary files a fixture may need; the repository is never written.

## Exit codes

`0` all checks passed, `1` at least one failed, with a `FAIL` line naming it.

## BLIND vs PASS

Each check prints its own PASS/FAIL line, so a run that silently stopped early is visible as a missing line
rather than a clean exit. The suite is invoked by `run_all.sh`, which treats a non-zero exit as a failure.

## Related documents

`docs/scripts/anchor_lib.md`, `docs/scripts/test_bare_numbered_heading_form.md`,
`docs/scripts/run_all.md`.
