# cm_control_needle_required_mutation_test.sh — the §1.1 proof that `CNR-A3` (the needle-hits comparison) is load-bearing

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-18T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [What the test requires](#what-the-test-requires)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [A5 guard (control needle, golden cases, carrier, seam identity)](#a5-guard-control-needle-golden-cases-carrier-seam-identity)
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

## A5 guard (control needle, golden cases, carrier, seam identity)

The A5 guard asserts, with verdicts read through `cn_verdict_of`:

- the seam-only needle `cbg_validate_(waiver)(\(|[[:space:]]|$)` is visible in the real reader (the verdict is the exact expected `FAIL` today, not merely "not BLIND");
- golden-TRUE (emitter inside `cbg_validate_waiver`) PASS; golden-FALSE, comment-carrier, and trailing-comment carrier (k1) FAIL; an emitter in a `*)` case arm (k2) PASS (a real emitter is never read as a comment); an emitter only in `cbg_init` (k3) or a sibling function (k9) FAIL (seam identity); refusal text only in a `: <<'DOC'` block (k4) FAIL; a needle only in a trailing comment (k5) or an absent seam (k7) BLIND;
- BLIND/SKIP ordering: an unreadable reader is BLIND without `--standalone-canon`, SKIP with it, and a readable reader with the flag still PASSes;
- mutants (wrong needle, needle naming another function, scope off, dead query, BRE dialect, query on a fixed path, carrier-counting certifier, always-pass, no BLIND branch, unreadable to FAIL, unreadable to SKIP, SKIP ignoring readability, class mismatch and its mismatch-to-PASS variant, drop of the BLIND alternative) each change the verdict. Every mutant must change exactly the declared number of lines. The reviewer mutants of round 3 (`G_*`: needle shape, scope, unreadable and standalone legs, verdict mapping, flags, query) are adopted as a verdict-vector panel: a mutant is killed when its verdict vector over 16 panel members differs from the unmutated gate. Three needle mutants (n1 weak, n4 dot, n5 no suffix) and the scope-not-reset mutant (s3) are EQUIVALENT after the round-4 redesign and are reported as such, with the proof printed by the test: the seam region is decided by the library tokenizer from the scope ARGUMENT, so the needle no longer carries seam identity and the scope is no longer ambient state.

The owed wiring of the refusal codes into the waiver validator is tracked as `CON-PENDING-NEEDLE-GATES`. The test chains its cleanup trap with the harness's, so no `gm_pair.*` directory is left behind.

## Related scripts

- `scripts/gates/cm_control_needle_required.sh` — the gate.
- `scripts/gates/lib/control_needle.sh`, `scripts/gates/lib/chain_control_needle.sh` — the needle implementations.
- `scripts/gates/cm_dangerous_combination_fail_closed_mutation_test.sh` — its `L5` carrier fixture is the same false-positive class this pair protects.
- `Constitution.md` §1.1, §11.4.201(7)(b), §11.4.115(F), §11.4.194(6)(d), §11.4.84.

## Last verified

2026-12-19 (round 5, worktree `/mnt/DATA7TB/helix-work/wt-needle5`) — EXECUTED: `bash scripts/gates/cm_control_needle_required_mutation_test.sh` exit 0, `=== MUTATION PAIR VALID — CNR-A3 is load-bearing on the needle-hits comparison ===`; A5 section: 33 mutants killed, 2 documented EQUIVALENT with the printed proof (needle weakenings that only the lexical pre-filter reads), 0 survived. The A5 verdict is now decided by the run-time oracle; the panel adds the reviewer readers x01, x28, g06, g07, x05, x06.
