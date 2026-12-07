# cm_anchor_detects_tail_truncation_mutation_test.sh — the §1.1 proof for `CM-ANCHOR-DETECTS-TAIL-TRUNCATION`, with a REFUSE exit code

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:17:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The two halves are one requirement](#the-two-halves-are-one-requirement)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Anti-bluff on the mutation itself](#anti-bluff-on-the-mutation-itself)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_anchor_detects_tail_truncation.sh` — the gate behind §11.4.268's
anchor record: a hash chain detects a mutated or deleted *middle* entry, but a **tail
truncation** leaves a structurally valid chain, so only a periodic anchor record (head digest
plus entry count) can see it.

The mutation is `M1`: in `pkg/anchor/check.go`, `Check()` returns PASS immediately, so neither
the count direction nor the anchored-prefix re-derivation ever runs. Nothing else is changed and
no string is deleted — the mechanism simply stops deciding.

## The two halves are one requirement

This test is a good template for how a mutation test should be written, and the header says so
explicitly: a gate that turned red for *any* reason would satisfy a naive "the mutation makes it
fail" assertion — including a gate that had started refusing every chain. A verifier that
refuses healthy work is a §11.4.201(1) FAIL-bluff, exactly as serious as a false pass. So the
script asserts both directions under the **same** mutation:

| Assertion | Required verdict under `M1` |
| --- | --- |
| `B2_truncation_chain_plus_anchor_detected` | FAIL (flipped) |
| `B3_two_distinct_results` | FAIL (flipped) |
| `B6_observed_matches_declared_intent` | FAIL (flipped) |
| `B4_lagging_anchor_negative_control` | **PASS (unchanged)** |
| `B1_truncation_chain_alone_pass` | **PASS (unchanged)** |
| `B5_golden_good_clean` | **PASS (unchanged)** |

`B4` is the one that makes the proof real: a *lagging* anchor is a legitimate, healthy state and
must stay green while the truncation detect flips.

## Prerequisites

The Go engine directory (`pkg/anchor/`) and the gate script. Both are overridable so the test
can run against a private copy — see the flags below. `mktemp -d`, `sha256sum` (or equivalent),
`go`.

## Usage examples

```bash
# against the checked-out engine and gate
bash scripts/gates/cm_anchor_detects_tail_truncation_mutation_test.sh

# against a private copy of the engine and a specific gate path
bash scripts/gates/cm_anchor_detects_tail_truncation_mutation_test.sh \
    --engine /tmp/anchor-engine --gate /tmp/engine/scripts/gates/cm_anchor_detects_tail_truncation.sh

# what the header block documents
bash scripts/gates/cm_anchor_detects_tail_truncation_mutation_test.sh --help
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | PASS — baseline green, mutation applied, named assertions flipped, negative controls stayed green, restore re-proved |
| `1` | FAIL — a named assertion did not flip, or a negative control went red |
| `4` | REFUSE — could not decide; **never `0`** |

**Finding — `4` is not the house convention.** The prevailing convention in `scripts/gates/` is
`0` / `1` / `2` (environment error), with several scripts using `2` for BLIND. Here `4` carries
the "could not decide" meaning and there is **no `2` at all**. A consumer that maps `2 → cannot
determine` and treats anything else non-zero as a decision will read this test's REFUSE as a
mutation failure. Reported to the conductor; the two `cm_anchor_*` mutation tests share this
shape (`cm_anchor_record_complete_mutation_test.sh` is the other), so at minimum the pair is
self-consistent.

## What a FAIL means, and the top three causes

1. **Baseline was not green** — reported before the mutation runs. A mutation test on a red
   baseline proves nothing; fix the baseline first.
2. **A required flip did not happen** — the gate is not reading the decision at all (it is
   reading prose, a presence flag, or a cached result). The mutation changes what the mechanism
   *decides*; the gate must notice.
3. **A negative control went red** — the mutation was too broad, or the gate over-refuses. Both
   make the FAIL unattributable, which is why the script treats it as a failure rather than a
   partial success.

## Anti-bluff on the mutation itself

The header lists the four safeguards, and they are worth checking whenever you extend this test:
the mutation is applied to a **copy** under `mktemp -d` (§11.4.84) with a source-tree checksum
taken before and after; a mutation whose diff changed nothing is refused as a tautology; the
baseline must be green first; and restoration is verified by checksum and re-proved by a green
final run.

## Related scripts

- `scripts/gates/cm_anchor_detects_tail_truncation.sh` — the gate.
- `scripts/gates/cm_anchor_record_complete_mutation_test.sh` — the sibling pair for the anchor record's completeness (count + strength).
- `Constitution.md` §1.1, §11.4.268, §11.4.115(F), §11.4.201(1).

## Last verified

2026-12-05T03:17:00Z — read directly from
`scripts/gates/cm_anchor_detects_tail_truncation_mutation_test.sh` (lines 1–50). Not executed here.
