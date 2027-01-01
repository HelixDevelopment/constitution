# enumerate_decision_mutants — guide

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-24T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [The honest scope, stated by the tool itself](#the-honest-scope-stated-by-the-tool-itself)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/validation/enumerate_decision_mutants.py` (559 lines).
Tests: [`test_enumerate_decision_mutants`](test_enumerate_decision_mutants.md) (fast guard) and
[`test_enumerate_decision_mutants_r2_regression`](test_enumerate_decision_mutants_r2_regression.md).

## Overview

A mechanical decision-point mutation census (CON-158 / CON-147 round 6, §11.4.274).

**Why it exists:** the class "a reviewer mutant of the guarded script survives" recurred in rounds 3,
4 and 5 because each round's paired-mutant table was **written by hand**. Hand-written tables miss the
mutant nobody thought of, and the miss is invisible: the report says "all killed".

This tool enumerates the decision points of a fixed set of target scripts that are matched by its
**closed list of single-edit operators**, runs each mutant against the target's regression test in a
scratch copy of `scripts/`, and reports each mutant **KILLED**, **SURVIVED**, or **EQUIVALENT** (the
last only with a recorded proof in the equivalence ledger).

## Prerequisites

- `python3`; the target scripts and their regression tests.

## Usage

```sh
python3 scripts/validation/enumerate_decision_mutants.py --list      # enumerate, run nothing
python3 scripts/validation/enumerate_decision_mutants.py             # full census (hours)
```

The full census runs every mutant against its test and **takes hours**; `--list` and the fast guard
exist so the parts needing no mutant run are checked in seconds.

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every enumerated mutant is KILLED or has an EQUIVALENT proof (an `unstable=N` count in the summary is not an error but must be read, see below) |
| non-zero | a SURVIVED mutant (a hole in the regression tests), a BLIND control, or a STALE ledger entry |

**Ledger kills are re-run (B8).** A KILLED or KILLED-TIMEOUT verdict of a mutant that has a ledger entry is re-run
up to `LEDGER_KILL_RERUNS` (2) times. The entry is STALE only when every re-run also kills. When a re-run passes, the
tool prints an `UNSTABLE` line, counts the mutant as EQUIVALENT and counts it in the `unstable=N` summary field. Measured
cause: under host load the meta target's test intermittently failed on one mutant whose ledger proof is correct.
Limit: one passing re-run cannot tell such a flake from a false entry whose mutant is killed only intermittently, so an
`unstable` count above 0 is UNCONFIRMED and the entry should be re-examined. Mutants without a ledger entry are never
re-run and never upgraded.

## The honest scope, stated by the tool itself

Because the operator list is **closed**, the census enumerates the decision points **those operators
match**, not every decision point of its targets. Reviewer mutants Y1, Y2, Y8, Y9 and Y10 are real
decision-point mutants that no operator generates.

That limitation was once described as "every decision point" / "closes the class" in the docstring, the
meta-test header and the tracker text — and
[`test_decision_mutant_census_wording_r1_regression`](test_decision_mutant_census_wording_r1_regression.md)
exists to keep the honest wording in place. A tool that overstates its coverage is worse than one with
a narrow scope, because the narrow scope is auditable.

## Edge cases

- **EQUIVALENT requires a recorded proof** in the equivalence ledger. An unproven "equivalent" is a
  survivor with an excuse.
- **A ledger entry whose mutant is later KILLED is STALE** (`is_stale_killed()`, round-2 finding n2):
  the proof has become false. An entry whose decision point no longer exists is stale too.
- **Process cleanup is part of correctness** (round-2 finding n1): `run_bounded` killed only its own
  process group, but GNU `timeout` starts a new process group, so children kept running up to 125 s
  into the next mutant. Every process of the run's **session** is now killed, with the session id kept
  across `setpgid` — a leaked child makes the next mutant's result untrustworthy.
- The census mutates a **scratch copy** of `scripts/`, never the live tree.

## Internal behaviour

Load the target set → apply each closed-list operator to each match → for each mutant: write a scratch
copy, run the target's regression test bounded, record KILLED/SURVIVED, restore → consult the
equivalence ledger for survivors → report.

## Related scripts

- [`test_enumerate_decision_mutants`](test_enumerate_decision_mutants.md) — the fast structural guard.
- [`test_enumerate_decision_mutants_r2_regression`](test_enumerate_decision_mutants_r2_regression.md)
  — the n1/n2 regression guard.
- [`test_decision_mutant_census_wording_r1_regression`](test_decision_mutant_census_wording_r1_regression.md)
  — the honest-scope wording guard.

## Last verified date

2026-12-05 — docstring purpose, the closed-operator scope and the two round-2 fixes read at this
revision. Not executed.
