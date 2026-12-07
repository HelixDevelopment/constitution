# cm_user_manual_per_component.sh — every declared component ships a non-empty manual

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
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [How §1.1 proves it is not decoration](#how-11-proves-it-is-not-decoration)
- [Control-needle aspect (§11.4.201(7)(b))](#control-needle-aspect-1142017b)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

Reads a consumer-owned manual manifest and asserts, for every declared component,
that its user-manual file genuinely exists, is non-empty, and is not explicitly
marked incomplete.

It ASSERTS §11.4.257's floor: every component/service/product ships a user
manual. Honest boundary (§11.4.6), stated by the anchor itself: this mandates
**existence, not semantic correctness** — a manual full of wrong statements
passes this gate and fails review.

The incomplete-marker escape hatch mirrors the §11.4.223 provenance discipline: a
manual honestly tracked as incomplete is a tracked gap (§11.4.197), not a silent
lie — but it still FAILs *this* gate, because the anchor's floor is that every
capability ships its trio.

## Prerequisites

- A manifest TSV naming components and their manual paths (`--manifest`, default
  `docs/manuals/MANIFEST.tsv`).
- `scripts/gates/lib_doc_manifest.sh` readable — its absence is exit 2, not a
  silent pass.

## Usage examples

```bash
bash scripts/gates/cm_user_manual_per_component.sh
bash scripts/gates/cm_user_manual_per_component.sh --root /path/to/project \
    --manifest docs/manuals/MANIFEST.tsv
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every declared component's manual is OK, **or zero components were declared** |
| `1` | at least one declared component's manual is MISSING / EMPTY / INCOMPLETE |
| `2` | environment error — root not found, or `lib_doc_manifest.sh` missing |

The `0` row includes "zero components declared". On a brand-new project that is
indistinguishable from a clean pass, so check the manifest parsed before trusting
a green: an empty manifest is a config answer, not a verdict.

## What a FAIL means, and the top three causes

1. **A declared manual is absent.** The manifest names `docs/manuals/foo.md` and
   the file does not exist. Fix: write the manual, or remove the component from
   the manifest *and* from what the project advertises (§11.4.266).
2. **A manual exists but is empty or trivially short.** A stub file does not
   satisfy the floor. Fix: write real operator-usable content.
3. **A manual is explicitly marked incomplete.** The marker is honest and is
   still a FAIL here by design. Fix: finish the manual and retire the marker,
   keeping the §11.4.197 item open until then.

## How §1.1 proves it is not decoration

The paired mutation test deletes a declared manual's file (must FAIL), truncates
one to empty (must FAIL), and adds the incomplete marker to a third (must FAIL),
with a golden-FALSE row whose manual is present and non-trivial (must PASS). The
`sibling cm_guide_per_user_workflow.sh` and `cm_faq_from_real_questions.sh` use
the same library — if you fix the parser, run all three.

## Control-needle aspect (§11.4.201(7)(b))

The library returns `OK` / `MISSING` / `EMPTY` / `INCOMPLETE` per item. A manifest
that parses to zero items yields exit 0. Confirm the row count before believing a
pass — this is the same trap as `cm_test_mock_pid_explicit_int.sh`'s empty-scan
zero, and the reason both gates print per-component lines unless quiet.

## Internal behaviour

Sources `lib_doc_manifest.sh`, parses the manifest, and for each row classifies the
target file; counts failures and prints one verdict. The library deliberately does
not judge prose quality (§11.4.257's honest boundary).

## Related scripts

- `lib_doc_manifest.sh` — shared manifest parser for the three §11.4.257 gates.
- `cm_guide_per_user_workflow.sh`, `cm_faq_from_real_questions.sh` — siblings.

## Last verified date

2026-12-04 (read against `scripts/gates/cm_user_manual_per_component.sh`, 107 lines).
