# chain_control_needle_mutation_test.sh — the §1.1 mutation proof of the carrier lexer library

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-18 |
| Last modified | 2026-12-18T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means](#what-a-fail-means)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Applies one-site text mutations (45 mutants, named for the round-3 reviewer ids L, S, C and the round-4 classes R3-1 to R3-4) to a copy of `scripts/gates/lib/chain_control_needle.sh` and runs the fixture driver and the library self-test on each copy. A mutant is KILLED when either fails (a hang past 300 s counts as killed), INVALID when it does not parse, and a SURVIVOR fails the run. The sha256 of the tracked library is compared before and after so the run never touches it. A mutant proven unreachable was removed rather than kept as a survivor (the end-of-file heredoc check: every heredoc operator, including one on a last line with no newline, is resolved at its line end, so the branch was dead code and was deleted).

## Usage examples

```sh
bash scripts/gates/chain_control_needle_mutation_test.sh -j 3
```

## Exit-code contract

0 when no mutant survived and none is invalid, 1 otherwise, 2 on a harness error. The last line is `MUTATION-SUMMARY mutants=N killed=K survived=S invalid=I equivalent_documented=E`.

## What a FAIL means

A survivor is a lexer branch no fixture row observes: add a fixture row that distinguishes it, or prove it unreachable and delete it. Never weaken a fixture.

## Related scripts

- `scripts/gates/chain_control_needle_fixtures_test.sh` — the killer of these mutants (`docs/scripts/chain_control_needle_fixtures_test.md`).

## Last verified

2026-12-19 (round 5) — executed: `MUTATION-SUMMARY mutants=88 killed=86 survived=0 invalid=0 equivalent_documented=2`. The two documented EQUIVALENT mutants are RM01 (a dead `cmdpos` assignment after the scope name of a `function NAME` header) and RM16 (`esac` closing any frame; the differing inputs are rejected by `bash -n`, which runs before the lexical half); the proofs are printed by the test and are argued from the code plus measured on 12 header variants and the 211-fixture corpus, not exhaustive. R3-1 and RM17 are killed by HANG (the fixture suite exceeds 300 s). `CN_MUT_ONLY=<regex>` runs a subset.
