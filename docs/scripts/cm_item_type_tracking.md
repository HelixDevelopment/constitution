# cm_item_type_tracking.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T19:23:12Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)

## Overview
The `CM-ITEM-TYPE-TRACKING` gate for **§11.4.16**, which requires that every active item in a project's
Issues file carries a `**Type:**` line within eight non-blank lines of its heading, drawn from the CLOSED
set `{Bug, Feature, Task}`, and that the Issues_Summary carries the Type column. The anchor states the
gate as *"scans Issues file for `**Type:**` presence within the audit window"* — a phrasing that hides its
real trap: the window is counted in NON-BLANK lines, and a byte-grep for `Type` satisfies neither the
window nor the closed set.

| Id | Class | Asserts |
| --- | --- | --- |
| `C0` | instrument | control needle: a synthetic two-item tracker (one typed, one not) is run through the same extractor first; the extractor must report exactly the untyped item |
| `C1` | structural | the Issues file exists (absent ⇒ SKIP, exit 3 — never PASS) |
| `C2` | structural | the extractor sees at least one item; zero items is BLIND (§11.4.201(6)) |
| `C3` | semantic | every item carries `**Type:**` inside the audit window |
| `C4` | semantic | every Type value is in `{Bug, Feature, Task}`; `INFORMATIONAL` is counted and excluded from the active set (the anchor's own escape) |
| `C5` | structural | the Issues_Summary table's HEADER row carries a `Type` column |

## Prerequisites
- `bash`, `python3` (3.8+), `mktemp`.
- `scripts/gates/lib/issues_item_blocks.py` — the one tracker item-block extractor shared by this gate,
  `CM-CLOSURE-VOCAB-TYPE-AWARE` and `CM-ITEM-REOPENED-DETAILS`.

## Usage examples
```bash
# the pre-build check
bash scripts/gates/cm_item_type_tracking.sh

# another project root, a different tracker layout
bash scripts/gates/cm_item_type_tracking.sh --root /path/to/project \
    --issues docs/Issues.md --summary docs/Issues_Summary.md

# a project whose governance uses a wider audit window
bash scripts/gates/cm_item_type_tracking.sh --window 12

# quiet (FAIL / BLIND / SKIP still print)
bash scripts/gates/cm_item_type_tracking.sh --quiet
```

## Edge cases
- **An item whose Type line sits below the window** → `C3` FAILs. The window is non-blank-lines, so padding
  with blank lines does not extend it; measured 2026-12-06, the mutation test's `GG8` fixture puts the Type
  line nine non-blank lines down and must FAIL.
- **`**Type:** INFORMATIONAL`** → excluded from the active set and counted, not failed: §11.4.16 says an
  item that genuinely does not fit "MUST be re-classified as `INFORMATIONAL` and excluded from the active
  item set rather than carry a fabricated Type". A fourth real type (`Improvement`, `Chore`) FAILs.
- **A data cell whose value is literally `Type`** → `C5` still FAILs when no header row carries the column:
  the header check reads the row immediately above the `|---|` delimiter, never the whole file.
- **No Issues file** → SKIP (exit 3). A project that tracks work elsewhere is not silently green; it is
  visibly out of scope.
- **A tracker with no items at all** → BLIND (exit 2). An instrument that sees nothing and a clean tracker
  are indistinguishable, so the gate refuses both.
- **A 500-item tracker** → fine; measured 2026-12-06 the corpus carries 549 items. The extracted JSON is
  passed to the helper scripts through a FILE, never argv: an earlier revision passed it as an argument
  and `ARG_MAX` killed the helper, whose empty output read as "no violations" — a §11.4.201(1) false pass
  that the corpus-sized tracker exposed during construction.

## Internal behaviour
1. Certifies the extractor on the needle tracker and refuses to continue unless it flags exactly `NEED-002`.
2. Extracts the real tracker into `<tmp>/items.json` (a file, never argv).
3. `C2` counts the items; `C3` lists items whose `fields` lack `Type`; `C4` folds the values against the
   closed set; `C5` scans for a table header row containing a cell exactly equal to `Type`.
4. Any helper that exits non-zero makes the gate BLIND — a dead instrument never reports compliance.

## Related scripts
- `scripts/gates/cm_item_type_tracking_mutation_test.sh` — the paired §1.1 meta-test (8 golden cases,
  6 mutants, all caught; `SUMMARY pass=14 fail=0`).
- `scripts/gates/lib/issues_item_blocks.py` — the shared item-block extractor.
- `scripts/gates/cm_closure_vocab_type_aware.sh` — the §11.4.33 gate that consumes the same Type.
- `scripts/gates/cm_item_reopened_details.sh` — the §11.4.34 sibling audit-line gate.
- `scripts/verify-all-constitution-rules.sh` + `config/constitution_rules_sweep.tsv` — the §11.4.32 sweep
  that runs this gate after every constitution pull.

**Last verified:** 2026-12-06 — gate exit 0 on this repository (549 items, 0 untyped);
mutation test `SUMMARY pass=14 fail=0`, `MUTATION PAIR VALID`.
