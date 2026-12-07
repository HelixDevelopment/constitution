# cm_escape_ratchet_mutation_test.sh — the §1.1 proof that the QA coverage-escape ratchet can refuse

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:43:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Cases](#cases)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_escape_ratchet.sh` (`CM-ESCAPE-RATCHET`, §11.4.238(E) extension). The
gate holds the **discovery-channel escape count** against a recorded baseline: a cycle whose escape
count exceeds the baseline is refused at the release seam, a lower count moves the baseline down,
and — the part that is easy to get wrong — **a cycle where manual QA did not run contributes no data
point and must not lower the baseline.**

That last rule is the §11.4.201(6) false-null applied to a ratchet: an unmeasured cycle and a
genuinely-clean cycle both read zero, so the `manual_qa_ran` flag is the only thing separating them.
This test is what keeps that separation enforced.

The header states the situation plainly: the gate *existed with no paired mutation test*, which
canon canonically calls a bluff gate — a gate nobody has watched fail is indistinguishable from a
gate that cannot fail.

## Cases

- one case per violation class (`M1`–`M3`), each of which must make the gate FAIL;
- **golden-FALSE: the baseline is unset** — an operator decision is pending, and the gate must exit
  `0`, not refuse. A gate that blocks a project with no baseline yet is a false-positive refusal
  (§11.4.201(1));
- a **meta-check** on the self-authored-row mutant: if the mutant still refuses the row, the harness
  says so explicitly (*"the check may live elsewhere, investigate"*) rather than silently scoring a
  pass. `M1`–`M2` include the self-authored-row class, which is the §11.4.240 producer≠verifier rule
  at the ledger layer.

## Prerequisites

`bash`, `awk`, `sed`, `mktemp`. All fixtures live in a `mktemp -d` removed by a trap; the
repository is never touched. The gate is invoked as
`--ledger <path> --baseline <path> --quiet`, so both inputs are always explicit — never the live
files.

## Usage examples

```bash
bash scripts/gates/cm_escape_ratchet_mutation_test.sh
bash scripts/gates/cm_escape_ratchet_mutation_test.sh --quiet
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `RESULT: PASS` — every case behaved as required |
| `1` | `RESULT: FAIL` — a case did not |
| `-` | **no environment/BLIND code** |

The summary line is `total: PASS=<n> FAIL=<n>`. **Finding — no `2`:** a missing gate or fixture
failure is reported as `RESULT: FAIL`, the same line as "the ratchet is not load-bearing". Reported
to the conductor.

## What a FAIL means, and the top three causes

1. **The unmeasured-cycle case refused** — a cycle with `manual_qa_ran` false is not lowering the
   baseline *and* is being treated as a violation. Either behaviour alone is wrong; both together
   means the no-data-point rule never landed.
2. **A violation class passed** — an escape count above the baseline is accepted, so the ratchet
   cannot refuse. Everything downstream of it inherits the count it should have blocked.
3. **The self-authored-row mutant still refused, and the meta-check flagged it** — the check lives
   somewhere other than where the mutation aimed. Investigate before declaring the case a pass;
   this is the case the harness explicitly warns about.

## Related scripts

- `scripts/gates/cm_escape_ratchet.sh` — the gate; `scripts/gates/escape_ratchet_baseline.txt` — the recorded baseline.
- `scripts/gates/cm_zero_findings_monotone_ratchet_mutation_test.sh` — the sibling monotone-decreasing ratchet.
- `Constitution.md` §1.1, §11.4.238, §11.4.201(1)(6).

## Last verified

2026-12-05T03:43:00Z — read directly from `scripts/gates/cm_escape_ratchet_mutation_test.sh`
(lines 1–18 and the tail). Not executed here.
