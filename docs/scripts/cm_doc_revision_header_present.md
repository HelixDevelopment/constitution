# cm_doc_revision_header_present.sh — user guide (§11.4.18)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T17:04:14Z |
| Status | active |
| Status summary | The §11.4.44 header gate that had no implementation until now |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related documents and scripts](#related-documents-and-scripts)
- [Last verified date](#last-verified-date)


## Overview

Enforces §11.4.44: every IN-scope tracked Markdown document carries a canonical
`**Revision:** N` + `**Last modified:** <ISO-8601 Z>` header directly below its H1.
Its absence is why the tree accumulated documents whose `Last modified` predates the
commit that last changed them, and one file with two contradictory revision blocks.

The gate **delegates** to `scripts/testing/doc_header_scaffold.py --check` rather
than re-implementing header parsing — one source of truth, no second regex to drift.

## Prerequisites

- `python3`
- `scripts/testing/doc_header_scaffold.py` (the engine; a missing or unreadable
  engine is BLIND, never PASS)

## Usage examples

```bash
# Assert the current tree (exit 0 PASS / 1 FAIL / 2 BLIND)
bash scripts/gates/cm_doc_revision_header_present.sh

# An out-of-tree copy
bash scripts/gates/cm_doc_revision_header_present.sh --root /path/to/tree

# A different exemption list
bash scripts/gates/cm_doc_revision_header_present.sh --exemptions <file>
```

## Edge cases

| Situation | Behaviour | Exit |
| --- | --- | --- |
| Every in-scope document is compliant | `PASS` | 0 |
| Any document is missing/misplaced its header | `FAIL`, naming the debt count | 1 |
| `--root` does not exist | `BLIND` | 2 |
| Bogus argument | usage on stderr | 2 |
| Exemption list absent/unreadable | `BLIND` — an unreadable exemption list cannot be read as "nothing exempt" | 2 |
| Zero documents discovered | `BLIND` — an empty scan proves nothing (§11.4.201(6)) | 2 |

Exit codes are measured directly, never through a pipeline (§11.4.273(g)).

## Internal behaviour

Delegates discovery, exempt-list handling, and header validation to
`doc_header_scaffold.py --check`, then maps its verdict onto this gate's exit
contract. `EXEMPT-noh1` documents (a machine-consumed prompt template, a generated
fragment) are a legitimate exemption and are listed with their reason; a **stale**
exemption whose document is absent or already compliant is itself a failure, because
an exemption that covers nothing is how the exempt list silently rots.

## Related documents and scripts

- `docs/testing/doc_header_scaffold.md` — the engine's own guide
- `scripts/testing/doc_header_scaffold.py`
- `scripts/doc_revision_bump.sh` — bumps an EXISTING header; it deliberately never
  creates one (authoring a header is a separate, deliberate act)
- `docs/research/lens_known_false_positives.md` — instrument false positives

## Last verified date

2026-12-06 — gate PASS on the real tree (1894 docs, 1862 compliant, 32 exempt-noh1,
0.50 s); paired mutation suite 18/18; PASS inside the full 10-check §11.4.32 sweep.
