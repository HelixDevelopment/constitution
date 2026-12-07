# cm_unreferenced_gate_bound_or_retired_mutation_test.sh — the §1.1 proof that a retirement CITATION is what stops delete-names-to-lower-the-count

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:17:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_unreferenced_gate_bound_or_retired.sh`
(`CM-UNREFERENCED-GATE-BOUND-OR-RETIRED`). The gate asserts every gate named in the corpus is either bound
to a seam or **retired with a checked citation**.

| Case | Mutation | Clean | Mutated |
| --- | --- | --- | --- |
| `NEG` | a fixture set in which every gate is bound or cited-retired | — | MUST pass |
| `M1` | strip the retirement **citation** from a removals row | ALLOW | REFUSE, naming the citation |
| `M2` | add a fixture gate carrying neither a wiring record nor a retirement record | ALLOW | REFUSE, **naming it** |
| `M3` | SOURCE mutation on an out-of-repo copy: neutralise the citation **validation**, so any row counts as retired | — | `M1`'s fixture must **stop** refusing |

`M1` is the anti-gaming clause: without a checked citation, "retire the name" becomes a way to lower the
unimplemented count without doing the work — the delete-names-to-lower-the-count channel §11.4.227(A)
exists to close.

`M3` is the anti-tautology proof, and it is the same shape `cm_rule_binds_to_seam_mutation_test.sh`
documents as `F-002-02`: it shows `M1`'s flip is produced **by the citation check itself**, not by a
neighbouring assertion that happens to fire on the same fixture.

`NEG` is the control that keeps the suite honest: without it, a sweep that refused unconditionally would
score full marks on `M1` and `M2`.

## Prerequisites

POSIX `sh` (shebang `#!/bin/sh`), the gate, and its removals registry. Nothing in the repository is
mutated: data mutations land in a `mktemp` dir, and the source mutation is applied to a **copy placed
outside** the repository. The real gate is checksummed before and after and the equality asserted
(§11.4.84).

## Usage examples

```bash
sh scripts/gates/cm_unreferenced_gate_bound_or_retired_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every mutation flipped its NAMED assertion and the negative control passed |
| `1` | a case failed |
| `-` | **no environment/BLIND code** |

The last lines are `cm_unreferenced_gate_bound_or_retired_mutation_test.sh: pass=<n> fail=<n>` then
`[ "$fail" -eq 0 ] || exit 1`.

## What a FAIL means, and the top three causes

1. **`M1` passed** — an uncited retirement is accepted, so a name can be deleted from the corpus without
   evidence. That lowers the unimplemented count while doing none of the work.
2. **`M3` did not stop `M1` from refusing** — the citation check is not what refuses; a neighbouring
   assertion is. The pair is then proving the wrong mechanism (the `F-002-02` failure mode).
3. **`NEG` failed** — a fully bound/cited fixture is refused. That blocks a compliant tree and is a
   §11.4.201(1) FAIL-bluff.

## Related scripts

- `scripts/gates/cm_unreferenced_gate_bound_or_retired.sh` — the gate; `scripts/gates/gate_ledger_removals.tsv` — the removals registry it validates.
- `scripts/gates/cm_rule_binds_to_seam_mutation_test.sh`, `cm_gate_ledger_ratchet_mutation_test.sh` — the sibling ledger/seam sweeps.
- `Constitution.md` §1.1, §11.4.227(A), §11.4.120, §11.4.201(1).

## Last verified

2026-12-05T05:17:00Z — read directly from
`scripts/gates/cm_unreferenced_gate_bound_or_retired_mutation_test.sh` (lines 1–34 and the tail). Not executed here.
