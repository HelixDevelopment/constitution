# cm_status_summary_two_audience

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

**Script:** `scripts/gates/cm_status_summary_two_audience.sh`  
**Gate:** `CM-STATUS-SUMMARY-TWO-AUDIENCE`  

## Overview
Every `docs/**/Status_Summary.md` must contain BOTH audience headings — `Page 1 …
for the <team>` and `Page 2 … for software engineers` — with Page 1 first.

## Why
§11.4.56's two-page contract serves two readers: the plain-language page for the
domain team, the engineering page for software engineers. A document with only one of
the two silently misleads the other audience, so missing EITHER heading FAILs.

## Prerequisites
`python3`; a `docs/` directory.

## Usage
```bash
bash scripts/gates/cm_status_summary_two_audience.sh     # PASS on this tree
```

## Edge cases
- Case-insensitive: the reference document says "for the CodeGraph team" while the
  anchor writes "For the <team>"; demanding the anchor's capitalisation would refuse a
  compliant document (§11.4.201(1)).
- Page 2 above Page 1 FAILs — order is part of the contract (the plain page leads).
- No `Status_Summary.md` → `no subject`, exit 0, never a claimed PASS.

## Internal behaviour
Walks `docs/`, matches the two heading patterns (`#{1,6} page 1 … for`, `#{1,6} page 2
… for software engineers`), records both line numbers, requires i1 < i2. Exit 0/1/2
(PASS / FAIL / BLIND).

## Related
`cm_status_summary_revision_header.sh`; `generate_status_summary.sh`;
`cm_status_summary_two_audience_mutation_test.sh`.

## Last verified
2026-12-06 — PASS on this tree, mutation test 5/5.
