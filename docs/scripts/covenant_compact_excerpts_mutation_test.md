# covenant_compact_excerpts_mutation_test.sh — §1.1 paired test of the compact-excerpt check

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08T23:30:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Why the check exists](#why-the-check-exists)
- [The selection pack and the required form](#the-selection-pack-and-the-required-form)
- [The cases](#the-cases)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Changing an anchor whose compact block is in excerpt form](#changing-an-anchor-whose-compact-block-is-in-excerpt-form)
- [Honest boundary](#honest-boundary)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`scripts/gates/covenant_compact_excerpts_mutation_test.sh` is the paired §1.1 test of the compact-excerpt step
(`_cpe_compact_excerpts`) in `scripts/gates/lib/covenant_propagation_engine.sh`. For an anchor with rows in the
selection pack `scripts/gates/covenant_compact_excerpt_anchors.tsv`, that step rebuilds the compact carrier line
from the canonical block in `Constitution.md` and from the rows, with the program
`scripts/gates/lib/compact_excerpts.awk`, and requires the compact block in every carrier (`CLAUDE.md`,
`AGENTS.md`, `GEMINI.md`, `QWEN.md`) to be exactly that line.

Each case copies the governance files, the engine, the awk program, the generator and the data packs into a
`mktemp` sandbox, removes the anchor's clause-assertion rows, plants a known text, re-records the digest pack from
the gate's own computed digests (so only the excerpt step can decide the case), runs the real gate and checks its
exit code and output. The tracked tree is never edited, and a sha256 check at the end proves it.

## Why the check exists

Five rounds of independent review of §11.4.305 (2026-12-07 and 2026-12-08) found the compact carrier text saying
something different from the canonical text while every gate was green, because the compact block was a separate
paraphrase. The structural re-scope replaced it by excerpts and checked only that each excerpt occurs somewhere in
the canonical block. The round-1 review of that re-scope (finding F6) showed that this check passed a pointer line,
the excerpts in reverse order, dropped or duplicated excerpts, an excerpt cut in the middle of a sentence, a verbatim
fragment taken out of context, and a deletion of the floor by an edit of the very text it guards. The check now
compares the whole compact line with the line rebuilt from the selection, byte for byte.

## The selection pack and the required form

`scripts/gates/covenant_compact_excerpt_anchors.tsv`: four tab-separated fields per row, `<anchor>`, `<place>`,
`<count>`, `<lead>` (the full format is in the file's header). The program splits the canonical block into whole
sentences by one fixed rule; a row selects `<count>` consecutive whole sentences of one canonical paragraph, starting
at the first sentence after the previous run whose text begins with `<lead>`. The compact block MUST be the one line

```
**§<anchor> — <canonical heading title>.** <run> […] <run> […] …
```

Runs that are adjacent in one paragraph must be one row, so `[…]` always marks an omission or a paragraph break. A
run that leaves its paragraph, a lead that starts in the middle of a sentence, places out of order, and a run with
unbalanced `**`, backticks or parentheses are an invalid selection (`COMPACT-SELECTION-INVALID`).

Floor: an anchor in the engine's static list `_CPE_EXCERPT_FLOOR` (today `11.4.305`) with no row FAILs
(`COMPACT-EXCERPT-ROWS-MISSING`) whatever the canonical text says, so deleting the rows, together with the pack name
in the canonical text or not, cannot switch the check off. The step runs only in the canon repository; in a consumer
root it prints `COMPACT-EXCERPTS-NOT-APPLICABLE`. Before it compares anything the step runs two control needles: the
program must accept the rebuilt line and refuse the same line with one extra byte, or the gate is BLIND.

## The cases

| Case | What it does | Expected |
| --- | --- | --- |
| X0 BASELINE | nothing | exit 0, `COMPACT-EXCERPTS-MATCH-SELECTION` |
| M1 POINTER-AS-EXCERPT | the body replaced by the canonical pointer sentence (reviewer mutant) | exit 1, `COMPACT-NOT-SELECTION` |
| M2 REVERSED | the runs in reverse order (reviewer mutant) | exit 1 |
| M3 DROPPED | two runs dropped (reviewer mutant) | exit 1 |
| M4 CUT-AT-267D | the run holding `§11.4.267(D))` cut there (reviewer mutant, applied to the run that holds those words now) | exit 1 |
| M5 DUPLICATED | a run repeated at the end (reviewer mutant) | exit 1 |
| M6 OUT-OF-CONTEXT | a verbatim canonical fragment added (reviewer mutant) | exit 1 |
| M7 CUT-AT-B2 | the first run holding `(B)(2)` cut there (reviewer mutant) | exit 1 |
| M8 CUT-AT-SECTION-DOT | the first run holding `(§11.` cut there (reviewer mutant) | exit 1 |
| M10 FLOOR-BY-TEXT | the rows deleted, the pack name removed from the canonical block, a fabricated sentence added to the carriers (reviewer mutant) | exit 1, `COMPACT-EXCERPT-ROWS-MISSING` |
| O1 WORD-CHANGED | one word of run 1 changed in all four carriers | exit 1 |
| O2 ONE-CARRIER | the same edit in `CLAUDE.md` only | exit 1, the failure names `CLAUDE.md` and no other carrier |
| O3 TITLE-CHANGED | the bold title differs from the canonical heading | exit 1 |
| O4 TRAILING-TEXT | a second line inside the block | exit 1 |
| O5 POINTER-LINE-FORM | the whole block replaced by a compact-index pointer line | exit 1 |
| O6 LEAD-MID-SENTENCE | a lead taken from the middle of a sentence | exit 1, `COMPACT-SELECTION-INVALID` |
| O7 ADJACENT-RUNS | one run split into two adjacent rows | exit 1, `COMPACT-SELECTION-INVALID` |
| O8 RUN-LEAVES-PARAGRAPH | a sentence count larger than the paragraph | exit 1, `COMPACT-SELECTION-INVALID` |
| O9 PLACES-OUT-OF-ORDER | two rows with swapped place numbers | exit 1, `COMPACT-SELECTION-INVALID` |
| O10 UNBALANCED-RUN | a stray `**` put into a selected canonical sentence | exit 1, `COMPACT-SELECTION-INVALID` |
| O11 PACK-MALFORMED | a row with one field | exit 2 BLIND |
| O12 PACK-ABSENT | the selection pack deleted (the anchor is in the floor) | exit 2 BLIND |
| O13 ENGINE-FLOOR-REMOVED | `_CPE_EXCERPT_FLOOR` emptied in the engine copy, then M10 | exit 0: proves the M10 FAIL comes from the floor |
| O14 ENGINE-STEP-DISABLED | the step call disabled, then O1 | exit 0: proves the O1 FAIL comes from the step |
| O15 NEEDLE-BLIND | the program's comparison disabled | exit 2 BLIND (control needles) |
| O16 OLD-PARAPHRASE | the compact block of `4a941797` (round-5 paraphrase) | exit 1 (SKIP when the commit is absent) |
| O17 OLD-EXCERPTS | the compact block of `45550003` (round-1 excerpt list) | exit 1 (SKIP when the commit is absent) |
| O18 FOREIGN-ROOT | `--root` a tree that is not the canon repository | exit 0, `COMPACT-EXCERPTS-NOT-APPLICABLE` |
| O19 OTHER-ANCHOR | the §11.4.304 gate (no rows, not in the floor) | exit 0, no excerpt line |
| O20 GENERATOR-ROUNDTRIP | carriers corrupted, then `print_compact_excerpts.sh --write` | exit 0, `COMPACT-EXCERPTS-MATCH-SELECTION` |
| O21 AWK-AGREEMENT | gawk, mawk, nawk and busybox awk give byte-identical print and segment output | agree (an absent implementation is a SKIP, never a pass) |
| UNTOUCHED | sha256 of the tracked files before and after | unchanged |

RED first, 2026-12-08: this test against the excerpt step of commit `45550003` gave 7 pass / 23 fail / 2 skip
(exit 1); M1 to M8 and M10 all exit 0 on that step
(`docs/qa/anchor_305_round2_2026-12-08/red_excerpt_test_on_45550003_engine.txt`). GREEN on the rebuilt step: 32 pass,
0 fail, 0 skip, three runs.

## Prerequisites

`bash`, `python3` (used to plant texts), `awk`, coreutils, `git` (O16 and O17 read old text with `git show`), and in
the repository: `Constitution.md`, the four carriers, `scripts/gates/lib/covenant_propagation_engine.sh`,
`scripts/gates/lib/compact_excerpts.awk`, `scripts/gates/lib/pointer_carrier.sh`, `scripts/lib/gate_env_override.sh`,
`scripts/gates/print_compact_excerpts.sh`, the anchors, clause-assertion, reviewed-digest and selection packs, and the
§11.4.305 and §11.4.304 wrappers.

## Usage examples

```bash
bash scripts/gates/covenant_compact_excerpts_mutation_test.sh
TMPDIR=/path/to/scratch bash scripts/gates/covenant_compact_excerpts_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every case as expected |
| `1` | at least one case not as expected (the case and the gate's last output lines are printed) |
| `2` | environment error: a prerequisite file or `python3` missing, or no sandbox could be made |

## What a FAIL means, and the top three causes

1. X0 fails with `COMPACT-NOT-SELECTION`: the canonical text or the selection changed and the carriers were not
   rebuilt, or a carrier was edited by hand. Rebuild with `print_compact_excerpts.sh <anchor> --write`.
2. X0 fails with `COMPACT-SELECTION-INVALID`: a canonical edit moved a sentence boundary under a row (a lead no
   longer starts a sentence, or a run now crosses a paragraph). Fix the rows, then rebuild.
3. A plant reports "found N times": the planted text no longer occurs exactly once. Move the plant to the current
   text in the same change that changed the text.

## Changing an anchor whose compact block is in excerpt form

1. Edit only the canonical block in `Constitution.md`, and the selection rows if the summary must change.
2. Run `bash scripts/gates/print_compact_excerpts.sh --segments <anchor>` to see the canonical sentences, then
   `bash scripts/gates/print_compact_excerpts.sh <anchor> --write` to rewrite the four carriers.
3. Run the anchor's propagation gate. The reviewed-digest lock refuses the new text until new digests are recorded;
   the author records them with a `producer:` field, and only an independent review binds them to a review file
   (see `covenant_reviewed_digests_mutation_test.md`).

## Honest boundary

The check proves the compact block is exactly the selected canonical sentences, in canonical order, each whole, with
the canonical title. It does not prove that the selection is a fair summary or that no important sentence was left
out: that stays review territory (§11.4.227(C)), and the canonical block stays the authority. The static floor is
engine code that a producer could also edit; tests and review cover it. It applies only to anchors with rows or in
the floor.

## Related scripts

- `scripts/gates/lib/covenant_propagation_engine.sh` — the step (`_cpe_compact_excerpts`).
- `scripts/gates/lib/compact_excerpts.awk` — the sentence splitter and line builder ([guide](compact_excerpts.md)).
- `scripts/gates/print_compact_excerpts.sh` — rebuilds the carrier line ([guide](print_compact_excerpts.md)).
- `scripts/gates/covenant_compact_excerpt_anchors.tsv` — the selection rows.
- `scripts/gates/covenant_reviewed_digests_mutation_test.sh` and `covenant_clause_assertions_mutation_test.sh` — the
  paired tests of the other two data-pack steps.

## Last verified

2026-12-08 (second structural round): 32 pass, 0 fail, 0 skip, three runs
(`docs/qa/anchor_305_round2_2026-12-08/`).
