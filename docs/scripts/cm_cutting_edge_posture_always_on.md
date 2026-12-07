# cm_cutting_edge_posture_always_on.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-08T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Control needles (§11.4.201(6)/(7)(b))](#control-needles-11420167b)
- [Related scripts](#related-scripts)
- [Declared NOT-CHECKED gap (§11.4.6)](#declared-not-checked-gap-1146)
- [Last verified](#last-verified)

## Overview
The `CM-CUTTING-EDGE-POSTURE-ALWAYS-ON` gate for **§11.4.260**. The anchor mandates that
every work product is built for cutting-edge enterprise quality aimed at production
deployment, over a **closed** set of ten production-readiness invariants (functional
completeness, observability, resilience, security, performance, maintainability,
deployability, documentability, testability, operational runbook).

Its registered deferral (`OWED-GATE-016`) recorded the gate as *"blocked: depends on the
production-readiness tracker landing first"*. The tracker landed
(`CM-PRODUCTION-READINESS-TRACKER-PRESENT`), so the blocker expired and the remaining
question is machine-decidable: **is every invariant EVALUATED for every declared
component, or is a component silently carried with unexamined invariants?**

"Always on" is therefore operationalised as the property a machine can decide: **no
unexamined invariant**. A component row that leaves an invariant column blank has not
evaluated that invariant — a component that looks ready because nobody looked at one of
its invariants.

| Id | Class | Asserts |
| --- | --- | --- |
| `C1` | structural | the tracker exists at its declared path (default `docs/PRODUCTION_READINESS.md`) |
| `C2` | structural | the matrix header declares the **closed** ten-invariant column set (all ten) |
| `C3` | structural | every per-component data row carries a value in every invariant column |
| `C4` | semantic | every value is drawn from the **closed** symbol set `{G, A, R, N/A, UNK}`; a blank cell is an UNEXAMINED invariant and FAILs |

## Prerequisites
- `bash`, `awk`, `grep`, `mktemp`.
- A tracker document whose matrix has a `Component | F | O | R | S | P | M | D | Doc | T | U`
  shaped header. The path is consumer DATA (`--path`), never hardcoded to one project.

## Usage examples

```bash
# judge this repository's tracker
scripts/gates/cm_cutting_edge_posture_always_on.sh

# judge another project root
scripts/gates/cm_cutting_edge_posture_always_on.sh --root /path/to/project

# a non-default tracker path (consumer DATA, §11.4.35)
scripts/gates/cm_cutting_edge_posture_always_on.sh --path docs/READINESS_MATRIX.md

# quiet (PASS lines suppressed; FAIL/BLIND/SKIP always print)
scripts/gates/cm_cutting_edge_posture_always_on.sh --quiet
```

Paired §1.1 mutation test:

```bash
scripts/gates/cm_cutting_edge_posture_always_on_mutation_test.sh
```

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | PASS — every declared component evaluated all ten closed invariants with a legal symbol |
| `1` | FAIL — tracker absent, an invariant column missing, or an unexamined/illegal cell |
| `2` | BLIND — a control needle could not be certified; no claim is made |
| `3` | SKIP — the tracker declares **zero** component rows: nothing is claimed, so nothing is confirmed |
| `64` | usage error |

**Exit 3 is load-bearing, not cosmetic.** "No component declared" is *absence of
evidence*, and absence is never a PASS (the rule: never PASS on absence). The paired
mutation `GM4_zero_rows_pass_not_skip` proves it: turning that SKIP into a PASS makes the
`zero-rows` case fail.

## Edge cases
- **Tracker absent** → FAIL (exit 1), because the tracker is a mandated artefact of
  §11.4.260, not an optional per-project extra.
- **Tracker present, header declares nine of ten invariants** → FAIL. The set is CLOSED;
  a missing column makes that invariant invisible for *every* component.
- **A `| Field | Value |` metadata pair before the matrix** → ignored: the header
  instrument requires a header declaring all ten invariant tokens, so a metadata table
  cannot satisfy C2.
- **Zero component rows** → SKIP (exit 3), never PASS.
- **A cell holding `N/A`** → legal (the invariant has no subject for that component); the
  tracker's own legend requires the reason to be stated, which this gate does NOT verify
  (see the declared gap below).

## Internal behaviour
The gate parses with two awk programs. `HDR_AWK` finds the first table header whose cells
include every closed invariant token and prints its invariant-column count. `ROW_AWK` then
emits one line per data row of *that* table, shaped `<rowno>\t<ncells>\t<offending
invariants>`, so a single instrument serves both the control needle and the real verdict.

The verdict must be decided in `END`: a bare `exit 0` inside an awk rule still runs `END`,
so an earlier `END { exit 1 }` reported 1 on a fully-valid needle — a false BLIND caught by
this gate's own control needle and fixed. (The awk program is also written without
backticks: a backtick inside a single-quoted awk program opens a shell command substitution
and truncates the program — measured on this file.)

## Control needles (§11.4.201(6)/(7)(b))
Before any verdict the same instruments run on a synthetic matrix where:
- a planted valid 10-invariant matrix **MUST** be seen (otherwise BLIND);
- an out-of-set token `YELLOW` **MUST** be rejected (otherwise BLIND);
- a row with a **BLANK** invariant cell **MUST** be rejected (otherwise BLIND).

A needle that fails ⇒ BLIND (exit 2). No verdict is ever produced from an uncertified
instrument.

## Related scripts
- `cm_production_readiness_tracker_present.sh` — the tracker this gate reads (presence and shape).
- `cm_readme_badge_row_at_top.sh`, `cm_badge_closed_color_vocabulary.sh`,
  `cm_badge_machine_derived_source.sh`, `cm_production_readiness_gauge.sh` — the §11.4.259 badge family.
- `cm_zero_findings_audit_sweep.sh` — sibling §11.4.261 family; its `--standalone-canon`
  path is the precedent for honest SKIP (exit 3) instead of a vacuous PASS.

## Declared NOT-CHECKED gap (§11.4.6)
This gate proves every declared component has **evaluated** all ten invariants with a legal
symbol. It does **not** prove any cell's claim is true: a `G` citing evidence that does not
exist, a stale cell, or an `N/A` whose stated reason is wrong are §11.4.262 / §11.4.226
matters not caught here.

## Last verified
2026-12-08 — gate PASS on this repository (21 component rows, all ten invariants evaluated);
paired mutation suite `SUMMARY pass=11 fail=0`, `MUTATION PAIR VALID`.
