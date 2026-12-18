# cm_mechanism_observed_refusing_mutation_test.sh — the §1.1 proof that a dangling first-refusal reference is refused

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-18T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The named flip and the surgical guard](#the-named-flip-and-the-surgical-guard)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [A5 guard (control needle, golden cases, carrier, seam identity)](#a5-guard-control-needle-golden-cases-carrier-seam-identity)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_mechanism_observed_refusing.sh` (`CM-MECHANISM-OBSERVED-REFUSING`, T229).
The gate answers the question *after* "is the mechanism implemented": has it ever been observed
refusing, with the observation recorded at a resolvable reference?

The mutation is behavioural and one line: it **removes the RESOLUTION check on `first_refusal_ref`**, so
a reference that points at nothing is accepted merely because the field is non-empty. Every literal
string the gate matches on is left in place — the header puts it exactly: *the mutated gate still says
"a pointer to no record is not a record", it just no longer checks.*

## The named flip and the surgical guard

| Requirement | Assertion |
| --- | --- |
| MUST flip PASS → FAIL | `MOR-A3-DANGLING-REF-REFUSED` |
| MUST stay PASS | `MOR-A1-UNOBSERVED-REF-REFUSED` |
| MUST stay PASS | `MOR-A2-OBSERVED-ADMITTED` |

`MOR-A1` and `MOR-A2` are the two obvious polarities (an absent reference is refused; a genuine
observation is admitted). `MOR-A3` is the middle case they both miss: a reference that is *present but
dangling*. A gate with only A1 and A2 would pass this mutation, because "non-empty" satisfies A1's
negation and A2 never looks at resolution.

## Prerequisites

POSIX `sh`, the shared harness `scripts/gates/lib/gate_mutation_harness.sh`, and the gate. `gm_report`
verifies the tracked target's `sha256` is unchanged across the run (§11.4.84 single-resource-owner) and
returns `0` only when no assertion failed.

## Usage examples

```bash
sh scripts/gates/cm_mechanism_observed_refusing_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `=== MUTATION PAIR VALID ===` |
| `1` | `=== PAIR NOT DEMONSTRATED (<n> failed) ===`, or the tracked file changed during the run |
| `-` | **no environment/BLIND code** |

The script is three lines of real work — `gm_pair mutate_drop_ref_resolution MOR-A3-… MOR-A1-… MOR-A2-…`
then `gm_report; exit $?` — which is the cleanest example in the tree of declaring *which specific
assertion* a mutation is aimed at.

## What a FAIL means, and the top three causes

1. **`MOR-A3` did not flip** — a dangling reference counts as an observation. Every "we have seen this
   refuse" claim can then be satisfied by a typo, which is the §11.4.115(F) bluff at the evidence layer.
2. **`MOR-A1` or `MOR-A2` flipped** — the mutation was too broad or the two assertions share a code
   path. If they share one, one of them is redundant and that is a finding about the gate.
3. **`gm_report` reported the tracked file changed** — the mutation wrote in place (§11.4.84 violation).

## A5 guard (control needle, golden cases, carrier, seam identity)

The A5 guard asserts, with verdicts read through `cn_verdict_of`:

- the seam-only needle `cbg_validate_(waiver)(\(|[[:space:]]|$)` is visible in the real reader (the verdict is the exact expected `FAIL` today, not merely "not BLIND");
- golden-TRUE (emitter inside `cbg_validate_waiver`) PASS; golden-FALSE, comment-carrier, and trailing-comment carrier (k1) FAIL; an emitter in a `*)` case arm (k2) PASS (a real emitter is never read as a comment); an emitter only in `cbg_init` (k3) or a sibling function (k9) FAIL (seam identity); refusal text only in a `: <<'DOC'` block (k4) FAIL; a needle only in a trailing comment (k5) or an absent seam (k7) BLIND;
- BLIND/SKIP ordering: an unreadable reader is BLIND without `--standalone-canon`, SKIP with it, and a readable reader with the flag still PASSes;
- mutants (wrong needle, needle naming another function, scope off, dead query, BRE dialect, query on a fixed path, carrier-counting certifier, always-pass, no BLIND branch, unreadable to FAIL, unreadable to SKIP, SKIP ignoring readability, class mismatch and its mismatch-to-PASS variant) each change the verdict. Every mutant must change exactly the declared number of lines. The reviewer mutants of round 3 (`G_*`: needle shape, scope, unreadable and standalone legs, verdict mapping, flags, query) are adopted as a verdict-vector panel: a mutant is killed when its verdict vector over 16 panel members differs from the unmutated gate. Three needle mutants (n1 weak, n4 dot, n5 no suffix) and the scope-not-reset mutant (s3) are EQUIVALENT after the round-4 redesign and are reported as such, with the proof printed by the test: the seam region is decided by the library tokenizer from the scope ARGUMENT, so the needle no longer carries seam identity and the scope is no longer ambient state.

The owed wiring of the refusal codes into the waiver validator is tracked as `CON-PENDING-NEEDLE-GATES`. The test chains its cleanup trap with the harness's, so no `gm_pair.*` directory is left behind.

## Related scripts

- `scripts/gates/cm_mechanism_observed_refusing.sh` — the gate.
- `scripts/gates/cm_first_refusal_observed_mutation_test.sh` — the sibling FR-022 pair; this gate asks the next question.
- `scripts/gates/lib/gate_mutation_harness.sh` — the shared `gm_*` harness.
- `Constitution.md` §1.1, §11.4.115(F), §11.4.84.

## Last verified

2026-12-05T04:44:00Z — read directly from
`scripts/gates/cm_mechanism_observed_refusing_mutation_test.sh` (lines 1–20 and the tail). EXECUTED 2026-12-18 in the round-4 worktree: `bash scripts/gates/cm_mechanism_observed_refusing_mutation_test.sh` exit 0, `=== A5 GUARD VALID ===` (verdict vector of 19 elements; mutants n1, n3, n4, n5 and s3 documented equivalent with the printed proof, every other adopted reviewer mutant killed).
