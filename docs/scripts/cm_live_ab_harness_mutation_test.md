# scripts/gates/cm_live_ab_harness_mutation_test.sh — paired test of the gate

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-26 |
| Last modified | 2026-12-28T01:43:49Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Output and exit codes](#output-and-exit-codes)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Builds scratch roots with one broken guard value each (cap 261, planned 245, fable tier, payg alias, API-key credential variable, removed code ceiling, a test passing the live flag, a missing limits file, a missing engine, an unreadable plan record, a haiku tier, opus ranked before sonnet, an API-key shaped prefix, a pay-as-you-go list without the Anthropic variables, a removed code floor, abbreviations accepted, and the live flag unquoted, quoted, abbreviated or in another test file; plus two cases that must PASS: a comment mention and `--live-evidence`) and checks the gate verdict; then applies 18 mutants to the gate itself, each of which must be detected.

## Prerequisites
`bash`, `python3`.

## Usage examples
```bash
bash scripts/gates/cm_live_ab_harness_mutation_test.sh
```

## Output and exit codes
48 cases and 30 mutants (45 and 29 before the PR 156 round 2, which adds the engine-override cases and the mutant `engine-override-read-raw`; an earlier text said 28; counted 2026-12-27 as the number of `mutant` lines; new: the indented backslash-newline live flag) (assembled live-flag forms, the timeout bound and its code ceiling). `ok`/`FAIL` per case, KILLED/SURVIVED per mutant, a final count; exit 0 only when all pass.

## Edge cases
Gate-level checks use a labelled stub engine (gate-logic fixture) so the gate's own checks decide, not the engine's earlier refusal.

## Related scripts
[cm_live_ab_harness](cm_live_ab_harness.md).

## Last verified
2026-12-26: written with the WP8 harness change (Roadmap-Item CON-PENDING-CTXOPT-WP8). No live run was made; see the guide for the honest limits.

Note (2026-12-28, PR 156 round 2 follow-up N1): the case "path outside the temp root" now runs with `TMPDIR` set to the test's own scratch directory, so the checkout path is outside the temp root wherever the checkout lives (it failed when the checkout was under `TMPDIR`).
