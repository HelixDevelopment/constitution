# cm_dependency_adoption_admitted.sh

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-04 |
| Last modified | 2026-12-21T07:26:13Z |
| Status | active |

## Round mainfix (2026-12-21): the sweep result is produced fresh

The gate no longer reads a tracked `wiring_sweep_result.tsv` (untracked, ignored). It runs the sweep itself into `$TMP`
(`wiring_sweep_produce`) and judges that result against the live fingerprint. New checks: `DAA-A7-SWEEP-RESULT-FRESH` (BLIND when
the sweep cannot run, FAIL when the produced result is stale, PASS otherwise), `DAA-A7b-FORGED-FINGERPRINT-REFUSED` and
`DAA-A7c-EXACT-FINGERPRINT-ADMITTED`. `--sweep <path>` still supplies a result explicitly; it is judged the same way. `dr_adopt` takes an
optional fingerprint and refuses a missing or different one.

## Table of contents

- [Overview](#overview)
  - [Why A4 insists the covering rule is *named*](#why-a4-insists-the-covering-rule-is-named)
  - [Why A5 treats a missing sweep result as a *refusal*](#why-a5-treats-a-missing-sweep-result-as-a-refusal)
  - [Why A6 is not optional](#why-a6-is-not-optional)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-DEPENDENCY-ADOPTION-ADMITTED` (T233) for the **adoption side** of **FR-014 / FR-020 / FR-021**, formalised
as **§11.4.270(D)**.

A dependency may be added to a project only when it clears three things at once: its existence verdict is
`VERIFIED`, it maps to a **recorded** uncovered capability gap, and the **wiring sweep has produced a result**.
This gate drives the real adoption seam through a fixture matrix and asserts each refusal shape by name.

| Id | Class | Asserts |
| --- | --- | --- |
| `DAA-A0` | structural | the E6 reader and the recorded gap table are present |
| `DAA-A1` | structural | the gap table carries **exactly** the four recorded gaps |
| `DAA-A2` | RUNTIME | GOLDEN-BAD: an `UNVERIFIED` entry is refused with `dependency_NOT_VERIFIED` |
| `DAA-A3` | RUNTIME | GOLDEN-BAD: an `AMBIGUOUS` entry is refused the same way |
| `DAA-A4` | RUNTIME | GOLDEN-BAD: a `VERIFIED` entry outside the gaps is refused with `dependency_GAP_UNMAPPED` **and the covering rule is named** |
| `DAA-A5` | RUNTIME | GOLDEN-BAD: adoption is refused while the wiring sweep has produced no result, and the refusal **names the absent path** (FR-021) |
| `DAA-A6` | RUNTIME | NEGATIVE CONTROL: a `VERIFIED` entry mapped to a recorded gap, with a sweep result present, **is** admitted |

### Why A4 insists the covering rule is *named*
A bare rejection tells the proposer nothing and invites the restatement FR-018 refuses. Naming the covering
rule turns "no" into "bind to this seam instead" — the only form of refusal that moves the work forward.

### Why A5 treats a missing sweep result as a *refusal*
A missing result is **not** "no findings". A broken instrument and a clean tree produce the identical quiet
zero, and reading the absent one as clean is exactly the false null §11.4.201(6) closes.

### Why A6 is not optional
Without it, A2–A5 are satisfied by a seam that refuses *every* adoption. That is not a stricter gate, it is a
broken one (§11.4.201(1) — a false-positive refusal is as serious as a false pass).

## Prerequisites
- `bash`, `grep`, `mktemp`.
- The E6 reader and the recorded gap table at their default paths, or `--gaps` overriding the table.
- A wiring-sweep result at its default path, or `--sweep` overriding it.

## Usage examples
```bash
# the standard invocation with default paths
bash scripts/gates/cm_dependency_adoption_admitted.sh

# audit a mutated gap table (how the mutation test isolates itself)
bash scripts/gates/cm_dependency_adoption_admitted.sh --gaps /tmp/mutant/gaps.tsv

# audit against a specific sweep result
bash scripts/gates/cm_dependency_adoption_admitted.sh --sweep /tmp/sweep/result.json
```
Flags: `--gaps <path>`, `--sweep <path>`, `-h|--help`. Nothing else.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | **PASS** — nothing FAILed and nothing was BLIND. |
| `1` | **FAIL** — at least one assertion FAILed. |
| `2` | Usage error — unknown argument, or the scratch directory could not be created. |

**BLIND is a per-assertion verdict, not a separate exit code.** The gate prints `CN-VERDICT` / `CN-SUMMARY`
lines and exits 0 **only** when nothing FAILed *or was BLIND* — so a BLIND assertion also lands you at exit 1.
That means exit 1 alone cannot tell you "wrong" from "could not see"; read the `CN-VERDICT` lines. A1 in
particular emits a `cn_blind` verdict when the gap-row query returns 0 rows *through the same grep and flags* it
uses for the real query — the control-needle discipline of §11.4.201(7)(b): an instrument that cannot see says
NOTHING, so any count it reports is meaningless.

## Edge cases
- **`--gaps` / `--sweep` are the isolation seams** — point them at sandboxed copies to exercise the gate
  without touching the real tree (§11.4.84).
- **Exactly four gaps, not "at least four".** A1 asserts a count, so adding a fifth uncovered gap without
  updating the expectation fails the gate. That is intentional: a silently growing gap table stops being a
  record.
- **A missing sweep result refuses, it does not skip.** The A5 refusal names the absent path so the operator
  knows exactly what to produce.
- **`AMBIGUOUS` and `UNVERIFIED` are refused identically here**, but for different reasons — A2's entry was
  never confirmed to exist, A3's was confirmed to be a different project under the same name
  (§11.4.270(B)).
- **Honest scope (§11.4.6).** A PASS proves the seam's decision logic on the fixture matrix plus the real
  register. It does not prove an admitted dependency *works* — behaviour stays §11.4.244 contract-testing
  territory.

## Internal behaviour
Parses args, creates `$TMP` via `mktemp -d` (exit 2 on failure), reads the gap table through the E6 reader, and
runs A0–A6 in order. Each assertion prints a `CN-VERDICT` line naming its id and class; A1 emits `cn_blind` when
its own row query returns zero. The `CN-SUMMARY` line totals `PASS= / FAIL= / BLIND= / SKIP=`, and the exit is 0
only when FAIL and BLIND are both zero. All fixtures live inside `$TMP`.

## Related scripts
- `scripts/gates/cm_dependency_register_verdicts.sh` — the register/existence side (FR-013, FR-015); together
  with this gate it covers §11.4.270's whole adoption rule.
- `scripts/gates/cm_dependency_adoption_admitted_mutation_test.sh` — the paired §1.1 mutation test.
- `scripts/gates/lib_claim_ledger.sh` — the shared golden-good/golden-bad fixture engine these T23x gates use.

## Last verified
2026-12-04 — assertion ids, the CN-VERDICT/CN-SUMMARY contract, flags and exit behaviour read from
`scripts/gates/cm_dependency_adoption_admitted.sh` (159 lines) in this worktree.

Round 3 note (2026-12-21): the DAA-A7 PASS text and the header `Deps` line now say what the gate does (it judges a result produced by the bash sweep, its own run or the `--sweep` result it is given). The A7 mutation pair is owed as `CON-PENDING-MAINFIX-R3-1` (see `docs/findings/mainfix_review_followups_2026-12-21.md`).
