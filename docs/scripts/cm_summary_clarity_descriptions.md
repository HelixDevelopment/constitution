# cm_summary_clarity_descriptions

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T21:02:18Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Why](#why)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related](#related)
- [Last verified](#last-verified)

**Script:** `scripts/gates/cm_summary_clarity_descriptions.sh`  
**Gate:** `CM-SUMMARY-CLARITY-DESCRIPTIONS`  

## Overview
Every description cell of every item table in every `docs/**/*_Summary.md` must be a
complete, human-readable one-liner. The cell is located BY ITS TABLE HEADER
(`Description`), never by a fixed column index.

## Why
§11.4.91: the summary one-liner is the surface an operator and an agent scan to decide
what to prioritise. A cell that repeats a section marker ("Composes with"/"Fixed by"),
a bare metadata value ("Critical"), a §-letter, or that is shorter than a clause tells
the reader nothing.

## Prerequisites
`python3`; a `docs/` directory.

## Usage
```bash
bash scripts/gates/cm_summary_clarity_descriptions.sh
# PASS on this tree (5 summary files, 554 rows examined)
```

## Edge cases
- FAILs when a cell is empty/placeholder (`TBD`, `n/a`, `-`, `UNSET`), a bare metadata
  value, a section-marker echo, a §-letter alone, or shorter than BOTH 6 words and 40
  characters.
- Only ITEM tables owe a Description column: an item table is recognised by an
  identifier column (`ID` / `ATM ID` / `<KEY> ID`). A counts table
  (`Type | Status | Count`) legitimately has no description and is skipped — demanding
  one there would refuse a compliant summary.
- An item table with data rows and NO Description column FAILs (its one-liners cannot
  be checked; a silent skip would be the §11.4.201(6) false null).
- Header-keyed location means a summary that reorders its columns is still checked.

## Internal behaviour
Parses contiguous `|`-blocks, takes the first row as the header, finds the
`Description` index, checks each data row. Prints `file:line: reason: "cell"` per
failure plus `files_examined` / `rows_examined`. Exit 0 PASS / 1 FAIL / 2 BLIND.

## Related
`cm_human_readable_description.sh` (the item heading the one-liner is extracted from);
§11.4.91, §11.4.12, §11.4.53; `cm_summary_clarity_descriptions_mutation_test.sh`.

## Last verified
2026-12-06 — PASS on this tree, mutation test 7/7 (including the reordered-column case).
