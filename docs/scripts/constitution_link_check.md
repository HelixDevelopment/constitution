# `constitution_link_check.py` — verify every §-citation resolves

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
- [Exit codes](#exit-codes)
- [Scope, stated because it is load-bearing](#scope-stated-because-it-is-load-bearing)
- [Edge cases](#edge-cases)
- [BLIND vs PASS](#blind-vs-pass)
- [Related documents](#related-documents)

## Overview

`scripts/anchors/constitution_link_check.py` scans a corpus of Markdown files and asserts that every
`§`-citation in it names an anchor that actually exists in `constitution_index.yaml`. A cross-reference that
points at nothing is worse than no reference: it reads authoritative and is unverifiable.

## Caller contract

```
python3 scripts/anchors/constitution_link_check.py --index PATH --corpus PATH [PATH ...] [--selftest]
```

`--index` and `--corpus` are required. A `--corpus` entry that is a directory is walked recursively for
`*.md`; a file is read directly. `--selftest` runs the instrument's own golden fixtures first.

## Inputs

The generated index (for the set of known ids) and the files to scan.

## Outputs

One line per unresolved citation — `UNRESOLVED: §<id> in <path>:<line>` — then
`<n> unresolved citation(s)`, or `all citations resolved`.

## Exit codes

- `0` — every citation resolved.
- `1` — unresolved citations were found (all of them are printed; the list is not truncated).
- `2` — the `--selftest` fixtures did not hold. The instrument is blind, so its silence would mean nothing;
  this exit exists so a broken checker cannot report a clean corpus.

## Scope, stated because it is load-bearing

The citation regex covers only the **§11.4.M family**, per the checker's own contract. The plan's broader
literal pattern would have flagged 3057 citations to other numbering families (§1.1, §2.1, §9.2, §12.6,
§7.1) as unresolved — none of which this tool was ever asked to verify. An optional trailing dotted-letter
suffix and an optional parenthesised suffix are captured, so `§11.4.10.A` and `§11.4.184(I)` resolve to the
FULL id first and only fall back to the parent, because both are real, distinct anchors here.

## Edge cases

- A citation captured with a parenthesised suffix that is NOT a distinct anchor still resolves, through the
  documented parent-stripping fallback.
- The line number is computed from the match offset, so a finding points at the real line rather than the
  file.

## BLIND vs PASS

The self-test flag is the control needle: without it, "all citations resolved" is only as trustworthy as the
regex. With it, a broken instrument exits 2 instead of printing a clean result.

## Related documents

`docs/scripts/anchor_lib.md`, `docs/scripts/constitution_generate.md`, `docs/scripts/test_link_check.md`,
`specs/003-reorganize-constitution-yaml/contracts/link-checker-cli.md` (L-001, L-004, L-005, L-006).
