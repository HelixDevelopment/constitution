# custody_sweep_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-05 |
| Last modified | 2026-12-06T18:44:24Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
  - [Exit codes](#exit-codes)
- [Proven genuine — measured, not asserted](#proven-genuine-measured-not-asserted)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The **§1.1 paired-mutation meta-test** for **CM-STATUS-CUSTODY-SWEEP**
(§11.4.146(D3) Seam B).

`§11.4.146(D3)(5)` states exactly what the first artifact of this seam must be:

> the executable sweep + its golden-bad meta-fixture (a temporary SSoT overlay
> holding a terminal item with NO custody chain; the meta-test **RUNS** the sweep
> against it and requires FAIL — grep-only meta-assertions forbidden per
> §11.4.201/§11.4.107(10) — and ALSO asserts the sweep is **WIRED**: de-wiring
> its invocation from the pre-build runner flips the meta-test RED.

This file is that meta-test. It builds disposable SSoT and custody stores and
**runs the real sweep against them**. It never greps the sweep's source, and it
never mutates the repository's own tree.

## Prerequisites

- `bash`, `python3`, `sqlite3`, `git`, `awk`.

## Usage examples

```bash
bash scripts/custody/custody_sweep_mutation_test.sh
# -> META RESULT: pass=38 fail=0
# -> META: ALL DISCRIMINATORS BEHAVED (§1.1 pair satisfied)
```

## Edge cases

The fixtures exercise every discriminator the gate claims:

| Fixture | Expected |
| --- | --- |
| `GOLDEN-BAD` | `FAIL` — a done item with no chain, not ratcheted |
| `GOLDEN-GOOD` | `PASS` — a complete runtime-class chain |
| `NEG-CTRL-TASK-SOURCE` | `PASS` — a `Task` on source-class evidence (the §11.4.226(1) false-refusal guard) |
| `NEG-CTRL-FLOOR-EXCEEDED` | `PASS` — a `Task` on runtime evidence, above its floor |
| `NEG-CTRL-RATCHETED` | `PASS` + a `RATCHETED` info line, and `complete=0` |
| `RATCHET-GROWTH` | `FAIL` + the `RATCHET-GROWTH` policy finding |
| `EXITED-RE-ENTRY` | `FAIL` even though the item is also ratcheted |
| `RATCHET-WIDENED` | `FAIL` — a snapshot row absent from the `HEAD` blob |
| `L3-GUARD-PATH-ABSENT` / `L3-GUARD-NOT-EXECUTABLE` | `FAIL` |
| `L4-SAME-FINGERPRINT` | `FAIL` — GREEN on RED's fingerprint (fix never deployed) |
| `L4-RED-EXIT-ZERO` | `FAIL` — a RED that never reproduced anything |
| `L4-GREEN-ITERATIONS-BELOW-FLOOR` | `FAIL` |
| `L5-CLASS-BELOW-FLOOR` | `FAIL` — a `Bug` closed on source-class evidence |
| `L5-EVIDENCE-FILE-MISSING` | `FAIL` — the chain is complete but the evidence is gone |
| `BLIND-EMPTY-SSOT` / `BLIND-NO-CUSTODY-DB` / `BLIND-NO-RATCHET` / `BLIND-BAD-FLOOR` / `BLIND-MISSING-KEY` | `BLIND`, exit 2 |
| `SKIP-NO-CONFIG` | `SKIP`, exit 3 |
| `WRITE-BASELINE-GROW` | `FAIL` — the ratchet may only shrink |
| `WRITE-BASELINE-SHRINK` | `PASS` and the snapshot actually shrinks to 0 rows |
| `EVK-GOLDEN-GOOD` | `PASS` + `complete=0 evidence_only=1` + an `EVIDENCE-ONLY` info line — a `Task` closed on evidence, never counted as `complete` |
| `EVK-DODGE-BUG` / `EVK-DODGE-FEATURE` | `FAIL` + `EVK-KIND-REFUSED` — a **perfect** evidence-only record on a `Bug`/`Feature` |
| `EVK-DODGE-GUARDED` | `FAIL` + `EVK-KIND-REFUSED` — a `Task` that holds a guard row |
| `EVK-EVIDENCE-MISSING` / `EVK-EVIDENCE-CHANGED` | `FAIL` — the closure's artifact is gone, or no longer hashes to the recorded digest |
| `EVK-SUBJECT-EXEC` | `FAIL` — a declared subject path with an executable-class extension |
| `EVK-SUBJECT-HIDDEN` | `FAIL` — the commit touched a script the record omits, caught by re-reading the commit |
| `EVK-COMMIT-ABSENT` / `EVK-COMMIT-NO-ID` | `FAIL` — the change record does not resolve, or does not name the item id |
| `EVK-DODGE-MISTYPED-TYPE` | `FAIL` + `EVK-KIND-REFUSED` — a `Bug`/`Feature` whose Type cell is misspelt (`bug`, ` bug`, `Bug `, `BUG`, `Feature `): an unclassified Type gets the conservative default, never the cheapest closure shape |
| `EVK-DODGE-EMPTY-TYPE` | `FAIL` — an empty Type cell is unclassified, so `evidence-only` is refused |
| `EVK-DODGE-FLOOR-ABOVE-SOURCE` | `FAIL` — the consumer's own `evidence_floor.Task = artifact` withdraws the evidence-only shape (the DATA lever) |
| `EVK-EVIDENCE-DEGENERATE-EMPTY` / `-LABEL` / `-BLANK` | `FAIL` — a 0-byte artifact, the literal `n/a`, and a whitespace-only artifact all digest-match and used to pass; a label is not evidence |
| `EVK-COMMIT-DANGLING` | `FAIL` — a commit contained by no ref was never delivered, so it is not a change record |
| `EVK-COMMIT-OTHER-BRANCH` | `PASS` — golden-FALSE: a commit held only on another branch is contained by a ref and is **not** a false refusal |
| `EVK-SUBJECT-CI-WORKFLOW` / `EVK-SUBJECT-HOOK-FILE` | `FAIL` — a CI workflow or hook wiring is an execution surface whatever its extension |
| `EVK-SUBJECT-DATA-YAML` | `PASS` — golden-FALSE: a genuine data `.yml` under `docs/` is still non-executable, so the rule is not a blanket refusal |
| `EVK-NO-REASON-SET` | `BLIND`, exit 2 — a live closure with the closed reason set undeclared fails closed |
| `EVK-SCHEMA-CHECK` | the schema itself refuses an out-of-set `closure_kind`, a sub-floor justification, a non-hex digest and an empty `commit_ref` |
| `EVK-MUTANT-BUG` / `EVK-MUTANT-GUARDED` | the **same two dodge fixtures** against a copy of the engine with the derivation **disabled** → `PASS` |
| `EVK-MUTANT-DEGENERATE` / `EVK-MUTANT-LABEL-EVIDENCE` | the degenerate-evidence fixtures against a copy with the degeneracy check **disabled** → `PASS` |
| `EVK-MUTANT-DANGLING` | the dangling-commit fixture against a copy with the ref-containment check **disabled** → `PASS` |
| `EVK-MUTANT-CI-WORKFLOW` | the workflow fixture against a copy with the execution-surface classification **disabled** → `PASS` |
| `WIRING` | the sweep is a declared row of `config/constitution_rules_sweep.tsv` |
| `WIRING-DEWIRE` | removing that row from a **copy** flips the predicate to "unwired" |
| `REAL-TREE` | the sweep `PASS`es against this repository's own config |

Two design points worth calling out:

- **`WIRING-DEWIRE` exists because a wiring check that can only ever return
  "wired" is the grep-only meta-assertion §11.4.146(D3)(5) forbids.** The
  predicate is run against a de-wired copy so it is proven able to say *unwired*.
- **`REAL-TREE` exists because a gate red on its own repository is not
  shippable.** It asserts the live tree passes, without pinning exact counts
  (those change as items earn custody).
- **`EVK-MUTANT-*` are the §1.1 pairs for each closed hole.** A fixture proving
  "a `Bug` cannot use the evidence-only path" only proves the *fixture* fails,
  not that the derivation caused it. So the meta-test also loads a copy of the
  engine with ONE check neutralised (`derive_admissible_kind`, the degeneracy
  check, the ref-containment check, or the execution-surface classification),
  re-runs the corresponding fixture, and requires it to `PASS`. If a refusal
  survives its own check being removed, that check was never what killed the
  dodge — which is exactly the adversarial round of 2026-12-06's finding on the
  four holes these pairs now pin.
- **Each closure fixture varies exactly ONE thing** against the passing baseline
  of `EVK-GOLDEN-GOOD`, so a failure names its own cause. The
  `git_touch_commit` helper adds paths **scoped**, so a fixture file created
  later cannot leak into the fixture's commit and silently widen its path set
  (measured: with an unscoped `git add -A` the `EVK-MUTANT-GUARDED` case failed
  for that unrelated reason instead of exercising the derivation).

## Internal behaviour

1. Build a `mktemp` fixture tree; each case gets its own SSoT, custody store and
   evidence directory.
2. For `RATCHET-WIDENED`, create a throwaway git repository inside the fixture,
   commit the snapshot, then widen it uncommitted.
3. Run the **real** sweep (`python3 custody_sweep.py`) against each fixture with
   `--root <fixture>`.
4. Assert both the exact exit code **and** the `VERDICT:` line, plus any
   case-specific `CUSTODY-FINDING` / `CUSTODY:` line, so a `SKIP` can never be
   read as a `PASS` and a `BLIND` can never be read as either.
5. Trap-clean the fixture tree; never write to the repository.

### Exit codes

| Code | Meaning |
| --- | --- |
| 0 | Every fixture produced its exact required exit code and verdict line |
| 1 | A discriminator misbehaved — the §1.1 FAIL |
| 2 | Environment error (sweep/schema missing, no sqlite3/python3/git/awk) |

## Proven genuine — measured, not asserted

The meta-test itself was validated by mutating the gate:

- **Mutant A** (`chain_status` always reports complete — "the gate asserts
  nothing") → **killed**: 20 pass / 18 fail, exit 1.
- **Mutant B** (`growth` always empty — a permissive ratchet) → **initially
  SURVIVED** at 36/36 because the `RATCHET-GROWTH` class was a declared-but-never-
  emitted constant and enforcement came only from the per-link findings. The gate
  was fixed to emit the policy finding from the computed growth set, and two
  assertions were added; the mutant is now **killed** (36 pass / 2 fail).
- **Restored** → 38/38 GREEN.

Mutant B is recorded here rather than quietly fixed: a guard never observed
failing on the genuine defect is unvalidated instrumentation (§11.4.115(F)(3)).

## Related scripts

- `scripts/custody/custody_sweep.py` — the gate under test.
- `scripts/gates/cm_status_custody_sweep.sh` — the wired gate-site wrapper.
- `config/constitution_rules_sweep.tsv` — the §11.4.32 declaration the `WIRING`
  case reads.
- `docs/scripts/custody_sweep.md` — the engine's guide.

## Last verified

2026-12-06 — **64 pass / 2 fail**. The 2 failures are the PRE-EXISTING
`REAL-TREE` pair (the live tracker genuinely holds 36 ratchet-growth items);
they were present identically before the `closure_kind` change (36 pass / 2 fail,
same two). All 28 added `EVK-*` discriminators are GREEN. Mutants A and B killed;
both engine-level derivation mutants killed.
