# cm_submodule_pin_not_downgraded_inventory.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Columns (TAB-separated)](#columns-tab-separated)
- [The `need` column — the closed direction vocabulary](#the-need-column-the-closed-direction-vocabulary)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
The **guard inventory** for `CM-SUBMODULE-PIN-NOT-DOWNGRADED` — a data table, not a script.

`cm_submodule_pin_not_downgraded_inventory.tsv` carries **one row per guard MEMBER or SITE** of
`cm_submodule_pin_not_downgraded.sh`. It is the hand-written counterpart to the two mechanical enumerators
(`cm_submodule_pin_not_downgraded_members.py` and `cm_submodule_pin_not_downgraded_sites.py`): the hand-written
inventory names the members and the required mutation directions a reviewer reasoned about, while the generators
exhaustively enumerate the textual members below that granularity.

Sequence: CON-046, structural round CON-146, re-minted CON-194, then CON-280.

## Columns (TAB-separated)
| Column | Meaning |
| --- | --- |
| `id` | the member/site id the site table and the differential proofs resolve against |
| `anchor` | a **fixed string occurring exactly once** in the gate's code — this is how a row is tied to a real member rather than to a line number that drifts |
| `mutants` | comma list of Part-2 mutant names that exercise this member |
| `eq` | comma list of equivalence-proof names, or `-` |
| `need` | the required mutation direction(s): `both` / `fo` / `fr` / `ch` (see below) |
| `reason` | why that direction set is what is needed |

## The `need` column — the closed direction vocabulary
| Value | Meaning |
| --- | --- |
| `both` | the mutants must show **both** a fail-open (`fo`: a refusal became exit 0) **and** a false refusal (`fr`: an exit 0 became a refusal) |
| `fo` | only the fail-open direction is required — `reason` says why the other has no form |
| `fr` | only the false-refusal direction is required — `reason` says why the other has no form |
| `ch` | any observable change counts |

`both` is the default expectation for a load-bearing member, because §11.4.201 rates a false-positive refusal
exactly as seriously as a false pass (§11.4.201(1)). A member that can only fail in one direction must say so in
`reason` — that field is the justification for the narrower requirement, not decoration.

## Prerequisites
- No runtime: this is a data file.
- Consumers: `cm_submodule_pin_not_downgraded_sites.py lint static` (`S4` resolves internal-row ids against this
  table) and the paired mutation test.

## Usage examples
```bash
# inspect the inventory's shape (columns and row count)
grep -c . scripts/gates/cm_submodule_pin_not_downgraded_inventory.tsv

# find every row that requires both directions
awk -F'\t' 'NR>6 && $5=="both" {print $1}' scripts/gates/cm_submodule_pin_not_downgraded_inventory.tsv

# find the rows whose anchor is a given member
grep -n 'need()' scripts/gates/cm_submodule_pin_not_downgraded_inventory.tsv
```
There are **no flags** — the file takes no arguments. It is read by the lint and the mutation test, never executed.

## Exit codes
**Not applicable.** This is a TSV data table; it has no exit-code contract. The verdicts over it are issued by:

- `cm_submodule_pin_not_downgraded_sites.py lint static` — `S4` (an internal row naming a nonexistent id is a
  finding) and `S5` (every named mutant/proof must be registered in the test);
- `cm_submodule_pin_not_downgraded_mutation_test.sh` — kills each named mutant and requires the declared direction.

So: **the file itself cannot be BLIND or PASS.** If you are looking for a PASS/FAIL from this path, you want one
of those two consumers.

## Edge cases
- **`anchor` must occur exactly once in the gate.** `S2` of the site lint reports a duplicate or missing anchor as
  a finding, because an ambiguous anchor lets a row describe an unknown member. When the gate's code is refactored,
  anchors must be updated in the same change.
- **A row without a mutant must be justified.** `S5` requires every named mutant to be registered in the test; an
  unexercised member is unvalidated instrumentation (§11.4.115(F)).
- **`eq` claims are proofs, not assertions.** An equivalence entry must name a registered differential proof
  (`eqp`) that passes; a claim without a passing proof is a finding.
- **`reason` is load-bearing for `fo` / `fr` / `ch`.** It is how a narrowed requirement is auditable rather than a
  quiet exemption.
- **The inventory is hand-written; the members and sites tables are generated.** Do not move a generated row into
  this file to silence a finding — that would replace mechanical coverage with a claim.
- **Honest scope (§11.4.6).** The inventory records what a reviewer believed needed proving. It does not by
  itself prove anything: the evidence is the killed mutants and the passing differential proofs that the site lint
  and the mutation test check.

## Internal behaviour
Parsed as a TSV keyed by `id`, with the leading comment block skipped. Two independent readers consume it and each
uses it differently. The **site lint** (`cm_submodule_pin_not_downgraded_sites.py lint static`) resolves an
*internal* row's `gen` column as a list of inventory ids and reports `S4` when one does not exist here — a struct
row (a `case` statement or loop test that decides nothing by itself) names none, with a reason. The **mutation
test** treats this table as the declaration of what each member must be able to do: for every row it applies the
mutants named in `mutants`, and checks that at least one produced the fail-open observation and at least one the
false-refusal observation demanded by `need` (`both` requires both; `fo` / `fr` / `ch` require the narrowed set
justified in `reason`). A row whose `anchor` no longer occurs exactly once in the gate is reported by `S2` rather
than silently skipped, so a refactor that moves a member cannot leave a stale row behind without a finding.

## Related scripts
- `scripts/gates/cm_submodule_pin_not_downgraded.sh` — the gate whose members and sites this inventory describes.
- `scripts/gates/cm_submodule_pin_not_downgraded_sites.py` — `S4`/`S5` resolve this table's ids and check its ids
  against the census.
- `scripts/gates/cm_submodule_pin_not_downgraded_sites.tsv` — the site table that carries the per-site fixture keys.
- `scripts/gates/cm_submodule_pin_not_downgraded_members.py` — the mechanical enumerator for members below the
  hand-written granularity.
- `scripts/gates/cm_submodule_pin_not_downgraded_mutation_test.sh` — kills the named mutants and enforces the
  declared `need` direction.

## Last verified
2026-12-04 — the column set, the `need` closed vocabulary, the sequencing note and the consumer relationships read
from `scripts/gates/cm_submodule_pin_not_downgraded_inventory.tsv` (272 lines) and the site-lint assertions in
this worktree.
