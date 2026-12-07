# cm_item_obsolete_details.sh — CM-ITEM-OBSOLETE-DETAILS gate user guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Environment variables](#environment-variables)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

§11.4.90 closes the tracker vocabulary with `Obsolete (→ Fixed.md)` and names this
gate verbatim: *"`CM-ITEM-OBsolete-DETAILS` (every `Obsolete` heading carries
`**Obsolete-Details:**` line within 8 lines)"* (the anchor spells the name
`CM-ITEM-OBSOLETE-DETAILS`).

`Obsolete` is the one terminal state that asserts the requirement itself no longer
exists, so it must carry its own evidence. Without the evidence line an `Obsolete`
item is indistinguishable from a silently dropped requirement — the §11.4.97 /
§11.4.197 loss-of-requirements failure. The §11.4.34 `Reopened-Details` pattern is
the sibling shape.

The gate works out of the box: trackers, status prefix, field literal, window and
root are all consumer DATA with defaults.

## Prerequisites

* `bash` 4.2+, `python3`, `mktemp`.
* At least one tracker (default `docs/Fixed.md` and `docs/Issues.md`).

## Usage examples

```bash
# default trackers and field
scripts/gates/cm_item_obsolete_details.sh

# a project with a different tracker pair
scripts/gates/cm_item_obsolete_details.sh --trackers "docs/Done.md docs/Open.md"

# a project that renamed the evidence field
CM_OBSOLETE_FIELD='**Retired-Because:**' scripts/gates/cm_item_obsolete_details.sh

# quiet mode for CI
scripts/gates/cm_item_obsolete_details.sh --quiet
```

Exit codes: `0` PASS · `1` FAIL · `2` BLIND · `3` SKIP · `64` usage.

## Environment variables

| Variable | Default | Meaning |
| --- | --- | --- |
| `CM_OBSOLETE_ROOT` | git top-level of `$PWD`, else the tree above the script | project root |
| `CM_OBSOLETE_TRACKERS` | `docs/Fixed.md docs/Issues.md` | space-separated trackers |
| `CM_OBSOLETE_STATUS_PREFIX` | `Obsolete` | Status prefix marking an obsolete item |
| `CM_OBSOLETE_FIELD` | `**Obsolete-Details:**` | the required evidence field literal |
| `CM_OBSOLETE_WINDOW` | `8` | non-blank lines scanned after a heading |
| `CM_OBSOLETE_REQUIRE_NONEMPTY` | `1` | `1` makes an empty field value a FAIL |
| `CM_OBSOLETE_QUIET` | `0` | `1` suppresses PASS lines |

## Edge cases

* **No tracker present** ⇒ `SKIP 3`.
* **Zero `Obsolete` items across the present trackers** ⇒ `SKIP 3`. This is the
  important one: "there are no obsolete items" must never be reported as a PASS,
  because a clean result and a subject that does not exist read identically
  (§11.4.201(6) false-null).
* **One tracker absent** ⇒ an honest `INFO` gap; the present one is still checked.
* **Control needle** — a synthetic tracker with two obsolete items (one with the
  field, one without) and one non-obsolete item is run through the SAME checker
  first. If it does not examine exactly two items and flag exactly one, the gate
  exits `BLIND 2`.
* **Empty evidence value** — a bare `**Obsolete-Details:**` with no text is a
  placeholder, not evidence: `FAIL` on C4 (disable with
  `CM_OBSOLETE_REQUIRE_NONEMPTY=0` only if the project's template legitimately
  keeps the value in a following line).
* **Field far below the heading** — beyond the window it reads as MISSING. Raise
  `CM_OBSOLETE_WINDOW` if the project's item template pushes it further down.
* **Honest boundary** — the gate proves the evidence line is PRESENT and
  non-empty. It does not prove the stated reason is true (§11.4.194 review +
  §11.4.115(F) verdicts own correctness) and does not prove the removed
  capability was genuinely unused (§11.4.124 owns investigate-before-remove).

## Internal behaviour

1. Parse arguments and environment; discover the root.
2. Build the needle tracker and run the checker (C0).
3. For each present tracker, run the checker. For each heading it reads at most
   `W` non-blank lines; when the `**Status:**` there starts with the declared
   prefix the item is IN SCOPE, and the field line is looked for in the same
   window.
4. Emit `missing-details` / `empty-details` violations; report the count of
   obsolete items examined.
5. No tracker ⇒ `SKIP 3`; zero obsolete items ⇒ `SKIP 3`; any violation ⇒ `1`;
   else `0`.

The checker is a `python3` block that walks heading indices, so it never reads
past the next heading (no cross-item bleed) and reports `ITEMS<TAB>n` so the
caller can distinguish an absent subject from a clean one.

## Related scripts

* `scripts/gates/cm_item_obsolete_details_mutation_test.sh` — the paired §1.1
  mutation test: the field deleted, the field emptied, zero obsolete items and no
  tracker, each in a scratch tree, plus a clean tracker that must not be refused.
* `scripts/gates/cm_closure.sh` — the §11.4.15 vocabulary gate that admits
  `Obsolete (→ Fixed.md)` as a terminal value.
* `scripts/gates/cm_closure_vocab_type_aware.sh` — the Type↔Status agreement gate.
* `scripts/gates/cm_item_reopened_details.sh` — the §11.4.34 sibling
  `**Reopened-Details:**` gate.

## Last verified date

2026-12-07 — run against this repository: `3 obsolete item(s) examined, 0
violation(s)`; paired mutation test `6/6` cases behaved as required.
