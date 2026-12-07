# cm_first_refusal_observed_mutation_test.sh — the §1.1 proof that FR-022's first-refusal mechanism can refuse, by meaning and not by accident

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:50:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Honest boundary (§11.4.6, stated by the script itself)](#honest-boundary-1146-stated-by-the-script-itself)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_first_refusal_observed.sh`, the FR-022 first-refusal gate. That gate
answers a different question from "is the gate implemented": **has it ever actually refused?** A
gate whose PASS is registered but which nobody has watched fail is indistinguishable from one that
cannot fail (§11.4.115(F)), so the registry row must cite a recorded refusal.

Two cases, and the second is the reason this guide exists.

**CASE 1 — the named mutation (DATA).** Blank the evidence path on a **seeded** row; the newly
bound gate's PASS must stop counting, with reason `EVIDENCE-EMPTY`.

**CASE 2 — the sentinel check is load-bearing (CODE).** This case was *measured*, not designed: a
merely blank field cannot isolate the emptiness check, because a blank field also fails the
path-resolution check downstream, so stripping one check still refuses via the other. The test was
corrected rather than weakened to accept that ambiguity. So CASE 2 uses the
`PENDING-FIRST-REFUSAL` sentinel against a fixture in which a **real, non-empty file of that very
name exists**:

| Gate state | Verdict |
| --- | --- |
| intact | REFUSE (`EVIDENCE-EMPTY`) — the sentinel is rejected by **meaning** |
| sentinel check stripped | ACCEPT — the resolving non-empty file sails straight through |

That is a true flip-to-accept isolating exactly the sentinel check.

**NEGATIVE CONTROL (§11.4.201(1)).** The un-mutated row citing real, resolving, non-empty RED
evidence MUST let the PASS count — the mechanism may not block every gate indiscriminately.

## Prerequisites

`bash`, `git`-free: the test md5sums the tracked registry and the tracked gate **before and
after**, and FAILS if either byte changed. Every mutation runs against an out-of-repo copy under
`mktemp -d`, so the tracked files are never written (§11.4.84 quiescence).

## Usage examples

```bash
bash scripts/gates/cm_first_refusal_observed_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | all cases correct |
| `1` | a case wrong |
| `2` | BLIND — a missing prerequisite |

House convention including `2`. The pre-mutation verdict is captured first and printed as
`MUTATION-FAIL: PRE-mutation baseline DID NOT accept` if the flip would prove nothing.

## What a FAIL means, and the top three causes

1. **CASE 1 passed** — a blanked evidence path still counts. The first-refusal registry accepts
   any row at all, so "observed refusing" is a claim, not a record.
2. **CASE 2 accepted** — the sentinel is being rejected by the accident that no such file exists
   rather than by its meaning, which the fixture deliberately defeats. The check is then untested.
3. **The negative control refused** — the mechanism blocks healthy gates. That is a §11.4.201(1)
   FAIL-bluff and it will get the registry deleted rather than fixed.

## Honest boundary (§11.4.6, stated by the script itself)

The fixture evidence file is a **fixture** standing in for a recorded RED run. This test proves the
gate's **registry contract** — a resolving non-empty path accepts, a blanked one refuses. It does
**not** assert the authenticity of any real evidence file; authenticity belongs to the task that
runs a real mutation and records the row.

## Related scripts

- `scripts/gates/cm_first_refusal_observed.sh` — the gate; `scripts/gates/gate_first_refusal.tsv` — the registry.
- `scripts/gates/cm_mechanism_observed_refusing_mutation_test.sh` — the sibling "observed refusing" sweep.
- `Constitution.md` §1.1, §11.4.115(F), §11.4.201(1), §11.4.84.

## Last verified

2026-12-05T03:50:00Z — read directly from `scripts/gates/cm_first_refusal_observed_mutation_test.sh`
(lines 1–50). Not executed here.
