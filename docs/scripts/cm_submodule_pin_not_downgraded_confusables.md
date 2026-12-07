# cm_submodule_pin_not_downgraded_confusables.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Format](#format)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
The **Unicode confusables table** for `CM-SUBMODULE-PIN-NOT-DOWNGRADED` — a data file, not a script.

`cm_submodule_pin_not_downgraded_confusables.tsv` maps confusable code points so the gate's normalisation can
detect a **homoglyph-downgraded pin**: a submodule pin value written with a look-alike character (a Cyrillic or
Greek or fullwidth digit/letter, a mathematical alphanumeric, a zero-width joiner) that renders identically in a
terminal or diff view but compares differently in bytes. Without normalisation, a "same pin" that differs only in
homoglyphs passes an exact-compare guard.

Size: **21,186 rows**, ~403 KB — the larger of the two data tables behind this gate.

## Format
Two TAB-separated columns per row:

```text
<source-codepoint>	<target-codepoint> [<target-codepoint> ...]
```

Examples from the head of the file:

```text
0022	0027 0027
0025	00BA 002F 2080
0030	004F
0031	006C
0049	006C
```

So one source code point may map to **several** targets — `%` (U+0025) is confusable with `º`, `/` and the
modifier letter zero. The gate's normaliser folds each source onto its target(s) before comparison, which is why
`CM-SUBMODULE-PIN-NOT-DOWNGRADED` can catch a pin that looks identical but is not.

## Prerequisites
- No runtime: this is a data file.
- Consumers: the gate's Python authoriser check (the `NORM` / `NORMCLS` member kinds enumerated by
  `cm_submodule_pin_not_downgraded_members.py`) and the paired mutation test.

## Usage examples
```bash
# row count (the table's own size contract)
grep -c . scripts/gates/cm_submodule_pin_not_downgraded_confusables.tsv

# what does a given source code point fold onto?
grep -P '^0030\t' scripts/gates/cm_submodule_pin_not_downgraded_confusables.tsv

# every source that has more than one target
awk -F'\t' 'NF>1 && split($2,a," ")>1 {c++} END {print c}' \
  scripts/gates/cm_submodule_pin_not_downgraded_confusables.tsv
```
There are **no flags** — the file takes no arguments. It is read by the gate and the mutation suite, never
executed.

## Exit codes
**Not applicable.** This is a TSV data table; it has no exit-code contract. The verdicts that depend on it are
issued elsewhere:

- the **gate itself** (`cm_submodule_pin_not_downgraded.sh`) fails when a pin differs only by a foldable code
  point;
- `cm_submodule_pin_not_downgraded_mutation_test.sh` kills the `NORM` / `NORMCLS` mutants, which is what proves the
  table is actually consulted rather than merely present;
- `cm_submodule_pin_not_downgraded_sites.py lint static` requires each site to have a fixture (`S1`, `S3`).

A table that is present but unused would produce no findings here — the mutation suite is what proves it is
load-bearing (§11.4.115(F)). Do not report "the confusables table exists" as coverage.

## Edge cases
- **One-to-many mappings are intentional.** `%` legitimately folds onto three targets; a loader that assumed a
  single target per row would silently drop two of them.
- **The table is data, so a wrong row is a wrong guard.** A missing fold means a homoglyph passes; an over-broad
  fold could merge two genuinely distinct pins. Both directions are the mutation suite's business (`fo` and `fr` in
  the inventory's `need` column).
- **`CF_CLASSES` is verified against a whole-code-space enumeration on every suite run**, and a difference exits
  **2 (META)** — so the casefold-only subset cannot drift from Unicode reality silently.
- **Never hand-tune a row to make a specific test pass.** A targeted row added to silence one fixture is a
  false-negative generator for every other input in the same class.
- **Honest scope (§11.4.6).** The table's existence and size prove only that a mapping set is shipped. The
  evidence that it works is the killed `NORM`/`NORMCLS` mutants and the differential proofs, not the file.

## Internal behaviour
Read once at normalisation time, keyed by **decimal code point** in the left column. For each character of the value
it is comparing, the normaliser looks the character's code point up in this table and folds it onto the mapped
target(s) before the comparison — so `%` (U+0025) folds onto `º`, `/` and the modifier letter zero, and a pin
differing only by such a character compares equal to its ASCII form. The table is consulted **in addition to**
Unicode NFKC normalisation and case-folding, not instead of them: NFKC handles the canonical-equivalence classes,
this table handles the visual-confusable classes that Unicode does not equate. A one-to-many row fans the
character out to several folded candidates rather than picking one, so a loader that assumed a single target per
row would silently drop candidates and open a false-negative. Load failures, a malformed row, or a code point
outside the table leave the character unfolded — which is a false negative, not a pass, and is why the mutation
suite's `NORM`/`NORMCLS` mutants exist to prove the lookup is actually reached.

## Related scripts
- `scripts/gates/cm_submodule_pin_not_downgraded.sh` — the gate whose authoriser normalisation consumes this table.
- `scripts/gates/cm_submodule_pin_not_downgraded_members.py` — enumerates the `NORM` / `NORMCLS` mutants that prove
  the table is load-bearing, and re-verifies `CF_CLASSES` per run.
- `scripts/gates/cm_submodule_pin_not_downgraded_members_eq.tsv` — the equivalence claims for generated members,
  each proven under the pinned GNU `date` **and** the host's alternative `date` implementation.
- `scripts/gates/cm_submodule_pin_not_downgraded_inventory.tsv` — the per-member `need` directions.
- `scripts/gates/cm_submodule_pin_not_downgraded_sites.tsv` — the site table's charset-class rows.
- Docs: `docs/scripts/cm_submodule_pin_not_downgraded_members.md`.

## Last verified
2026-12-04 — the two-column format, the one-to-many mapping semantics, the row count (21,186) and the consumer
relationships read from `scripts/gates/cm_submodule_pin_not_downgraded_confusables.tsv` in this worktree.
