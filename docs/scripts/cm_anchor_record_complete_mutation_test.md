# cm_anchor_record_complete_mutation_test.sh — the §1.1 proof that an anchor record cannot claim strength it never measured

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:18:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The specificity assertion — why a broad mutation would not count](#the-specificity-assertion-why-a-broad-mutation-would-not-count)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_anchor_record_complete.sh`, the gate that checks a §11.4.268 anchor
record carries both its **head digest** and its **entry count**, and that its declared
`anchor_strength` is one it actually measured.

Two mutations, both of them *behavioural* and both taken from the shipped mechanism rather than
from the gate:

| Id | File | What it restores |
| --- | --- | --- |
| `M1` | `pkg/anchor/strength.go` | `ProbeStrength`'s nil-probe branch returns `{PASS, mechanism}` instead of `{SKIP, unknown}` — the strongest claim becomes the **default**, reached with no probe behind it |
| `M2` | `pkg/anchor/anchor.go` | `Validate` stops refusing `EntryCount <= 0`, so an anchor may be recorded with no count |

`M1` is the exact theatre §11.4.6 forbids: *policy-forbidden is not mechanically-prevented*. A
record that says "mechanism-enforced" because nobody passed a probe is a claim, not a
measurement. `M2` is subtler and matters more: with `head_digest` alone, a **wholesale deletion**
of the store is silent — there is no head left to compare — and the entry count is the field that
turns that silence into a detected absence.

## The specificity assertion — why a broad mutation would not count

Both mutations must flip a **named** assertion and leave a named sibling green:

| Mutation | Must flip to FAIL | Must remain PASS |
| --- | --- | --- |
| `M1` | `A2_unprobed_strength_is_unknown`, `A9_unprobed_mechanism_refused` | `A8_probe_verified_mechanism_accepted` |
| `M2` | `A12b_missing_entry_count_refused`, `A5a_missing_entry_count_refused` | `A12a_complete_record_accepted`, `A12c_missing_head_digest_refused` |

`A8` and `A12a`/`A12c` are the point: a mutation that reddened the whole gate would be
indistinguishable from one that broke it, and a gate that refuses everything is useless
(§11.4.201(1)). `A12c` specifically proves the gate still refuses a missing *head digest*, so
`M2`'s FAIL can only be about the count.

## Prerequisites

The Go module containing `pkg/anchor/`, the gate script, `mktemp -d`, and a checksum tool.
Every mutation is applied to an **out-of-repo copy**; the repository is never written to, and
that is proven by a checksum of the source tree taken before and after the whole run (§11.4.84).

## Usage examples

```bash
bash scripts/gates/cm_anchor_record_complete_mutation_test.sh
bash scripts/gates/cm_anchor_record_complete_mutation_test.sh --help   # prints the header block
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | PASS — both mutations flipped their named assertions, siblings stayed green, restore verified |
| `1` | FAIL — a named assertion did not flip, or a sibling did |
| `4` | REFUSE — could not decide; **never `0`** |

**Finding — `4`, not `2`.** The prevailing convention in `scripts/gates/` is `0` / `1` / `2`
(environment/BLIND). This script uses `4` for REFUSE and defines no `2`, and its sibling
`cm_anchor_detects_tail_truncation_mutation_test.sh` does the same. A consumer that maps
`2 → cannot determine` reads this REFUSE as a decision. Reported to the conductor.

## What a FAIL means, and the top three causes

1. **`M1` survived (`A2` still PASS)** — an unprobed anchor is still being recorded as
   mechanism-strong. Every anchor record in the tree may now be over-claiming; fix
   `ProbeStrength` before trusting any of them.
2. **`M2` survived (`A12b`/`A5a` still PASS)** — a count-less record is accepted. Wholesale store
   deletion then goes undetected, which defeats the reason the anchor exists at all.
3. **A sibling went red (`A8`, `A12a`, `A12c`)** — the mutation was too broad (often: the copy
   was made from a stale tree, or a second layer also mutated). The FAIL is then unattributable
   and the script is right to refuse it.

## Related scripts

- `scripts/gates/cm_anchor_record_complete.sh` — the gate.
- `scripts/gates/cm_anchor_detects_tail_truncation_mutation_test.sh` — the sibling pair for the tail-truncation half of §11.4.268.
- `Constitution.md` §1.1, §11.4.268, §11.4.6, §11.4.115(F), §11.4.201(1).

## Last verified

2026-12-05T03:18:00Z — read directly from `scripts/gates/cm_anchor_record_complete_mutation_test.sh`
(lines 1–50). Not executed here.
