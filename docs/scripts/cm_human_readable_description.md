# cm_human_readable_description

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

**Script:** `scripts/gates/cm_human_readable_description.sh`  
**Gate:** `CM-HUMAN-READABLE-DESCRIPTION`  

## Overview
Every workable-item heading in `docs/Issues.md` / `docs/Fixed.md` must carry a
human-readable title: the identifier names the item, the title states what it is about.

## Why
§11.4.171 requires a comprehensive human-readable description per item. The heading
title is the surface every derived document copies (summary one-liner §11.4.91, README
rows §11.4.57, status digests §11.4.56), so a placeholder title propagates to every
audience surface at once.

## Prerequisites
`python3`; a `docs/` directory.

## Usage
```bash
bash scripts/gates/cm_human_readable_description.sh
# PASS on this tree (2 trackers, 620 items examined)
```

## Edge cases
- Accepts the canonical engine rendering `## CON-001 — <title>` (separator `—`, `–`,
  `-`, `:` or `|`) AND the §11.4.54 bracketed form `## §X.Y. [CON-001] <title>` — a
  gate that understood only one shape would refuse a compliant item.
- FAILs on: empty title, title equal to the identifier, placeholder (TBD/TODO/WIP/…),
  or a title under 3 words / 12 characters.
- No `Issues.md` / `Fixed.md` → `no subject`, exit 0.

## Internal behaviour
Scans headings matching `^#{2,4}\s*<KEY>-<NNN>` or the bracketed form, strips the
separator, validates the remaining title, prints `items_examined` plus one FAIL line per
bad heading. Exit 0 PASS / 1 FAIL / 2 BLIND.

## Related
§11.4.171, §11.4.148, §11.4.54; `cm_summary_clarity_descriptions.sh`;
`cm_human_readable_description_mutation_test.sh`.

## Last verified
2026-12-06 — PASS on this tree, mutation test 7/7.
