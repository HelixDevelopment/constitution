# cm_control_needle_required_mutation_test.sh — the §1.1 proof that `CNR-A3` (the needle-hits comparison) is load-bearing

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:32:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [What the test requires](#what-the-test-requires)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_control_needle_required.sh` (`CM-CONTROL-NEEDLE-REQUIRED`, T228) — the
gate behind §11.4.201(7)(b): *a null result is not evidence until a control needle proves the
instrument can see.*

The mutation is **behavioural and single-line**: it removes the *needle-hits comparison* from the
evaluator — the one expression that decides whether an instrument proved it can see — and leaves
every string in place. The header states the point sharply: *the mutated evaluator still says the
words; it just no longer means them.* A diff that deleted the greppable literals would prove only
that the gate can read its own source (§11.4.115(F)).

## What the test requires

It reads `CNR-A3` **by name** through `cn_verdict_of` and requires that specific verdict to move
PASS → FAIL. It also requires `CNR-A1` — the **false-refusal guard** — to stay PASS, so the
mutation is shown to be surgical rather than general breakage (§11.4.194(6)(d)). A gate that
reddened everything would satisfy a naive assertion while proving nothing, and a verifier that
refuses healthy work is a §11.4.201(1) FAIL-bluff.

## Prerequisites

POSIX `sh` (shebang is `#!/bin/sh`), the library under test, `sha256sum`, `mktemp -d`. The
mutation is applied to a **copy** in an out-of-repo `mktemp -d`; the tracked library is never
edited, and its `sha256` is captured before and after and compared, so "restored" is a measured
fact rather than an assumption (§11.4.84).

## Usage examples

```bash
sh scripts/gates/cm_control_needle_required_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | the pair is VALID — the mutation flips `CNR-A3`, restore brings it back, `CNR-A1` never moved |
| `1` | the pair was NOT demonstrated |

**Finding — no environment/BLIND code.** An unreadable library or an absent `sha256sum` lands on
the same `1` as a genuine non-demonstration. Reported to the conductor; this is one of a
noticeable family in `scripts/gates/` that defines `0`/`1` only while the prevailing convention
reserves `2` for environment error.

## What a FAIL means, and the top three causes

1. **`CNR-A3` did not flip** — the evaluator decides "the instrument could see" from something
   other than the needle-hit comparison (a presence check, a parser flag). The rule is then
   unenforced even though the words are present.
2. **`CNR-A1` flipped too** — the mutation was too broad, or the two assertions share a path. In
   the second case one of them is redundant, which is itself a finding.
3. **The tracked library changed** — the copy was written in place. That is a working-tree
   violation under §11.4.84, not a test result.

## A5 guard (control needle, golden cases, carrier)

The A5 guard asserts: the control needle `(cbg_validate_waiver|cbg_init)` names symbols that exist in the real reader `scripts/lib/critical_blocker_gate.sh` (the verdict is not BLIND); a golden-TRUE reader (needle plus a non-comment emitter of the refusal string) yields PASS; a golden-FALSE reader and a golden-FALSE-with-carrier reader (refusal string only in a comment) yield FAIL; a reader whose needle is only in a comment, or has no needle, yields BLIND; and mutants (wrong needle, dead query, BRE dialect, query on a fixed path, carrier-counting certifier, always-pass, no BLIND branch, class-mismatched needle) change the verdict. Verdicts are read with `cn_verdict_of`. The owed wiring of the refusal codes into the waiver validator is tracked as CON-PENDING-NEEDLE-GATES.


## Related scripts

- `scripts/gates/cm_control_needle_required.sh` — the gate.
- `scripts/gates/lib/control_needle.sh`, `scripts/gates/lib/chain_control_needle.sh` — the needle implementations.
- `scripts/gates/cm_dangerous_combination_fail_closed_mutation_test.sh` — its `L5` carrier fixture is the same false-positive class this pair protects.
- `Constitution.md` §1.1, §11.4.201(7)(b), §11.4.115(F), §11.4.194(6)(d), §11.4.84.

## Last verified

2026-12-05T03:32:00Z — read directly from
`scripts/gates/cm_control_needle_required_mutation_test.sh` (lines 1–28 and the tail). Not executed here.
