# upstream_fork_transitions_mutation_test.sh — §1.1 paired test of the §11.4.305 rule-table checker

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-08 |
| Last modified | 2026-12-09T12:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The cases](#the-cases)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Honest boundary](#honest-boundary)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`scripts/gates/upstream_fork_transitions_mutation_test.sh` proves that every part of
`scripts/gates/upstream_fork_transitions_check.py` and its rule table `scripts/gates/upstream_fork_transitions.tsv` is
load-bearing. Each case copies the canonical text and the table into a `mktemp` sandbox, applies one edit (a table row
deleted, added or changed, a canonical sentence changed, or a mutant of the checker itself), runs the checker and
requires the named check to refuse. The tracked inputs are never edited; a sha256 check before and after proves it.

## The cases

| Case | What it does | Expected |
| --- | --- | --- |
| T0 BASELINE | nothing | exit 0 |
| T1 RED-ON-45550003 | the checker on the canonical text of the reviewed tip `45550003` | exit 1, with NO-SILENT and CARRIED-OUT among the failures (SKIP, never a pass, when the commit is absent) |
| RM1 | a RED re-run of an `operator-workaround` row proceeds (reviewer mutant, written as a table edit) | exit 1, CONSEQUENCE (the row quotes no proceed consequence) |
| RM2 | a RED re-run of an `operator-retained-fork` row asks for a release (reviewer mutant) | exit 1, RED-ANY |
| RM3 | the closed-unmerged trigger of clause (E) dropped (reviewer mutant) | exit 1, ESCALATE |
| RM4 | the branch-only escalation of an `unreadable` contribution of a terminal row dropped (reviewer mutant) | exit 1, BRANCH |
| O1 to O22 | own mutants: the JUSTIFY definition, the decision-(4) revert, the integrity resolution, the reopen of a returned row, two progress rows, an unrecorded state sentence, a canonical sentence removed, a canonical word changed, a fabricated quotation, a new state sentence, a mistranscribed state, the open-state count, the fixed-differently trigger, GREEN asking, the pin rules removed, decision (2) removed, a malformed row (BLIND), a duplicated canonical block (BLIND), a sentence-splitter mutant of the checker (BLIND by its control needles), the expiry trigger removed, the Terms heading lost | exit 1 with the named check, or 2 where stated |
| MR2-1, MR2-2, MR2-5 | round-2 reviewer mutants, verbatim canonical edits: the escalation of an unproven clause (B) row dropped; the integrity resolution dropped; clause (J) broadened by a disjunct after the quoted clause | exit 1, TEXT, TEXT, BOUND |
| O23 to O26 | a quotation without its consequence; an unknown consequence kind; a quotation cut before its terminator; a RED row that proceeds while quoting a proceed sentence (keeps RED-ANY load-bearing) | exit 1, CONSEQUENCE, CONSEQUENCE, BOUND, RED-ANY |
| N1, N2b, N3, N4, N5, N6b, N8 | round-3 reviewer mutants, the reviewer's canonical edits verbatim: a condition added before a quoted clause (N1, N3, N4, N5, N8), a qualifier that restores round-1 finding F1 without moving a quotation's start (N2b), a new sentence that waives a RED re-run (N6b) | exit 1, SENTENCES |
| O27 to O31, O33 | a sentence row deleted; a duplicated sentence row; a `modelled` sentence relabelled `unmodelled`; a prose row quoting words across two sentences; a sentence row cut to 40 characters; a new sentence added to the Honest boundary | exit 1, SENTENCES, SENTENCES, SENTENCE-CLASS, ANCHORED, SENTENCES, SENTENCES |
| O32 | a checker mutant: «exactly one sentence row» weakened to «at most one» (`if n != 1:` to `if n > 1:`), run on the N6b text | exit 0 (the mutant lets N6b through, so the exactly-one test is load-bearing) |
| UNTOUCHED | sha256 of the tracked inputs before and after | unchanged |

The reviewer mutants RM1 to RM4 were Python edits of the hand-written model `pinset_model.py` in the round-1 review
of the structural re-scope; here each is the same rule change written as a table edit, so they are adopted in
meaning, not character for character.

## Prerequisites

`bash`, `python3`, coreutils, and `git` for T1 (reads `45550003:Constitution.md` with `git show`). In the
repository: `Constitution.md`, the checker and the table.

## Usage examples

```bash
bash scripts/gates/upstream_fork_transitions_mutation_test.sh
TMPDIR=/path/to/scratch bash scripts/gates/upstream_fork_transitions_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every case as expected (a SKIP is reported and never counted as a pass) |
| `1` | at least one case not as expected |
| `2` | environment error: a prerequisite missing, or no sandbox could be made |

## What a FAIL means, and the top three causes

1. T0 fails: the canonical text changed and a table row no longer quotes it, or a new state sentence has no row.
   Run the checker on its own to see which check fails, and update the table in the same change.
2. A case reports that its edit did not apply: the row id or the canonical sentence the case edits was renamed.
   Point the case at the current id or sentence.
3. T1 no longer fails with NO-SILENT and CARRIED-OUT: the checker lost an invariant. That is a regression of the
   checker, not of the old text.

## Honest boundary

The test proves that each listed table row, canonical sentence and checker part is load-bearing for the check named.
It does not prove that the table reads the text correctly in every row; that stays review territory (see the
checker's guide).

## Related scripts

- `scripts/gates/upstream_fork_transitions_check.py` ([guide](upstream_fork_transitions_check.md)).
- `scripts/gates/upstream_fork_transitions.tsv` — the rule table.

## Last verified

2026-12-09 (fourth structural round): 50 passed, 0 failed, 0 skipped; RED of the round-4 test against the round-3
checker and table: every N mutant exit 0, 35 passed, 14 failed, 1 skipped
(`docs/qa/anchor_305_round4_2026-12-09/red_transitions_round3_checker.txt`); three-run evidence in the same folder.
2026-12-09 (third structural round): 36 passed, 0 failed; RED of the new cases against the round-2 checker
(`docs/qa/anchor_305_round3_2026-12-09/red_transitions_round2_checker.txt`); three-run evidence in the same folder.
2026-12-08: 29 passed, 0 failed, 0 skipped, three runs with identical output
(`docs/qa/anchor_305_round2_2026-12-08/`).
