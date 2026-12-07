# cm_submodule_pin_not_downgraded_members.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [Why it exists (§11.4.274 / §11.4.194(6)(d) / §11.4.276(C))](#why-it-exists-114274-1141946d-114276c)
  - [What it enumerates — a closed operator set](#what-it-enumerates-a-closed-operator-set)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Generated-table columns](#generated-table-columns)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
The **mechanical member-mutant generator** for `CM-SUBMODULE-PIN-NOT-DOWNGRADED`, shipped as two files that share
this guide:

| File | Role |
| --- | --- |
| `cm_submodule_pin_not_downgraded_members.py` | the generator — enumerates guard members from the gate's own text and emits one single-line mutant per member |
| `cm_submodule_pin_not_downgraded_members.tsv` | the **generated** table — one row per mutant |

### Why it exists (§11.4.274 / §11.4.194(6)(d) / §11.4.276(C))
Three review rounds in a row (R5, R6-1/R6-2, R7-2/R7-3) found guard members **below the granularity of the
hand-written inventory** — a `case` alternative, a regex quantifier, the half of a `strip()`, one operand of an
`&&` chain. Those are members nobody's eye reliably catches. This script enumerates them **mechanically** from the
gate's own text, so the next layer is not left to a reviewer's attention.

### What it enumerates — a closed operator set
One single-line edit per mutant. **The closed operator set, and nothing else is claimed:**

| Kind | Mutates |
| --- | --- |
| `CASEALT` | every alternative of a `case` pattern `a\|b\|c)` — that alternative dropped |
| `RXQ` | every member of a bash `=~` regex — each quantifier (`{m,n}` `{m,}` `{m}` `+`) loosened and tightened, each anchor (`^` `$`) dropped, each part of a bracket class with two or more parts dropped, `[1-9]` widened to `[0-9]` |
| `STRIP` | every python `.strip()` — replaced by `.lstrip()` and by `.rstrip()` |
| `CMP` | every operator of a single-bracket test `[ x OP y ]` (the body may contain `]`, e.g. `${a[@]}`; it ends at the first ` ]`) — `=` ↔ `!=`, `-ge -gt -le -lt` to their neighbours, `-z` ↔ `-n` |
| `CMPS` | every operator of a `[[ x OP y ]]` test that is **not** a regex match — `<` ↔ `>`, `=`/`==` → `!=`, `!=` → `=`, the numeric operators and `-z`/`-n` as for `CMP` |
| `ANDOR` | every operand of a shell `&&` / `\|\|` chain that is a test — dropped (forced true before `&&`, forced false before `\|\|`) |
| `PYBOOL` | every operand of a python ` or ` / ` and ` chain in the authoriser check — dropped |
| `NEG` | every `if ! ` / `elif ! ` — the `!` dropped |
| `NORM` | every Unicode normalisation / casing member of the python authoriser check — each `unicodedata.normalize(FORM, x)` call dropped **on its own**, each `.casefold()` swapped for `.lower()` (and `.lower()` / `.upper()` for `.casefold()`), and the normaliser `f(..)` (or the case-preserving skeleton `e(..)`) dropped on each operand of an `==` compare on its own |
| `NORMCLS` | for each `.casefold()` and each class of `CF_CLASSES` (the killable casefold-only characters that change the equality, keyed casefold length / general category / first word of the name) — that one class lowered with `.lower()` instead, every other character still casefolded |

The `NORMCLS` suite additionally checks `CF_CLASSES` against its **own whole-code-space enumeration** on every run
and exits **2 (META)** on any difference — so the class table cannot silently drift from Unicode reality.

## Prerequisites
- `python3`.
- `cm_submodule_pin_not_downgraded.sh` and its hook, which the generator reads.
- The census of the normalisation class lives at `docs/qa/con046_review/r12_runs/norm_census.py`; what it finds
  outside this kind is stated there (none in the round-12 gate).

## Usage examples
```bash
# regenerate the members table from the gate's current text
python3 scripts/gates/cm_submodule_pin_not_downgraded_members.py \
  scripts/gates/cm_submodule_pin_not_downgraded.sh > /tmp/members.tsv

# compare against the committed table (the paired mutation test does this and fails on a diff)
diff /tmp/members.tsv scripts/gates/cm_submodule_pin_not_downgraded_members.tsv
```
The generator takes the gate path and writes the table to stdout. It is **not** a gate: it has no PASS/FAIL
verdict of its own and no exit-code contract beyond Python's own non-zero on an unexpected error. Its output is
consumed by the paired mutation test.

## Generated-table columns
One row per mutant, TAB-separated:

| Column | Meaning |
| --- | --- |
| `gen-<kind>-<hash>` | the generated mutant name (stable, content-derived) |
| line | the line number in the gate where the member lives |
| kind | one of the closed set above (`CMP`, `ANDOR`, …) |
| original | the exact original code text of the member |
| mutant | the exact mutated code text |
| verdict | viability — `viable` when the mutant is a real single-line edit the suite can apply |

## Edge cases
- **The table is GENERATED — never hand-edited.** A hand edit is overwritten on the next regeneration, and the
  paired mutation test fails on the diff. If a member should not exist, change the **gate's code** or add the
  member to the equivalence table (`cm_submodule_pin_not_downgraded_members_eq.tsv`) with a proof.
- **An unlisted generated member must be killed.** The equivalence table lists only members claimed equivalent,
  each naming a differential proof (`eqp`) registered in `cm_submodule_pin_not_downgraded_mutation_test.sh`. A
  generated member that is neither killed nor in that table fails the suite (§11.4.115(F): a guard nobody showed
  failing on the broken artefact is unvalidated instrumentation).
- **`CMPS` deliberately excludes regex matches** — those are `RXQ`'s domain, and double-covering them would
  produce duplicate mutants of the same member.
- **The claim is bounded by the closed operator set.** The generator's own header says so: these ten kinds are
  enumerated mechanically; a guard member expressed as none of them is not covered by this layer and is the
  hand-written inventory's job.
- **Honest scope (§11.4.6).** Generation proves the mutant **exists** as a single-line edit of a real member. It
  does not prove the suite **kills** it — that is the mutation test's verdict, recorded per mutant.

## Internal behaviour
Parses the gate's text, finds each member of the closed operator set with targeted line-oriented matching (the
single-bracket-test matcher accounts for `]` inside a body such as `${a[@]}` and stops at the first ` ]`), applies
exactly one single-line edit per member, and emits one row per mutant with a content-derived stable name. The
`NORMCLS` leg derives `CF_CLASSES` from a full code-space enumeration and the suite re-verifies that enumeration
each run. Read-only against the gate.

## Related scripts
- `scripts/gates/cm_submodule_pin_not_downgraded.sh` — the gate whose members are enumerated.
- `scripts/gates/cm_submodule_pin_not_downgraded_members.tsv` — the committed generated table this guide also
  documents.
- `scripts/gates/cm_submodule_pin_not_downgraded_members_eq.tsv` — the equivalence claims (generated member, its
  `eqp` differential proof, and the argument why no input reaches it).
- `scripts/gates/cm_submodule_pin_not_downgraded_inventory.tsv` — the hand-written inventory of guard members and
  sites.
- `scripts/gates/cm_submodule_pin_not_downgraded_sites.sh` — the sibling site census and lint (documented as
  `cm_submodule_pin_not_downgraded_sites`).
- `scripts/gates/cm_submodule_pin_not_downgraded_mutation_test.sh` — the suite that kills each mutant.

## Last verified
2026-12-04 — the closed operator set, the ten kinds, the `CF_CLASSES` meta-check, the generated-table columns and
the equivalence-table contract read from `scripts/gates/cm_submodule_pin_not_downgraded_members.py` and
`cm_submodule_pin_not_downgraded_members.tsv` (154 lines) in this worktree.
