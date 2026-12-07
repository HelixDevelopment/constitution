# cm_dependency_register_verdicts.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [Why A4 is the named golden-BAD](#why-a4-is-the-named-golden-bad)
  - [Why A5 exists](#why-a5-exists)
  - [Why A6 exists (A-011)](#why-a6-exists-a-011)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-DEPENDENCY-REGISTER-VERDICTS` (T232) for **FR-013 / FR-015**, formalised as **§11.4.270(A)–(C)**.

Every dependency a project proposes to adopt carries a **register row** with a closed-set existence verdict —
`VERIFIED`, `AMBIGUOUS` or `UNVERIFIED` — backed by a citable artefact. This gate drives the real register
resolver through a fixture matrix and asserts each verdict rule by name.

| Id | Class | Asserts |
| --- | --- | --- |
| `DRV-A0` | structural | the E6 register and its reader are present |
| `DRV-A1` | RUNTIME | the **real** register validates |
| `DRV-A2` | RUNTIME | GOLDEN-BAD: a verdict outside `{VERIFIED, AMBIGUOUS, UNVERIFIED}` is refused, **naming the entry** |
| `DRV-A3` | RUNTIME | GOLDEN-BAD: an empty `artifact_url` is refused, naming it |
| `DRV-A4` | RUNTIME | GOLDEN-BAD: the **name-collision** fixture resolves `AMBIGUOUS` and never `VERIFIED` |
| `DRV-A5` | RUNTIME | NEGATIVE CONTROL: an exact name+description match **does** resolve `VERIFIED` |
| `DRV-A6` | RUNTIME | GOLDEN-BAD: an `UNVERIFIED` verdict worded as a claim of *non-existence* is refused (A-011) |

### Why A4 is the named golden-BAD
2 of the 21 externally named tools in the Phase-0 census were **name collisions**: a real project carries the
name and does an unrelated job. A resolver that matched on the name would admit precisely the entries most
likely to *look* adoptable, so the collision case is the one the selftest is built around.

### Why A5 exists
Without it, A4 is satisfiable by a resolver that answers `AMBIGUOUS` to everything — refusing correct
behaviour, which §11.4.201(1) rates exactly as seriously as a false pass.

### Why A6 exists (A-011)
For at least three of the six not-found entries, a real project doing exactly the described job exists under a
**different name**. "Not found" is an absence on *one search path*; recording it as non-existence would send the
next reader to the wrong conclusion (§11.4.6 — an uncertified absence is not evidence).

## Prerequisites
- `bash`, `grep`, `mktemp`.
- The E6 dependency register and its reader at their default paths, or `--register` overriding the register.

## Usage examples
```bash
# the standard invocation
bash scripts/gates/cm_dependency_register_verdicts.sh

# audit a mutated register copy
bash scripts/gates/cm_dependency_register_verdicts.sh --register /tmp/mutant/register.tsv

# declare that this checkout IS the canon repository
bash scripts/gates/cm_dependency_register_verdicts.sh --standalone-canon
```
Flags: `--register <path>`, `--standalone-canon`, `-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | **PASS** — nothing FAILed and nothing was BLIND. |
| `1` | **FAIL** — at least one assertion FAILed **or** was BLIND. |
| `2` | Usage error — unknown argument, or the scratch directory could not be created. |

**BLIND does not get its own exit code here.** The gate prints one `CN-VERDICT` line per assertion (naming the
id and its class) and a final `CN-SUMMARY` with `PASS= / FAIL= / BLIND= / SKIP=` counts, and it exits 0 *only*
when FAIL and BLIND are both zero. So exit 1 means "read the verdict lines" — it covers both "an entry is
wrong" and "the instrument could not see". Reporting exit 1 as a plain content failure is the mistake to avoid.

## Edge cases
- **`--standalone-canon` declares topology, it does not weaken a check.** It changes default path resolution
  for the canon repository; the verdict rules are identical.
- **A2–A4 must name the offending entry.** A refusal that does not say *which* entry it refused is
  undiagnosable, so names are part of the assertion, not cosmetics.
- **A6 is about wording, not about the verdict token.** `UNVERIFIED` is honest; `UNVERIFIED` phrased as "this
  project does not exist" is a claim the search cannot support.
- **A1 validates the REAL register every run.** The fixture matrix does not substitute for the project's own
  rows — a project with a malformed real row fails even if every golden case passes.
- **Honest scope (§11.4.6).** A PASS proves the register's verdict rules are applied correctly. It does not
  prove a `VERIFIED` dependency is fit for the purpose it was adopted for — that is
  `cm_dependency_adoption_admitted.sh` plus §11.4.244 contract testing.

## Internal behaviour
Parses args, creates `$TMP` (exit 2 on failure), then runs A0–A6 in order; each prints a `CN-VERDICT` line and
accumulates into the summary counters. Fixtures are materialised inside `$TMP` from the shared claim-ledger
engine, so no real register is mutated. Read-only against the project.

## Related scripts
- `scripts/gates/cm_dependency_adoption_admitted.sh` — the adoption side (FR-014, FR-020, FR-021).
- `scripts/gates/cm_dependency_register_verdicts_mutation_test.sh` — the paired §1.1 mutation test.
- `scripts/gates/lib_claim_ledger.sh` — the shared golden-good / golden-bad fixture engine.

## Last verified
2026-12-04 — assertion ids, the naming rules, flags and exit behaviour read from
`scripts/gates/cm_dependency_register_verdicts.sh` (181 lines) in this worktree.
