# cm_submodule_pin_not_downgraded_sites.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [Why it exists (CON-046 round 11; review r10 section 7; §11.4.276(C)/(E)(3))](#why-it-exists-con-046-round-11-review-r10-section-7-114276ce3)
  - [What a SITE is](#what-a-site-is)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [The static lint's six assertions](#the-static-lints-six-assertions)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
The **site census and site-table lint** for `CM-SUBMODULE-PIN-NOT-DOWNGRADED`, shipped as two files that share this
guide:

| File | Role |
| --- | --- |
| `cm_submodule_pin_not_downgraded_sites.py` | the tool — `census` emits sites, `lint static` / `lint dynamic` verify the site table |
| `cm_submodule_pin_not_downgraded_sites.tsv` | the **site table** — one row per exact-compare or character-set site |

### Why it exists (CON-046 round 11; review r10 section 7; §11.4.276(C)/(E)(3))
The fixtures of the paired mutation test are **derived from a site table**, not chosen per reported site. That is
the difference between "we tested the site a reviewer happened to report" and "we enumerated every site and each
one has a fixture".

### What a SITE is
One **exact-compare token** — a shell test `[ ]` / `[[ ]]`, a `case` statement or case arm, an `awk` comparison, a
python comparison, `strip()`, `in`, `startswith` — or one **character-set token** — `IFS=`, `read -d ''`,
`awk -F`, the `\036` / `\037` / `\0` separators, a `${var%%pattern}` / `${var#pattern}` / `${var//x/}` split, a NUL
check, a `date` call — in the gate's code (from `set -uo pipefail` on) **or in the hook**.

## Prerequisites
- `python3`.
- `cm_submodule_pin_not_downgraded.sh`, its hook, the site table, the paired mutation test, the inventory table and
  (for the dynamic lint) `dirs.tsv` and the `eqok` list.

## Usage examples
```bash
# emit one line per site: <file>:<line> TAB <kind> TAB <token>
python3 scripts/gates/cm_submodule_pin_not_downgraded_sites.py census \
  scripts/gates/cm_submodule_pin_not_downgraded.sh scripts/hooks/<hook>.sh

# static lint: table shape, census bijection, anchors, vector keys, inventory ids, registered mutants
python3 scripts/gates/cm_submodule_pin_not_downgraded_sites.py lint static \
  <gate> <hook> <table> <test> <inventory>

# dynamic lint: every mutant a data row names was killed, and every proof passed
python3 scripts/gates/cm_submodule_pin_not_downgraded_sites.py lint dynamic \
  <gate> <hook> <table> <test> <inventory> <dirs.tsv> <eqok>
```
**No flags** — the mode is a positional subcommand (`census`, `lint static`, `lint dynamic`) followed by positional
paths.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | Clean — no findings. |
| `1` | Findings were reported. |
| `2` | Usage error (wrong subcommand or argument count). |

Both lints are **verdict-bearing** and read-only. There is no BLIND code, and that is compensated for by the census
needles described below — the tool refuses to let a blind census pass by making a wrong needle a **finding**.

## The static lint's six assertions
| Id | Asserts |
| --- | --- |
| `S0` | every row has **8 fields** and a **unique id** |
| `S1` | every census site has **exactly one** row **and** every row is a census site — matched on **line and token**, with the n-th equal token on a line identified by the `nth` column |
| `S2` | a row's **anchor** occurs in exactly **one** code line |
| `S3` | a **data row** (`class` sha / path / ident / date / num / text / charset) names vector keys that occur in the test's `want` (or `nc` with a reason saying *"not constructible"* or *"equivalent"*) **and** at least one registered mutant or proof (an `nc` row may name `-`) |
| `S4` | an **internal row** (`rc`, `flag`, `mode`, `env`, `empty`) names inventory ids that **exist** — a struct row (a `case` statement or loop test that decides nothing by itself) names none, with a reason |
| `S5` | every named mutant / proof is **registered** in the test |

**Census needles (§11.4.201(7)(b)):** known token counts on **three known lines** and on **three fabricated
lines**. A wrong needle is a **finding**, so a blind census cannot pass — the fabricated lines prove the census
does not match everything, and the known lines prove it can still see.

## Edge cases
- **`S1` is a bijection in both directions.** A row without a site is as much a defect as a site without a row: the
  table must not carry stale fixtures for code that no longer exists.
- **`S2` requires a unique anchor.** An anchor occurring on two code lines is ambiguous, so the tool cannot tell
  which member a row describes — that is reported, not resolved.
- **`nc` must carry a reason** naming *why* the vector is not constructible or is equivalent. A bare `nc` is a
  finding, because it would be an unmotivated exemption.
- **Only `nc` data rows may name `-` for mutants.** A data row that names no mutant and is not `nc` has no fixture.
- **The fabricated-line needles are the false-null guard.** They prove the census does not over-match, which is the
  opposite failure from blindness and just as damaging.
- **Honest scope (§11.4.6).** The static lint proves the table and the code agree **structurally**. The dynamic
  lint proves each named mutant was killed and each proof passed. Neither proves the *set* of site kinds is
  exhaustive for arbitrary future code — the closed kind list is the tool's stated boundary.

## Internal behaviour
`census` walks the gate and hook from `set -uo pipefail` on, recognises each exact-compare and character-set site,
and prints `<file>:<line> TAB <kind> TAB <token>`. `lint static` parses the 8-column table and runs S0–S5 plus the
six census needles. `lint dynamic` cross-references each data row's named mutants against `dirs.tsv` (a killed
mutant has a direction) and each named proof against the registered `eqok` list. Read-only; exit 1 on any finding,
2 on usage.

## Related scripts
- `scripts/gates/cm_submodule_pin_not_downgraded.sh` — the gate whose sites are censused.
- `scripts/gates/cm_submodule_pin_not_downgraded_sites.tsv` — the committed site table this guide also documents.
- `scripts/gates/cm_submodule_pin_not_downgraded_inventory.tsv` — the inventory `S4` resolves internal-row ids
  against.
- `scripts/gates/cm_submodule_pin_not_downgraded_mutation_test.sh` — the suite whose fixtures are derived from the
  site table.
- `scripts/gates/cm_submodule_pin_not_downgraded_members.sh` — the sibling member-mutant generator (documented as
  `cm_submodule_pin_not_downgraded_members`).

## Last verified
2026-12-04 — the site definition, the S0–S5 assertions, the six census needles, the exit contract and the
8-column table shape read from `scripts/gates/cm_submodule_pin_not_downgraded_sites.py` and
`cm_submodule_pin_not_downgraded_sites.tsv` (171 lines) in this worktree.
