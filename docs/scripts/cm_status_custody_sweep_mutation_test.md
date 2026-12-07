# cm_status_custody_sweep_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T10:48:16Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
  - [Exit codes](#exit-codes)
- [Related scripts](#related-scripts)

## Overview

The **§1.1 paired mutation** for `CM-STATUS-CUSTODY-SWEEP`. §1.1 forbids a gate
without a paired mutation: a gate that cannot be made to FAIL is not evidence of
anything, so this test exists to prove the sweep gate is load-bearing rather
than decorative.

The gate under test has two distinct behaviours, and this test mutates **both**:

1. **Brownfield ratchet** — the pre-existing done-claiming items are accepted as
   a frozen baseline, so adopting the rule does not block the project.
2. **New-work refusal** — an item whose done-claim appears *after* the ratchet
   snapshot, carrying no custody chain, MUST fail the gate.

Mutating (1) by emptying the ratchet must flip the gate to FAIL on the real tree.
Mutating (2) by allowing a new uncustodied item must flip it to FAIL as well. If
either mutation leaves the gate green, the gate is decoration and this test says
so.

## Prerequisites

- `bash`, `python3`.
- The gate under test (`scripts/gates/cm_status_custody_sweep.sh`) and the engine
  it wraps (`scripts/custody/custody_sweep.py`).

## Usage examples

```bash
# The whole pair — every case must pass
bash scripts/gates/cm_status_custody_sweep_mutation_test.sh

# Run it as the pre-build gate would, and read the verdict
bash scripts/gates/cm_status_custody_sweep_mutation_test.sh; echo "rc=$?"
```

## Edge cases

- **A mutation that leaves the gate green** → that case FAILs; the mutation was
  not killed and the gate is unvalidated instrumentation (§11.4.115(F)).
- **The gate cannot run at all** (missing engine or `python3`) → the case FAILs
  rather than being skipped: an unrunnable gate cannot be proven load-bearing.
- **No fixtures are needed** — everything is built in a `mktemp` sandbox, so the
  test is safe on a bare checkout and needs no consumer data.
- The test never reassigns `HOME` and never writes outside its sandbox
  (§11.4.287).

## Internal behaviour

1. Create a `mktemp -d` sandbox and register its removal on exit.
2. For the **ratchet** behaviour: build a fixture store in which the ratchet is
   emptied, run the gate against it, and assert the gate's verdict becomes FAIL.
3. For the **new-work refusal** behaviour: build a fixture store containing a
   post-snapshot item with no custody chain, run the gate, and assert FAIL.
4. Print one `PASS <case>` / `FAIL <case>` line per case, then a summary line.

### Exit codes

| Code | Meaning |
| --- | --- |
| 0 | every case passed — both mutations were killed |
| 1 | at least one case failed |

## Related scripts

- `scripts/gates/cm_status_custody_sweep.sh` — the gate under test.
- `scripts/gates/cm_status_custody_sweep.py` / `scripts/custody/custody_sweep.py` — the engine.
- `docs/scripts/cm_status_custody_sweep.md` — the gate's own guide.
- `docs/scripts/custody_sweep.md`, `docs/scripts/record_custody_pairs.md` — the harness that writes real chains.

Cross-references: §1.1 (mutation-paired gates), §11.4.146(D3) (Seam B custody
sweep), §11.4.226 (evidence class at closure), §11.4.115(F), §11.4.18.
