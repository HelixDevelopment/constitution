# cm_gate_env_reads_allowlisted_mutation_test.sh — the §1.1 proof that `CM-GATE-ENV-READS-ALLOWLISTED` can actually refuse

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:13:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [How this pairs with the gate under test](#how-this-pairs-with-the-gate-under-test)
- [Control-needle aspect (§11.4.201(7)(b))](#control-needle-aspect-1142017b)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_gate_env_reads_allowlisted.sh`. That gate asserts that every
environment variable a gate script reads is either *guarded* (read through the test-mode
override in `scripts/lib/gate_env_override.sh`) or *named in* the allowlist
(`config/gate_env_allowlist.tsv`). The defect class it closes is an ambient operator
variable silently deciding a gate verdict — the same shape as `AGENT_TYPE_LABEL_AGENTS_DIR`
or `HP` leaking into a fixture run.

This test proves the gate is not decoration in **both** directions:

- a golden-good fixture root must PASS — an allowlisted read and a guarded read must NOT fire
  it (§11.4.201(1) false-positive guard);
- seven distinct discriminator classes must FAIL or go BLIND for the right reason, **and the
  FAIL output must name the expected reason code**, so a gate that reddens for an unrelated
  reason cannot satisfy this test.

It also mutates the *census instrument* (`scripts/gates/lib/gate_env_census.py`), not only the
gate. That matters more than it looks: this gate is a scan, and a scan whose instrument has
gone blind reports "clean". Mutants `M7`–`M12` exist precisely to make the instrument's
blindness observable.

## Prerequisites

`bash`, `python3`, `jq`, `mktemp`. Fixtures under
`scripts/gates/fixtures/gate_env_census/{needle,golden_good,golden_bad}`. The census
instrument `scripts/gates/lib/gate_env_census.py` and the gate itself must both be readable —
an absent one is an environment error, not a pass.

## Usage examples

```bash
# the whole §1.1 proof
bash scripts/gates/cm_gate_env_reads_allowlisted_mutation_test.sh

# the gate on its own, against the real tree
bash scripts/gates/cm_gate_env_reads_allowlisted.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every mutant was killed and every discriminator behaved as required |
| `1` | at least one mutant SURVIVED — the gate (or its census instrument) is decoration |
| `2` | environment error: gate, census or fixture tree missing; `mktemp` failed |

This matches the house `0/1/2` convention. Note the deliberate asymmetry inside the run: the
census region-owner mutants (`R1`, `R2`, `R3`) are killed only by **rc 1**, because their
unmutated baselines legitimately exit **3** (only the tracked `CON-047` KNOWN-FAIL cases
outstanding). An unmutated baseline is run first for exactly this reason; treating a `3` as a
kill would score an already-red baseline as a successful mutation.

## What a FAIL means, and the top three causes

1. **`M1`/`M2`/`M3` survive** — the gate stopped enforcing coverage (uncovered reads
   ignored), staleness (stale allowlist rows ignored), or its own control needle. Fix the
   gate, not the test: the allowlist is a census, and a census that tolerates an uncovered
   read is the exact bluff §11.4.201(6) forbids.
2. **`M7` survives** — the census instrument stopped reporting plain ambient reads. This is
   the dangerous one: the gate would keep passing while the *instrument* was blind. The
   positive control needle in the output is what catches it.
3. **A discriminator FAILs with the wrong reason code** (e.g. `BLIND` where `FAIL 1` was
   expected). The gate is refusing, but for the wrong cause — the seeded fixture and the
   assertion have drifted apart. Read the last gate output the test prints.

## How this pairs with the gate under test

`scripts/gates/cm_gate_env_reads_allowlisted.sh` carries the invariant; this script carries
the proof. Neither is meaningful alone: the gate's PASS on the real tree is exactly the claim
that needs a mutation behind it (§11.4.115(F) — a gate never observed FAILing on the
genuinely-broken artifact is unvalidated instrumentation).

Out-of-gate mutants `F1` and `F4` reach *outside* this gate on purpose: `F1` re-trusts the
ambient `XR_SELF_PATH` in `scripts/gates/lib/execution_record.sh` (the `tests/gates/` dash
test must fail), and `F4` removes the BLIND branch from `cm_jev_detection.sh` (the llmctl-absent
test must then fail). They are the evidence that the shared libraries around this gate are
load-bearing too.

## Control-needle aspect (§11.4.201(7)(b))

Three of the discriminators are needle checks, not content checks: a **blind needle** (one
census form removed), a **needle negative hit**, and a **zero-read tree** must all report
`BLIND 2` rather than `PASS`. A zero-read census and a clean census are indistinguishable
without them — the exact false-null the repo has been bitten by.

## Related scripts

- `scripts/gates/cm_gate_env_reads_allowlisted.sh` — the gate.
- `scripts/gates/lib/gate_env_census.py` — the census instrument this test also mutates.
- `scripts/lib/gate_env_override.sh` — the guarded-read mechanism the gate recognises.
- `config/gate_env_allowlist.tsv` — the checked-in allowlist.
- `Constitution.md` §1.1, §11.4.201(1)(6)(7)(b), §11.4.115(F).

## Last verified

2026-12-05T03:13:00Z — script header, discriminator list and exit-code contract read directly
from `scripts/gates/cm_gate_env_reads_allowlisted_mutation_test.sh` (lines 1–45, 158–200).
Not executed in this session; the guide records the contract, not a run result.
