# cm_closure_vocab_type_aware.sh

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
The `CM-CLOSURE-VOCAB-TYPE-AWARE` gate for **§11.4.33**, which binds the §11.4.15 lifecycle Status to the
§11.4.16 Type: a closed item's terminal word MUST agree with its Type, from a closed three-row map —
`Bug → Fixed (→ Fixed.md)`, `Feature → Implemented (→ Fixed.md)`, `Task → Completed (→ Fixed.md)`. The
anchor states the gate and its mutation verbatim, and names both trackers: *"walks every Fixed.md heading
+ every Issues.md heading whose `**Status:**` is one of the three terminal values"*.

| Id | Class | Asserts |
| --- | --- | --- |
| `C0` | instrument | control needle: a synthetic two-item tracker (Bug→Fixed correct, Bug→Implemented wrong) must yield exactly the wrong one as a VIOLATION |
| `C1` | structural | at least one tracker exists (neither ⇒ SKIP, exit 3) |
| `C2` | structural | the extractor sees items; a tracker that yields none is BLIND (the extractor's own exit code is the guard) |
| `C3` | semantic | every type-bound terminal Status agrees with its Type |
| `C4` | semantic | a type-bound terminal Status carries the `**Type:**` the map needs |

`Obsolete (→ Fixed.md)` is deliberately out of scope: §11.4.33's map has three rows only, so Obsolete is
Type-agnostic and is counted (never judged). The gate reports how many Obsolete items it exempted, so the
exemption is visible rather than silent.

## Prerequisites
- `bash`, `python3` (3.8+), `mktemp`.
- `scripts/gates/lib/issues_item_blocks.py` — the shared tracker item-block extractor.

## Usage examples
```bash
# the pre-build check
bash scripts/gates/cm_closure_vocab_type_aware.sh

# another project root / different tracker names
bash scripts/gates/cm_closure_vocab_type_aware.sh --root /path/to/project \
    --fixed docs/Fixed.md --issues docs/Issues.md

# quiet
bash scripts/gates/cm_closure_vocab_type_aware.sh --quiet
```

## Edge cases
- **§11.4.33's own mutation — a Bug closed as `Implemented (→ Fixed.md)`** → `C3` FAILs and names the item,
  its Type, its Status and the expected word.
- **A Task closed as `Fixed`** → `C3` FAILs. The three words are not interchangeable even though the
  generators treat them as semantically equivalent (§11.4.33 keeps the literal).
- **A terminal Status with no `**Type:**`** → `C4` FAILs: the map cannot be evaluated, and §11.4.16
  requires a Type on every item. Reporting PASS here would be a §11.4.201(6) false null.
- **A Type outside the closed set on a closed item** → reported as a VIOLATION naming the closed set;
  `CM-ITEM-TYPE-TRACKING` names the same defect from the other direction.
- **`Obsolete (→ Fixed.md)`** → counted and exempt (the map has no Obsolete row). A project that wants
  Obsolete constrained needs an anchor change, not a gate-level tolerance.
- **Only one tracker present** → the gate still judges what exists; only the absence of BOTH is a SKIP.
- **A mismatch planted in Issues.md rather than Fixed.md** → caught: both trackers are walked, because a
  terminal status can briefly appear in the open tracker during a migration.

## Internal behaviour
1. Certifies the checker on the needle tracker (one compliant row, one mismatched row).
2. Extracts each existing tracker to its own JSON file; a non-zero extractor exit is BLIND.
3. The Python checker emits one verdict per terminal-status item (`OK`, `VIOLATION`, `NO-TYPE`) and one
   `OBSOLETE` line per Obsolete item; the shell folds them into `C3`/`C4`, naming file and item.
4. An unparseable verdict makes the gate BLIND — the instrument, not the tracker, is at fault.

## Related scripts
- `scripts/gates/cm_closure_vocab_type_aware_mutation_test.sh` — the paired §1.1 meta-test (8 golden
  cases, 7 mutants, all caught; `SUMMARY pass=15 fail=0`).
- `scripts/gates/lib/issues_item_blocks.py` — the shared item-block extractor.
- `scripts/gates/cm_item_type_tracking.sh` — §11.4.16, the gate that guarantees the Type this map needs.
- `scripts/testing/generate_fixed_summary.sh` / `scripts/testing/sync_issues_docs.sh` — the generators that
  must preserve the literal while treating the three words as equivalent.
- `scripts/verify-all-constitution-rules.sh` + `config/constitution_rules_sweep.tsv` — the §11.4.32 sweep
  that runs this gate after every constitution pull.

**Last verified:** 2026-12-06 — gate exit 0 on this repository (620 items across both trackers; 68
terminal-status items compliant; 3 Obsolete exempt); mutation test `SUMMARY pass=15 fail=0`,
`MUTATION PAIR VALID`.
