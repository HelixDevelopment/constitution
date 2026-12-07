# cm_zero_findings_monotone_ratchet_mutation_test.sh — the §1.1 proof that the invariant is `<=`, not `<`

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-05 |
| Last modified | 2026-12-06T19:15:43Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [The two classes of sub-case — and why both are required](#the-two-classes-of-sub-case-and-why-both-are-required)
  - [The sub-cases](#the-sub-cases)
  - [Proving the condition-class cases are load-bearing](#proving-the-condition-class-cases-are-load-bearing)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Exit codes](#exit-codes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_zero_findings_monotone_ratchet.sh`
(`CM-ZERO-FINDINGS-MONOTONE-RATCHET`, §11.4.261(C)). The gate holds each finding class's live count against
its recorded ratchet ceiling — MEASURED FROM THE TREE by default (`--live` is the default; `--from-ledger` is
the opt-out fast path).

### The two classes of sub-case — and why both are required

A mutation test proves a gate is falsifiable **with respect to its inputs**. It cannot prove those inputs are
the right ones. Mutate the ARTEFACT the gate reads (the ledger) and gate + mutation test change together, so
every case passes while the gate still cannot tell a clean tree from a stale ledger — §11.4.249's third
collapse, gate = verifier. Measured 2026-12-06: the ledger said 1311, exactly its ceiling, PASS by
construction, while the tree carried 1899. Analysis: `docs/research/root_cause_mistake_pattern.md` §3.2.

So the suite carries both:

- **ARTEFACT-class** (`T1`–`T14`, `L1`–`L2`) — mutates the ledger, the ratchet snapshot, the class-kind
  registry, or (L1/L2) replaces the measurement INSTRUMENT with a stub. These prove the COMPARISON logic.
- **CONDITION-class** (`C1`–`C6`) — mutates the TREE (plants a real finding) and leaves the checked-in ledger
  UNTOUCHED. These prove the gate MEASURES the thing it is about. The sweep in that scratch tree is a byte
  copy of this repository's REAL sweep, never a stub.

### The sub-cases

| Case | Mutation | Expected reason |
| --- | --- | --- |
| `T1` | golden-GOOD: every class strictly under its ceiling | PASS |
| `T2` | findings added so one class **exceeds** its ceiling | `RATCHET_EXCEEDED` |
| `T3` | restore | PASS |
| `T4` | a finding of a class with **no** ratchet-snapshot entry at all | `UNRATCHETED_CLASS_PRESENT` (implicit ceiling `0`) |
| `T5` | restore | PASS |
| `T6` | the ratchet-snapshot file **deleted entirely** | `RATCHET_SNAPSHOT_MISSING` — a hard **FAIL**, never BLIND |
| `T7` | restore | PASS |
| `T8` | a class's live count set **exactly equal** to its ceiling | **PASS** |
| `T9` | restore | PASS |
| `T10` | the snapshot ceilings the **retired** bare `TOTAL` key | `LEGACY_TOTAL_KEY_AMBIGUOUS` |
| `T11` | register rows (`gap`) breach `UNIMPLEMENTED_GATE_DEBT` only | `RATCHET_EXCEEDED` on the **debt metric**, `CODE_TOTAL` untouched |
| `T12` | the **same** register rows within the debt ceiling, code ceiling `0` | **PASS** (false-positive guard) |
| `T13` | code rows breach `CODE_TOTAL`, debt ceiling has headroom | `RATCHET_EXCEEDED` on the **code metric** |
| `T14` | the class-kind registry **deleted** | `CLASS_KINDS_MISSING` — never a silently merged single total |
| `L1` | a stub sweep is planted; the gate must INVOKE it and report `mode=live-tree` | invocation only — no verdict oracle |
| `L2` | the stub sweep emits above the ceiling while the ledger stays green | `RATCHET_EXCEEDED` from the live path |
| `C1` | a clean REAL tree (this repo's copied sweep) + a green stale ledger | **PASS** with `mode=live-tree` (the baseline that makes `C2` non-vacuous) |
| `C2a` | the REAL sweep run directly over the tree with one planted `SHORTCOMING:` file | the sweep's own ledger names `src/planted_shortcoming.sh` |
| `C2b` | the same planted finding, gate run in default (live) mode, ledger untouched | `RATCHET_EXCEEDED` `class='shortcoming'` — from the TREE alone |
| `C2c` | the same tree read through `--from-ledger` (the untouched ledger) | **PASS** — proof the artefact did not move |
| `C3` | restore: planted finding removed | **PASS** |
| `C4` | per-class headroom `5`, `CODE_TOTAL` `0`, one planted real finding | `RATCHET_EXCEEDED` on `CODE_TOTAL` only (**the metric sum also reads the tree**) |
| `C5` | a `scripts/*.sh` planted with no nounset option, absent from the snapshot | `UNRATCHETED_CLASS_PRESENT` `class='weak_spot'` |
| `C6a` | the ledger claims 3 shortcomings (stale RED) while the tree is clean | **PASS** — a stale artefact cannot manufacture a failure |
| `C6b` | the same stale RED ledger read directly via `--from-ledger` | **FAIL** — so `C6a`'s PASS is the tree read, not a blind gate |

Four of these are the reason the file exists:

- **`T8` — the boundary.** The invariant is `live <= ceiling`, not `<`. A gate that refused on exact equality
  would block a project sitting precisely at its ratified debt level, which is a §11.4.201(1) FAIL-bluff and
  the single most likely way this gate gets switched off.
- **`T6` — missing snapshot is a FAIL, not BLIND.** A deleted ratchet file must fail loudly: an absent
  ceiling reads as "unbounded" to a naive implementation, and unbounded debt is exactly what the ratchet
  prevents.
- **`C2` — the condition mutation.** The gate's only route to a verdict change is READING THE TREE: the
  ledger is byte-identical before and after, and `C2c` proves it still passes when read directly.
- **`C6` — the reverse direction.** A stale RED ledger must not fail a clean tree either; a gate that read
  the ledger would fail `C6a` and pass the artefact anyway.

`T4` is the implicit-ceiling rule: a class that appears for the first time has a ceiling of `0`, so the first
finding of a new class is a violation until the snapshot is deliberately extended — `C5` proves the same rule
fires from a real tree finding rather than a fabricated ledger row.

`T11`–`T13` are the **separation** proof for the two metrics (`CODE_TOTAL` vs `UNIMPLEMENTED_GATE_DEBT`,
measured 2026-12-06: 585 of the 1885 rows the sweep emitted were promise-list rows, not code findings). Their shape
is deliberately symmetric — the same promise-list debt must fail the DEBT metric and pass the CODE metric, and code
debt must do the reverse — so a regression that folds the two back into one number cannot hide. `C4` extends the
separation proof to the TREE side: the code metric is derived from the live census, not from the ledger.

### Proving the condition-class cases are load-bearing

The suite accepts `GATE_UNDER_TEST=<path>`; point it at a copy of the gate whose live-tree read is removed
(`live=0` forced at the top AND `--live` made a no-op) and the condition-class cases MUST fail. Measured
2026-12-06 on exactly that copy:

| Case | Verdict on the condition-read-removed copy | Why |
| --- | --- | --- |
| `C1`, `L1`, `L2` | FAIL | the gate no longer reports `mode=live-tree` |
| `C2b`, `C4`, `C5` | FAIL | a planted tree finding is no longer noticed |
| `C6a` | FAIL | the stale RED ledger now decides the verdict |
| `C2a`, `C2c`, `C3`, `C6b` | PASS | correctly independent of the tree read (detector, artefact control, restore) |

A condition-class case that still passes against that copy would be a fake case; none does.

## Prerequisites

`bash`, `mktemp -d`, the gate, its ratchet snapshot file, and the repository's REAL sweep
(`scripts/audit/zero_findings_sweep.sh`) for the `C`-section. The sweep is missing → the condition-class
section FAILS loudly rather than skipping (a stand-in instrument proves nothing, §11.4.289).

## Usage examples

```bash
bash scripts/gates/cm_zero_findings_monotone_ratchet_mutation_test.sh

# prove the condition-class cases are load-bearing: point the suite at a copy of
# the gate whose live-tree read has been removed -> C1/C2b/C4/C5/C6a MUST fail
GATE_UNDER_TEST=/tmp/gate_no_tree_read.sh bash scripts/gates/cm_zero_findings_monotone_ratchet_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every sub-case behaved as required (`MUTATION-TEST-SUMMARY: pass=27 fail=0`) |
| `1` | at least one sub-case did not |
| `-` | **no environment/BLIND code** |

The summary line is DERIVED (`pass=$((notes - fail_count))`), never hand-maintained: a hand-typed count is the
same defect as a hand-typed badge (§11.4.259).

## What a FAIL means, and the top three causes

1. **`T8` failed** — exact equality is refused. The boundary is `<` where it should be `<=`, and every project
   at its accepted debt level is blocked.
2. **`T6` passed** — a missing ratchet snapshot is accepted, so the ceilings vanish and the ratchet is
   unenforced while reading green.
3. **`C2b`, `C4`, `C5` or `C6a` failed** — the gate has stopped measuring the TREE. Either the live-tree path
   regressed to reading the checked-in ledger (the 2026-12-06 defect) or the sweep no longer sees planted
   findings. This is the most dangerous failure in the file: every artefact-class case can still pass while
   the gate reports a proxy as the condition.

## Exit codes

`0` — all sub-cases behaved. `1` — at least one did not. The suite's tail prints a derived
`MUTATION-TEST-SUMMARY: pass=<n> fail=<n>` for the full-suite runner to parse (27 sub-cases at the time of
writing: 16 artefact-class comparison + 2 instrument-substitution + 9 condition-class).

## Related scripts

- `scripts/gates/cm_zero_findings_monotone_ratchet.sh` — the gate.
- `scripts/audit/zero_findings_sweep.sh` — the REAL instrument the `C`-section plants findings for.
- `docs/findings/zero_findings_class_kinds.tsv` — the class-kind registry the separation depends on.
- `scripts/gates/cm_zero_findings_audit_sweep_mutation_test.sh`, `cm_every_finding_closed_or_tracked_mutation_test.sh` — the rest of the §11.4.261 family.
- `scripts/gates/cm_script_docs_ratchet_mutation_test.sh`, `cm_python_lint_ratchet_mutation_test.sh`, `cm_unchecked_throwing_call_ratchet_mutation_test.sh`, `cm_gate_ledger_ratchet_mutation_test.sh` — the other monotone-decreasing ratchets. The census members plant real tree violations already (verified 2026-12-06), which is why this suite's `C`-section mirrors them.
- `docs/research/root_cause_mistake_pattern.md` §3.2 — why the artefact-class cases alone were insufficient.
- `Constitution.md` §11.4.261(C), §11.4.226, §11.4.135, §11.4.201(1), §11.4.249.

## Last verified

2026-12-06 — executed: `bash scripts/gates/cm_zero_findings_monotone_ratchet_mutation_test.sh` →
`MUTATION-TEST: ALL SUB-CASES PASSED`, `MUTATION-TEST-SUMMARY: pass=27 fail=0` (`C1`–`C6` condition-class
included). Also executed against a copy of the gate with the live-tree read removed
(`GATE_UNDER_TEST=...`): `C2b`, `C4`, `C5`, `C6a`, `C1`, `L1`, `L2` FAILED — the condition-class cases are
load-bearing, not decoration.
