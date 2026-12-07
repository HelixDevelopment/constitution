# lib_doc_manifest.sh — the one manifest parser behind the three §11.4.257 documentation gates

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T01:18:43Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a classification means, and the top three causes](#what-a-classification-means-and-the-top-three-causes)
- [How §1.1 proves it is not decoration](#how-11-proves-it-is-not-decoration)
- [Control-needle aspect (§11.4.201(7)(b))](#control-needle-aspect-1142017b)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

A library, not a gate. It gives the three §11.4.257 documentation gates
(`cm_user_manual_per_component.sh`, `cm_guide_per_user_workflow.sh`,
`cm_faq_from_real_questions.sh`) one shared TSV-manifest parser so their
structural contract is defined once and cannot drift apart.

It ASSERTS nothing on its own. It answers one question per manifest row: **does
the declared documentation target exist, and is it non-trivial and not explicitly
marked incomplete?** returning one of `OK` / `MISSING` / `EMPTY` / `INCOMPLETE`.

Honest boundary, stated by the anchor itself: it does **not** judge doc
semantic-correctness (§11.4.257 — "mandates existence + sync + reachability, not
doc semantic-correctness"). A manual full of wrong statements returns `OK`.

## Prerequisites

- A consumer-owned manifest TSV (project-specific DATA per §11.4.28/§11.4.35 —
  this project-agnostic submodule carries zero project literals).
- `bash`; no third-party parser.

## Usage examples

```bash
# as a library: source it, then classify each row
. scripts/gates/lib_doc_manifest.sh
classify_row "$row_path"    # -> OK | MISSING | EMPTY | INCOMPLETE
```

The gates call it; you normally do not run it directly. There is no CLI.

## Exit-code contract

None — it is sourced. Functions communicate via stdout and their return value:

| Return | Meaning |
| --- | --- |
| `0` | the classification was produced (whatever it is) |
| non-zero | the manifest row or file could not be read |

A caller must therefore check the **stdout token**, not just `$?`: `0` does not
mean the doc is fine, it means the question was answered. This is the single most
important thing to know about this library — reading its `0` as "documented" is
precisely the metadata-only PASS §11.4 forbids.

## What a classification means, and the top three causes

1. **`MISSING`** — the manifest names a file that is not there. Fix: write the doc,
   or drop the component from both the manifest and what the project advertises.
2. **`EMPTY`** — the file exists but is trivially short. A stub does not satisfy
   the floor; the length rule is what stops 1283 empty files from "paying" a debt.
3. **`INCOMPLETE`** — the file carries an explicit incomplete marker. Honest and
   still a FAIL for the gate (the marker mirrors §11.4.223: a tracked gap, not a
   silent lie). Fix: finish the doc and retire the marker.

## How §1.1 proves it is not decoration

Each consuming gate ships a paired mutation test that deletes/empties/marks a
declared file and requires a FAIL. Because the parser is shared, one regression
here breaks three gates at once — which is the argument for the library and also
the reason any change to it must re-run all three pairs.

## Control-needle aspect (§11.4.201(7)(b))

The dangerous zero for this library is a manifest that parses to **zero rows**:
every consumer then exits 0. Consumers print per-row lines for that reason. When
you add a fourth consumer, keep that property — an empty manifest must be visible
as "0 rows", never silently equivalent to "all documented".

## Internal behaviour

Reads the TSV (`#`-comment and blank lines inert), resolves each row's target
relative to the project root, and classifies by existence, then a non-trivial
content floor, then an incomplete-marker scan.

## Related scripts

- `cm_user_manual_per_component.sh`, `cm_guide_per_user_workflow.sh`,
  `cm_faq_from_real_questions.sh` — the three consumers.
- `lib_badge_row.sh`, `lib_claim_ledger.sh` — the same reuse pattern for other families.

## Last verified date

2026-12-04 (read against `scripts/gates/lib_doc_manifest.sh`, 94 lines).
